// Turniej w grupie (ADR 0015): poczekalnia, drabinka i awans. Stan leży w storage serwera, a mecze par
// zgłaszają wynik przez reportPair. Klient tylko prosi o wejście i start; o awansie decyduje serwer.
import { addTournamentBonus } from './group_ranking';
import { rng } from './moment';
import { Mode, SYSTEM_USER_ID } from './ranking';

/** Nazwa handlera meczu 1v1 (rejestruje go main.ts). */
export const DUEL_MATCH = 'duel';
export const TOURNAMENT_COLLECTION = 'group_tournaments';
export const TOURNAMENT_MIN_PLAYERS = 3;
/** Drabinka jest na 10 osób także w grupie z dokupionymi miejscami (ADR 0034). */
const TOURNAMENT_MAX_PLAYERS = 10;
/** Premia za wygranie turnieju tylko od tylu graczy: w mniejszym gronie za łatwo ją nabijać. */
export const BONUS_MIN_PLAYERS = 4;
export const LOBBY_EXPIRES_MS = 10 * 60 * 1000;
/** Tyle remisów tej samej pary rozstrzyga los. */
const DRAWS_MAX = 2;
const WRITE_RETRIES = 20;

/** Jak para się skończyła: mecz, los po remisach, rywal nie wszedł, wolny los. */
export type PairEnd = 'match' | 'lots' | 'no_show' | 'bye';

export interface Pair {
  a: string;
  b: string | null; // null = wolny los
  winner: string | null; // null przy zakończonej parze: nikt nie wszedł do meczu
  end: PairEnd | null; // null = jeszcze trwa
  score: number[] | null; // kratki [a, b]
  matchId: string | null;
  draws: number;
  gained: number; // punkty grupy zdobyte przez zwycięzcę
}

export interface Tournament {
  id: string;
  mode: Mode;
  creator: string;
  createdAt: number;
  seed: number;
  players: string[];
  rounds: Pair[][]; // puste = poczekalnia
  champion: string | null;
  bonus: boolean;
}

/** `current`: poczekalnia albo trwający turniej; `last`: ostatni rozegrany do końca. */
export interface Tournaments {
  current: Tournament | null;
  last: Tournament | null;
}

export interface PairResult {
  winner: string | null; // null = remis albo nikt nie wszedł
  end: 'match' | 'draw' | 'no_show';
  scores: { [userId: string]: number } | null;
  gained: number;
}

const newPair = (a: string, b: string | null): Pair => ({
  a, b, winner: b === null ? a : null, end: b === null ? 'bye' : null, score: null, matchId: null, draws: 0, gained: 0,
});

/** Gracz, który wyszedł z grupy, zostaje w drabince pod nazwą zastępczą, bez swojego identyfikatora. */
const isGone = (id: string) => id.indexOf('gone-') === 0;

/** Nazwa gracza meczu w drabince: własny identyfikator albo zastępcza, gdy wyszedł z grupy w trakcie meczu. */
function nameInPair(p: Pair, userId: string): string | null {
  if (userId === p.a || userId === p.b) return userId;
  return [p.a, p.b].find((id) => id !== null && isGone(id)) ?? null;
}

function pairScore(p: Pair, scores: { [userId: string]: number }): number[] {
  const of = (name: string | null) => scores[Object.keys(scores).find((id) => nameInPair(p, id) === name) ?? ''] ?? 0;
  return [of(p.a), of(p.b)];
}

/** Pierwsza runda: losowe pary i tyle wolnych losów, żeby w następnej została potęga dwójki. */
export function firstRound(players: string[], seed: number): Pair[] {
  const random = rng(seed);
  const order = players.slice();
  for (let i = order.length - 1; i > 0; i--) {
    const j = Math.floor(random() * (i + 1));
    [order[i], order[j]] = [order[j], order[i]];
  }
  let slots = 1;
  while (slots * 2 < order.length) slots *= 2;
  const matches = order.length - slots;
  const pairs: Pair[] = [];
  for (let i = 0; i < matches; i++) pairs.push(newPair(order[2 * i], order[2 * i + 1]));
  for (const id of order.slice(2 * matches)) pairs.push(newPair(id, null));
  return pairs;
}

/** Dokłada kolejne rundy, dopóki bieżąca jest rozegrana. true = turniej skończony. */
function advance(t: Tournament): boolean {
  for (;;) {
    const round = t.rounds[t.rounds.length - 1];
    if (round.some((p) => p.end === null)) return false;
    const left = round.map((p) => p.winner).filter((id): id is string => id !== null && !isGone(id));
    if (left.length <= 1) {
      t.champion = left[0] ?? null;
      // Bez wygranego punktowanego meczu nie ma premii: limit pary i flaga autoklikera obejmują też ją.
      t.bonus = t.players.length >= BONUS_MIN_PLAYERS &&
        t.rounds.some((r) => r.some((p) => p.winner === t.champion && p.gained > 0));
      return true;
    }
    const next: Pair[] = [];
    for (let i = 0; i < left.length; i += 2) next.push(newPair(left[i], left[i + 1] ?? null));
    t.rounds.push(next);
  }
}

