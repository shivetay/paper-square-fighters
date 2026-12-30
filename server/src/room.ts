// Wyzwanie przez link (ADR 0029): pokój z kodem na 24 godziny. Mecz tworzy serwer dopiero, gdy autor i gość są
// w pokoju razem. Klient podaje tylko kod i mecz, który ma już za sobą.
import { codeFromUuid, parseCode } from './codes';
import { isBlocked } from './friends';
import { readBody } from './groups';
import { requireUser } from './profile';
import { MODES, Mode, SYSTEM_USER_ID } from './ranking';
import { DUEL_MATCH } from './tournament';

export const ROOM_MS = 24 * 60 * 60 * 1000;
export const ROOMS_PER_HOUR = 10;
const HOUR_MS = 60 * 60 * 1000;
/** Ekran pokoju pyta co 2 s; po takiej ciszy gracza w nim nie ma. */
const PRESENT_MS = 5000;
/** Tylu gości naraz czeka na autora. Dalsi też widzą „czekaj”, ale miejsce w kolejce dostaną, gdy ktoś odejdzie. */
export const GUESTS_MAX = 10;
const WRITE_RETRIES = 20;

/** Właściciel: autor, jeden wiersz na gracza; znika razem z kontem. */
const ROOM_COLLECTION = 'rooms';
const ROOM_KEY = 'room';
/** Właściciel: system, klucz: kod, wartość: autor. Najwyżej jeden na autora. */
const CODE_COLLECTION = 'room_codes';

interface Seat {
  id: string;
  seenAt: number; // ostatnie odpytanie z ekranu pokoju
  done: boolean; // ma za sobą bieżący mecz
}

interface Room {
  code: string;
  mode: Mode;
  expiresAt: number;
  host: Seat;
  guests: Seat[]; // przed pierwszym meczem czekający w kolejności przyjścia, potem tylko drugi gracz pary
  matchId: string | null; // ostatni mecz; null = pary jeszcze nie ma
  createdAt: number[]; // nowe pokoje autora z ostatniej godziny
}

type RoomError = 'invalid' | 'limit' | 'not_found';

const refuse = (error: RoomError) => JSON.stringify({ error });
const newSeat = (id: string, seenAt: number): Seat => ({ id, seenAt, done: false });
const present = (seat: Seat, now: number) => now - seat.seenAt <= PRESENT_MS;

function readRoom(nk: nkruntime.Nakama, hostId: string): { room: Room | null; version: string } {
  const row = nk.storageRead([{ collection: ROOM_COLLECTION, key: ROOM_KEY, userId: hostId }])[0];
  // Kopia: zmiany nie mogą wrócić do obiektu odczytanego przed ponowieniem zapisu.
  return row ? { room: JSON.parse(JSON.stringify(row.value)), version: row.version } : { room: null, version: '*' };
}

const roomWrite = (room: Room, version: string): nkruntime.StorageWriteRequest => ({
  collection: ROOM_COLLECTION, key: ROOM_KEY, userId: room.host.id, value: room as unknown as { [key: string]: unknown },
  version, permissionRead: 0, permissionWrite: 0,
});

const codeKey = (code: string) => ({ collection: CODE_COLLECTION, key: code, userId: SYSTEM_USER_ID });

/** Odczyt, zmiana i zapis od nowa po konflikcie wersji: obaj gracze odpytują pokój naraz. */
function retry<T>(attempt: () => T): T {
  for (let i = 0; ; i++) {
    try {
      return attempt();
    } catch (e) {
      if (i >= WRITE_RETRIES) throw e;
    }
  }
}

function nickOf(nk: nkruntime.Nakama, userId: string): string | null {
  const user = nk.usersGetId([userId])[0];
  return user ? user.displayName || user.username : null;
}

/** Gość, z którym autor może teraz zagrać: pierwszy obecny. Blokada założona w trakcie czekania też się liczy. */
const waitingGuest = (nk: nkruntime.Nakama, room: Room, now: number) =>
  room.guests.find((g) => present(g, now) && !isBlocked(nk, room.host.id, g.id)) ?? null;

/** Własny pokój dla autora. */
function ownView(nk: nkruntime.Nakama, room: Room, now: number): string {
  const guest = waitingGuest(nk, room, now);
  return JSON.stringify({
    room: { code: room.code, mode: room.mode, expiresInMs: room.expiresAt - now, waiting: guest && nickOf(nk, guest.id) },
  });
}

/** Kasuje pokój gracza razem z kodem; z [expiredAt] tylko taki, który do tej chwili wygasł. */
export function forgetRoom(nk: nkruntime.Nakama, userId: string, expiredAt?: number): void {
  retry(() => {
    const { room, version } = readRoom(nk, userId);
    if (!room || (expiredAt !== undefined && expiredAt < room.expiresAt)) return;
    nk.multiUpdate(null, null, [{ collection: ROOM_COLLECTION, key: ROOM_KEY, userId, version }, codeKey(room.code)], null);
  });
}

/**
 * Nowy pokój; poprzedni i jego kod przestają działać. payload: {"mode"}.
 * Zwraca {room: {code, mode, expiresInMs, waiting}} albo {error}.
 */
