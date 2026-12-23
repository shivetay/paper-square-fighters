// Kosmetyki (ADR 0022): co jest w sklepie, co gracz ma i co wybrał. Nie wpływają na mecz.
// Posiadanie zna i zapisuje tylko serwer; klient wybiera wyłącznie spośród darmowych i posiadanych.
// Te same listy są w client/lib/net/cosmetics.dart.
import { readAvatar, requireUser } from './profile';

/** Liczba awatarów; ta sama co avatarNames w client/lib/ui/avatars.dart. Pierwsze FREE_AVATARS są darmowe. */
export const AVATAR_COUNT = 18;
const FREE_AVATARS = 4;

/** Emotki według kategorii. Kolejność kategorii to kolejność sześciu miejsc gracza. */
const EMOTES: { free: string[]; paid: string[] }[] = [
  { free: ['hello'], paid: ['wave'] }, // powitanie
  { free: ['oops'], paid: ['brokenPencil'] }, // smutek
  { free: ['bringItOn'], paid: ['tooSlow'] }, // wyzwanie
  { free: ['haha'], paid: ['moustache'] }, // śmieszna
  { free: ['gg'], paid: ['bye'] }, // pożegnanie
  { free: ['niceMove', 'fast'], paid: ['superstar'] }, // uznanie
];
export const DEFAULT_EMOTES = EMOTES.map((c) => c.free[0]);

const FREE_BOARD = 'grid';
const PAID_BOARDS = ['lined', 'millimeter', 'cardboard'];

/** Storage gracza (znika razem z kontem), bez odczytu i zapisu dla klienta. */
const COLLECTION = 'cosmetics';
const OWNED_KEY = 'owned';
const LOADOUT_KEY = 'loadout';

interface Cosmetics {
  owned: string[]; // np. "avatar:4", "emote:wave", "board:lined"; bez darmowych
  emotes: string[]; // po jednej z każdej kategorii
  board: string;
}

type Refusal = 'invalid' | 'not_owned';

function avatarProblem(avatar: unknown, owned: string[]): Refusal | null {
  if (typeof avatar !== 'number' || Math.floor(avatar) !== avatar || avatar < 0 || avatar >= AVATAR_COUNT) return 'invalid';
  return avatar < FREE_AVATARS || owned.indexOf(`avatar:${avatar}`) >= 0 ? null : 'not_owned';
}

function emoteProblem(emote: unknown, category: number, owned: string[]): Refusal | null {
  const { free, paid } = EMOTES[category];
  if (typeof emote !== 'string') return 'invalid';
  if (free.indexOf(emote) >= 0) return null;
  if (paid.indexOf(emote) < 0) return 'invalid';
  return owned.indexOf(`emote:${emote}`) >= 0 ? null : 'not_owned';
}

function boardProblem(board: unknown, owned: string[]): Refusal | null {
  if (board === FREE_BOARD) return null;
  if (typeof board !== 'string' || PAID_BOARDS.indexOf(board) < 0) return 'invalid';
  return owned.indexOf(`board:${board}`) >= 0 ? null : 'not_owned';
}

function readOwned(nk: nkruntime.Nakama, userId: string): { items: string[]; version: string } {
  const row = nk.storageRead([{ collection: COLLECTION, key: OWNED_KEY, userId }])[0];
  return { items: row ? (row.value.items as string[]) : [], version: row ? row.version : '*' };
}

/** Rzeczy gracza razem z awatarem [avatar], którego używa: awatary 4–7 były kiedyś darmowe. */
function withCurrent(items: string[], avatar: number | null): string[] {
  return avatar !== null && avatarProblem(avatar, items) === 'not_owned' ? items.concat(`avatar:${avatar}`) : items;
}

/**
 * Sprawdza zmianę awatara z [current] na [wanted]; null = wolno. Używany dawny darmowy awatar zapisuje
 * jako posiadany, żeby gracz mógł do niego wrócić.
 */
export function avatarChange(nk: nkruntime.Nakama, userId: string, current: number | null, wanted: unknown): Refusal | null {
  const { items, version } = readOwned(nk, userId);
  const owned = withCurrent(items, current);
  const problem = avatarProblem(wanted, owned);
  if (problem || owned === items) return problem;
  nk.storageWrite([{
    collection: COLLECTION, key: OWNED_KEY, userId, value: { items: owned }, version, permissionRead: 0, permissionWrite: 0,
  }]);
  return null;
}

/** Stan gracza. Wybór, którego gracz już nie ma (np. po zwrocie zakupu), wraca do darmowego. */
function readCosmetics(nk: nkruntime.Nakama, userId: string): Cosmetics {
  const avatar = readAvatar(nk.usersGetId([userId])[0]?.avatarUrl);
  const owned = withCurrent(readOwned(nk, userId).items, avatar);
  const saved = nk.storageRead([{ collection: COLLECTION, key: LOADOUT_KEY, userId }])[0]?.value;
  return {
    owned,
    emotes: DEFAULT_EMOTES.map((free, i) => (emoteProblem(saved?.emotes?.[i], i, owned) ? free : saved!.emotes[i])),
    board: boardProblem(saved?.board, owned) ? FREE_BOARD : saved!.board,
  };
}

/** Co rywal zobaczy w meczu: awatar i emotki, które gracz może wysłać (darmowe i posiadane). */
export interface MatchLook {
  avatar: number;
  emotes: string[];
}

export const DEFAULT_LOOK: MatchLook = { avatar: 0, emotes: EMOTES.reduce<string[]>((all, c) => all.concat(c.free), []) };

export function readMatchLook(nk: nkruntime.Nakama, userId: string): MatchLook {
  const { items } = readOwned(nk, userId);
  return {
    avatar: readAvatar(nk.usersGetId([userId])[0]?.avatarUrl) ?? DEFAULT_LOOK.avatar,
    emotes: EMOTES.reduce<string[]>(
      (all, c) => all.concat(c.free, c.paid.filter((e) => items.indexOf(`emote:${e}`) >= 0)), []),
  };
}

/** Własne kosmetyki: {owned, emotes, board}. */
export function rpcGetCosmetics(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, _p: string): string {
  return JSON.stringify(readCosmetics(nk, requireUser(ctx)));
}

/** Zmiana wyboru. payload: {"emotes"?: string[6], "board"?: string}. Zwraca kosmetyki albo {error}. */
export function rpcUpdateCosmetics(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  let body: { emotes?: unknown; board?: unknown } | null = null;
  try {
    body = JSON.parse(payload);
  } catch (e) {
    // zły JSON: odpowiedź niżej
  }
  const refuse = (error: Refusal) => JSON.stringify({ error });
  if (!body || typeof body !== 'object' || (body.emotes === undefined && body.board === undefined)) return refuse('invalid');
  const next = readCosmetics(nk, userId);
  if (body.emotes !== undefined) {
    const emotes = body.emotes;
    if (!Array.isArray(emotes) || emotes.length !== EMOTES.length) return refuse('invalid');
    for (let i = 0; i < emotes.length; i++) {
      const problem = emoteProblem(emotes[i], i, next.owned);
      if (problem) return refuse(problem);
    }
    next.emotes = emotes;
  }
  if (body.board !== undefined) {
    const problem = boardProblem(body.board, next.owned);
    if (problem) return refuse(problem);
    next.board = body.board as string;
  }
  nk.storageWrite([{
    collection: COLLECTION,
    key: LOADOUT_KEY,
    userId,
    value: { emotes: next.emotes, board: next.board },
    permissionRead: 0,
    permissionWrite: 0,
  }]);
  return JSON.stringify(next);
}