/**
 * Tworzy mecze par, które czekają na mecz. Do meczu wejdą tylko ci dwaj gracze.
 * Mecz z nieudanego zapisu stanu nie trafia do nikogo i sam znika po czasie na wejście.
 */
function openMatches(nk: nkruntime.Nakama, groupId: string, t: Tournament): void {
  for (const p of t.rounds[t.rounds.length - 1]) {
    if (p.end !== null || p.matchId) continue;
    p.matchId = nk.matchCreate(DUEL_MATCH, {
      private: 'true', mode: t.mode, group: groupId, tournament: 'true', players: JSON.stringify([p.a, p.b]),
    });
  }
}

function isLive(nk: nkruntime.Nakama, t: Tournament, now: number): boolean {
  if (t.rounds.length === 0) return now - t.createdAt < LOBBY_EXPIRES_MS;
  // Restart serwera kasuje mecze, więc turnieju nie da się dokończyć.
  return t.rounds[t.rounds.length - 1].every((p) => p.end !== null || (p.matchId !== null && !!nk.matchGet(p.matchId)));
}

function read(nk: nkruntime.Nakama, groupId: string): { value: Tournaments; version: string } {
  const obj = nk.storageRead([{ collection: TOURNAMENT_COLLECTION, key: groupId, userId: SYSTEM_USER_ID }])[0];
  if (!obj) return { value: { current: null, last: null }, version: '*' };
  // Kopia: zmiany nie mogą wrócić do obiektu odczytanego przed ponowieniem zapisu.
  return { value: JSON.parse(JSON.stringify(obj.value)), version: obj.version };
}

/** Turnieje grupy bez poczekalni po terminie i turnieju przerwanego restartem. */
export function readTournaments(nk: nkruntime.Nakama, groupId: string, now: number): Tournaments {
  const { value } = read(nk, groupId);
  if (value.current && !isLive(nk, value.current, now)) value.current = null;
  return value;
}

/** [change] zmienia stan w miejscu; false = nie ma czego zapisać. */
function update(nk: nkruntime.Nakama, groupId: string, change: (t: Tournaments) => boolean): Tournaments {
  for (let i = 0; ; i++) {
    const { value, version } = read(nk, groupId);
    if (!change(value)) return value;
    try {
      // Wersja chroni przed zgubieniem wyniku, gdy dwie pary kończą naraz.
      nk.storageWrite([{
        collection: TOURNAMENT_COLLECTION, key: groupId, userId: SYSTEM_USER_ID,
        value: value as unknown as { [key: string]: unknown }, version, permissionRead: 0, permissionWrite: 0,
      }]);
      return value;
    } catch (e) {
      if (i >= WRITE_RETRIES) throw e;
    }
  }
}

export type TournamentError = 'busy' | 'no_tournament' | 'full' | 'started' | 'not_creator' | 'too_few';

/** Zakłada poczekalnię; zakładający od razu w niej jest. */
export function createTournament(
  nk: nkruntime.Nakama, groupId: string, userId: string, mode: Mode, now: number,
): TournamentError | null {
  let error: TournamentError | null = null;
  update(nk, groupId, (t) => {
    error = t.current && isLive(nk, t.current, now) ? 'busy' : null;
    if (error) return false;
    t.current = {
      id: nk.uuidv4(), mode, creator: userId, createdAt: now, seed: Math.floor(Math.random() * 2 ** 31),
      players: [userId], rounds: [], champion: null, bonus: false,
    };
    return true;
  });
  return error;
}

/** Zmiana w poczekalni; [change] zwraca powód odmowy. */
function inLobby(
  nk: nkruntime.Nakama, groupId: string, now: number, change: (t: Tournament) => TournamentError | null,
): TournamentError | null {
  let error: TournamentError | null = null;
  update(nk, groupId, (all) => {
    const t = all.current;
    if (!t || !isLive(nk, t, now)) error = 'no_tournament';
    else error = t.rounds.length > 0 ? 'started' : change(t);
    if (all.current && all.current.players.length === 0) all.current = null;
    return error === null;
  });
  return error;
}

export const joinTournament = (nk: nkruntime.Nakama, groupId: string, userId: string, now: number) =>
  inLobby(nk, groupId, now, (t) => {
    if (t.players.indexOf(userId) >= 0) return null;
    if (t.players.length >= TOURNAMENT_MAX_PLAYERS) return 'full';
    t.players.push(userId);
    return null;
  });