export function rpcCreateRoom(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  const wanted = readBody(payload).mode;
  const mode = MODES.find((m) => m === wanted);
  if (!mode) return refuse('invalid');
  return retry(() => {
    const now = Date.now();
    const { room: old, version } = readRoom(nk, userId);
    const recent = (old ? old.createdAt : []).filter((at) => now - at < HOUR_MS);
    if (recent.length >= ROOMS_PER_HOUR) return refuse('limit');
    const room: Room = {
      code: codeFromUuid(nk.uuidv4()), mode, expiresAt: now + ROOM_MS, host: newSeat(userId, 0), guests: [], matchId: null,
      createdAt: recent.concat(now),
    };
    // Jedna transakcja: zajęty kod albo równoległy nowy pokój cofa całość i próbujemy od nowa.
    nk.multiUpdate(
      null,
      [roomWrite(room, version), { ...codeKey(room.code), value: { host: userId }, version: '*', permissionRead: 0, permissionWrite: 0 }],
      old ? [codeKey(old.code)] : null,
      null,
    );
    return ownView(nk, room, now);
  });
}

/** Własny aktywny pokój dla menu; nie liczy się jako obecność. Zwraca {room: {…} | null}, jak create_room. */
export function rpcGetRoom(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, _p: string): string {
  const userId = requireUser(ctx);
  const now = Date.now();
  const { room } = readRoom(nk, userId);
  if (room && now < room.expiresAt) return ownView(nk, room, now);
  if (room) forgetRoom(nk, userId, now);
  return JSON.stringify({ room: null });
}

/** Ważny pokój o tym kodzie, o ile gracz może do niego wejść. */
function findRoom(nk: nkruntime.Nakama, userId: string, code: string, now: number): { room: Room; version: string } | null {
  const row = nk.storageRead([codeKey(code)])[0];
  if (!row) return null;
  const { room, version } = readRoom(nk, row.value.host as string);
  if (!room || room.code !== code || now >= room.expiresAt) return null;
  return userId !== room.host.id && isBlocked(nk, userId, room.host.id) ? null : { room, version };
}

/** Zaczyna mecz, gdy obaj gracze są w pokoju i mają poprzedni za sobą. Zmienia [room] w miejscu. */
function startIfReady(nk: nkruntime.Nakama, room: Room, now: number): void {
  if (!present(room.host, now)) return;
  const guest = waitingGuest(nk, room, now);
  if (!guest) return;
  if (room.matchId !== null) {
    if (!room.host.done || !guest.done) return;
    // Najwyżej jeden żywy mecz na pokój: `done` podaje klient, więc bez tego para tworzyłaby mecze bez końca.
    if (nk.matchGet(room.matchId)) return;
  }
  // Mecz z nieudanego zapisu nie trafia do nikogo i sam znika po czasie na wejście.
  room.matchId = nk.matchCreate(DUEL_MATCH, {
    private: 'true', mode: room.mode, room: 'true', players: JSON.stringify([room.host.id, guest.id]),
  });
  room.host.done = false;
  guest.done = false;
  room.guests = [guest];
}

/**
 * Odpytanie z ekranu pokoju co 2 s; ustawia obecność. payload: {"code", "done"?: matchId, "look"?: true}.
 * `done` to mecz, który klient ma za sobą: serwer oddaje bieżący, dopóki gracz go tak nie zgłosi. Służy tylko do porównania.
 * `look` tylko podgląda pokój: bez obecności i bez startu meczu, na czas karteczek z zasadami.
 * Zwraca {state: "waiting" | "match", host, mode, expiresInMs, nick, matchId?}, {state: "taken"} albo {error: "not_found"};
 * `nick` to druga osoba, null = autor nie ma jeszcze pary. Zły, wygasły i obcy przez blokadę kod są nie do odróżnienia.
 */
export function rpcEnterRoom(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  const body = readBody(payload);
  const code = parseCode(body.code);
  if (!code) return refuse('not_found');
  return retry(() => {
    const now = Date.now();
    const found = findRoom(nk, userId, code, now);
    if (!found) return refuse('not_found');
    const { room, version } = found;
    const host = userId === room.host.id;
    let me = host ? room.host : room.guests.find((g) => g.id === userId);
    if (!me && room.matchId !== null) return JSON.stringify({ state: 'taken' });
    if (body.look !== true) {
      if (room.matchId === null) room.guests = room.guests.filter((g) => present(g, now) || g.id === userId);
      if (!me && room.guests.length < GUESTS_MAX) {
        me = newSeat(userId, now);
        room.guests.push(me);
      }
      if (me) {
        me.seenAt = now;
        if (room.matchId !== null && body.done === room.matchId) me.done = true;
        startIfReady(nk, room, now);
        nk.storageWrite([roomWrite(room, version)]);
      }
      // Autor wszedł razem z kimś innym z kolejki.
      if (!host && room.matchId !== null && room.guests[0].id !== userId) return JSON.stringify({ state: 'taken' });
    }
    const rival = host ? (room.matchId !== null ? room.guests[0].id : null) : room.host.id;
    const playing = me && room.matchId !== null && !me.done;
    return JSON.stringify({
      state: playing ? 'match' : 'waiting',
      host,
      mode: room.mode,
      expiresInMs: room.expiresAt - now,
      nick: rival && nickOf(nk, rival),
      ...(playing ? { matchId: room.matchId } : {}),
    });
  });
}