export const leaveTournament = (nk: nkruntime.Nakama, groupId: string, userId: string, now: number) =>
  inLobby(nk, groupId, now, (t) => {
    leaveLobby(t, userId);
    return null;
  });

/** Po zakładającym poczekalnię przejmuje kolejny gracz. */
function leaveLobby(t: Tournament, userId: string): void {
  t.players = t.players.filter((id) => id !== userId);
  if (t.creator === userId) t.creator = t.players[0] ?? '';
}

export const startTournament = (nk: nkruntime.Nakama, groupId: string, userId: string, now: number) =>
  inLobby(nk, groupId, now, (t) => {
    if (t.creator !== userId) return 'not_creator';
    if (t.players.length < TOURNAMENT_MIN_PLAYERS) return 'too_few';
    t.rounds = [firstRound(t.players, t.seed)];
    openMatches(nk, groupId, t);
    return null;
  });

/**
 * Wynik meczu pary. Liczy się tylko bieżący mecz pary, więc drugi raz ten sam wynik nic nie zmienia.
 * Nigdy nie rzuca wyjątku: nieudany zapis kończy turniej (mecz znika), a nie mecz graczy.
 */
export function reportPair(
  nk: nkruntime.Nakama, logger: nkruntime.Logger, groupId: string, matchId: string, result: PairResult, now: number,
): void {
  try {
    let finished: Tournament | null = null;
    update(nk, groupId, (all) => {
      finished = null;
      const t = all.current;
      const round = t ? t.rounds[t.rounds.length - 1] : undefined;
      const index = round ? round.findIndex((p) => p.matchId === matchId && p.end === null) : -1;
      if (!t || !round || index < 0) return false;
      const p = round[index];
      p.score = result.scores ? pairScore(p, result.scores) : null;
      if (result.end === 'draw') {
        p.draws++;
        if (p.draws < DRAWS_MAX) {
          p.matchId = null; // powtórka w nowym meczu
        } else {
          p.end = 'lots';
          p.winner = rng(t.seed + t.rounds.length * 100 + index)() < 0.5 ? p.a : p.b;
        }
      } else {
        p.end = result.end;
        // Zwycięzca, który wyszedł z grupy, zostaje w wyniku pod nazwą zastępczą; dalej nie gra (advance).
        p.winner = result.winner === null ? null : nameInPair(p, result.winner);
        p.gained = p.winner ? result.gained : 0;
      }
      if (advance(t)) {
        finished = t;
        all.last = t;
        all.current = null;
      } else {
        openMatches(nk, groupId, t);
      }
      return true;
    });
    const done = finished as Tournament | null;
    if (done && done.champion && done.bonus) addTournamentBonus(nk, logger, groupId, done.mode, done.champion, now);
  } catch (e) {
    logger.error(`Turniej: zapis wyniku meczu ${matchId} nieudany`);
  }
}

/** Gracz wyszedł z grupy albo usunął konto: znika z poczekalni, a z drabinek jego identyfikator. */
export function forgetTournamentPlayer(nk: nkruntime.Nakama, groupId: string, userId: string): void {
  const without = (t: Tournament | null): Tournament | null => {
    if (!t || t.players.indexOf(userId) < 0) return t;
    if (t.rounds.length > 0) return JSON.parse(JSON.stringify(t).split(userId).join(`gone-${t.players.indexOf(userId)}`));
    leaveLobby(t, userId);
    return t.players.length > 0 ? t : null;
  };
  update(nk, groupId, (all) => {
    if (JSON.stringify(all).indexOf(userId) < 0) return false;
    all.current = without(all.current);
    all.last = without(all.last);
    return true;
  });
}

export function deleteTournaments(nk: nkruntime.Nakama, groupId: string): void {
  nk.storageDelete([{ collection: TOURNAMENT_COLLECTION, key: groupId, userId: SYSTEM_USER_ID }]);
}

/** Turnieje dla gracza [userId]: identyfikator meczu widzi tylko para, która go gra. */
export function tournamentsView(all: Tournaments, userId: string, now: number) {
  const view = (t: Tournament | null) => t && {
    id: t.id,
    mode: t.mode,
    creator: t.creator,
    players: t.players,
    expiresInMs: t.rounds.length === 0 ? t.createdAt + LOBBY_EXPIRES_MS - now : 0,
    rounds: t.rounds.map((r) => r.map((p) => ({
      a: p.a, b: p.b, winner: p.winner, end: p.end, score: p.score,
      matchId: p.end === null && (p.a === userId || p.b === userId) ? p.matchId : null,
    }))),
    champion: t.champion,
    bonus: t.bonus,
  };
  return { current: view(all.current), last: view(all.last) };
}
