// Kosmetyki (ADR 0022, 0023, 0025, 0036): co jest w sklepie, co gracz ma i co wybrał. Nie wpływają na mecz.
// Posiadanie zna tylko serwer: to zapisane rzeczy i zawartość kupionych pakietów, liczona przy każdym odczycie. Klient
// wybiera wyłącznie spośród darmowych i posiadanych.
// Te same listy są w client/lib/net/cosmetics.dart.
import { activeProducts, entitlementKey } from './entitlements';
import { withRetries } from './google_purchases';
import { AVATAR_PREFIX, readAvatar, requireUser } from './profile';

/** Liczba awatarów; ta sama co avatarNames w client/lib/ui/avatars.dart. Pierwsze FREE_AVATARS są darmowe. */
export const AVATAR_COUNT = 18;
const FREE_AVATARS = 4;
/** Awatary o numerach poniżej tego były kiedyś darmowe: kto takiego używa, ma go na zawsze (ADR 0022). */
const LEGACY_AVATARS = 8;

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
const PAID_BOARDS = ['lined', 'millimeter', 'cardboard', 'cream', 'mint', 'sky', 'lavender', 'bristolWhite', 'bristolPink'];

/** Styl rysowania własnych kratek. W odróżnieniu od kartki widzi go też rywal. */
const FREE_PEN = 'hatch';
const PAID_PENS = ['splat', 'highlighter', 'crayon', 'dots', 'crosses', 'spiral'];

/** Motyw całej gry. Tak jak kartkę widzi go tylko właściciel, więc nie trafia do MatchLook. */
const FREE_THEME = 'notebook';
const PAID_THEMES = ['chalkboard', 'wood', 'brick'];

/**
 * Pakiety z Google Play (ADR 0036) i ich zawartość. Rzecz dopisana do pakietu trafia od razu do wszystkich, którzy go kupili.
 * Te same produkty są w client/lib/net/purchases.dart, a zawartość w client/lib/purchases/style_pack.dart.
 */
export const STYLE_PACKS: { [product: string]: string[] } = {
  style_emotes: EMOTES.reduce<string[]>((all, c) => all.concat(c.paid.map((e) => `emote:${e}`)), []),
  style_avatars: Array.from({ length: AVATAR_COUNT - FREE_AVATARS }, (_, i) => `avatar:${FREE_AVATARS + i}`),
  style_boards: PAID_BOARDS.map((b) => `board:${b}`),
  style_pens: PAID_PENS.map((p) => `pen:${p}`),
  style_themes: PAID_THEMES.map((t) => `theme:${t}`),
  theme_chalkboard: ['theme:chalkboard'],
  theme_wood: ['theme:wood'],
  theme_brick: ['theme:brick'],
};

/** Storage gracza (znika razem z kontem), bez odczytu i zapisu dla klienta. */
const COLLECTION = 'cosmetics';
const OWNED_KEY = 'owned';
const LOADOUT_KEY = 'loadout';

interface Cosmetics {
  owned: string[]; // np. "avatar:4", "emote:wave", "board:lined", "pen:splat", "theme:chalkboard"; bez darmowych
  emotes: string[]; // po jednej z każdej kategorii
  board: string;
  pen: string;
  theme: string;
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

function penProblem(pen: unknown, owned: string[]): Refusal | null {
  if (pen === FREE_PEN) return null;
  if (typeof pen !== 'string' || PAID_PENS.indexOf(pen) < 0) return 'invalid';
  return owned.indexOf(`pen:${pen}`) >= 0 ? null : 'not_owned';
}

function themeProblem(theme: unknown, owned: string[]): Refusal | null {
  if (theme === FREE_THEME) return null;
  if (typeof theme !== 'string' || PAID_THEMES.indexOf(theme) < 0) return 'invalid';
  return owned.indexOf(`theme:${theme}`) >= 0 ? null : 'not_owned';
}

interface Owned {
  saved: string[]; // na stałe, bez rzeczy z pakietów
  packs: string[]; // kupione pakiety
  revision: number;
  version: string;
}

/** Jeden odczyt rzeczy zapisanych i pakietów. */
function readOwned(nk: nkruntime.Nakama, userId: string): Owned {
  const rows = nk.storageRead([
    { collection: COLLECTION, key: OWNED_KEY, userId },
    ...Object.keys(STYLE_PACKS).map((product) => entitlementKey(userId, product)),
  ]);
  const row = rows.filter((r) => r.collection === COLLECTION)[0];
  return {
    saved: row ? (row.value.items as string[]) : [],
    packs: activeProducts(rows),
    revision: row?.value.revision ?? 0,
    version: row ? row.version : '*',
  };
}

/** Rzeczy zapisane razem z zawartością pakietów, bez powtórzeń. */
function itemsOf(saved: string[], packs: string[]): string[] {
  return packs.reduce((all, p) => all.concat(STYLE_PACKS[p].filter((item) => all.indexOf(item) < 0)), saved);
}

/**
 * Zapis rzeczy gracza przy każdej zmianie awatara albo pakietu z awatarami. Wersja w Nakamie to skrót treści, więc
 * dopiero nowy numer [Owned.revision] wykrywa, że zakup i awatar zmieniły się naraz.
 */
function ownedWrite(userId: string, saved: string[], owned: Owned): nkruntime.StorageWriteRequest {
  return {
    collection: COLLECTION, key: OWNED_KEY, userId, value: { items: saved, revision: owned.revision + 1 },
    version: owned.version, permissionRead: 0, permissionWrite: 0,
  };
}

function currentAvatar(nk: nkruntime.Nakama, userId: string): number | null {
  return readAvatar(nk.usersGetId([userId])[0]?.avatarUrl);
}

function readLoadout(nk: nkruntime.Nakama, userId: string): { [key: string]: any } | undefined {
  return nk.storageRead([{ collection: COLLECTION, key: LOADOUT_KEY, userId }])[0]?.value;
}

/**
 * Zapisane rzeczy razem z dawnym darmowym awatarem [avatar], którego gracz używa. Awatara z pakietu nie dopisuje:
 * po zwrocie pieniędzy zostałby na zawsze.
 */
function withLegacy({ saved, packs }: Owned, avatar: number | null): string[] {
  return avatar !== null && avatar < LEGACY_AVATARS && avatarProblem(avatar, itemsOf(saved, packs)) === 'not_owned'
    ? saved.concat(`avatar:${avatar}`) : saved;
}

/** Czy gracz może mieć awatar [wanted]; null = może. */
export function avatarRefusal(nk: nkruntime.Nakama, userId: string, wanted: unknown): Refusal | null {
  const owned = readOwned(nk, userId);
  return avatarProblem(wanted, itemsOf(withLegacy(owned, currentAvatar(nk, userId)), owned.packs));
}

/** Zmienia awatar. Używany dawny darmowy zapisuje jako posiadany, żeby gracz mógł do niego wrócić. */
export function changeAvatar(nk: nkruntime.Nakama, userId: string, wanted: unknown): Refusal | null {
  return withRetries(() => {
    const owned = readOwned(nk, userId); // przed awatarem: patrz ownedWrite
    const saved = withLegacy(owned, currentAvatar(nk, userId));
    const problem = avatarProblem(wanted, itemsOf(saved, owned.packs));
    if (problem) return problem;
    nk.multiUpdate([{ userId, avatarUrl: `${AVATAR_PREFIX}${wanted}` }], [ownedWrite(userId, saved, owned)], null, null);
    return null;
  });
}

/** Zmiany konta i storage do zapisania w jednej transakcji. */
export interface Changes {
  accounts: nkruntime.UserUpdateAccount[];
  writes: nkruntime.StorageWriteRequest[];
}

/**
 * Co zmienić razem z zakupami gracza. [products]: czy po zmianie ma dany produkt. Awatar siedzi w koncie i widzą go inni,
 * więc utracony wraca do pierwszego darmowego; dawny darmowy zapisujemy, zanim pakiet zatrze różnicę.
 * Reszta wyglądu wraca do darmowej sama, przy odczycie.
 */
export function packChanges(nk: nkruntime.Nakama, userId: string, products: { [product: string]: boolean }): Changes {
  const changed = Object.keys(products);
  if (!changed.some((p) => (STYLE_PACKS[p] ?? []).some((item) => item.indexOf('avatar:') === 0))) {
    return { accounts: [], writes: [] };
  }
  const owned = readOwned(nk, userId); // przed awatarem: patrz ownedWrite
  const avatar = currentAvatar(nk, userId);
  const saved = withLegacy(owned, avatar);
  const packs = owned.packs.filter((p) => products[p] !== false).concat(changed.filter((p) => products[p] && STYLE_PACKS[p]));
  const lost = avatar !== null && avatarProblem(avatar, itemsOf(saved, packs)) !== null;
  return {
    accounts: lost ? [{ userId, avatarUrl: `${AVATAR_PREFIX}0` }] : [],
    writes: [ownedWrite(userId, saved, owned)],
  };
}

/** Stan gracza. Wybór, którego gracz już nie ma (np. po zwrocie zakupu), wraca do darmowego. */
function readCosmetics(nk: nkruntime.Nakama, userId: string): Cosmetics {
  const mine = readOwned(nk, userId);
  const owned = itemsOf(withLegacy(mine, currentAvatar(nk, userId)), mine.packs);
  const saved = readLoadout(nk, userId);
  return {
    owned,
    emotes: DEFAULT_EMOTES.map((free, i) => (emoteProblem(saved?.emotes?.[i], i, owned) ? free : saved!.emotes[i])),
    board: boardProblem(saved?.board, owned) ? FREE_BOARD : saved!.board,
    pen: penProblem(saved?.pen, owned) ? FREE_PEN : saved!.pen,
    theme: themeProblem(saved?.theme, owned) ? FREE_THEME : saved!.theme,
  };
}

/** Co rywal zobaczy w meczu: awatar, styl rysowania i emotki, które gracz może wysłać (darmowe i posiadane). */
export interface MatchLook {
  avatar: number;
  emotes: string[];
  pen: string;
}

export const DEFAULT_LOOK: MatchLook = {
  avatar: 0, emotes: EMOTES.reduce<string[]>((all, c) => all.concat(c.free), []), pen: FREE_PEN,
};

export function readMatchLook(nk: nkruntime.Nakama, userId: string): MatchLook {
  const { saved, packs } = readOwned(nk, userId);
  const items = itemsOf(saved, packs);
  const pen = readLoadout(nk, userId)?.pen;
  return {
    avatar: currentAvatar(nk, userId) ?? DEFAULT_LOOK.avatar,
    emotes: EMOTES.reduce<string[]>(
      (all, c) => all.concat(c.free, c.paid.filter((e) => items.indexOf(`emote:${e}`) >= 0)), []),
    pen: penProblem(pen, items) ? FREE_PEN : pen,
  };
}

/** Własne kosmetyki: {owned, emotes, board, pen, theme}. */
export function rpcGetCosmetics(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, _p: string): string {
  return JSON.stringify(readCosmetics(nk, requireUser(ctx)));
}

/**
 * Zmiana wyboru. payload: {"emotes"?: string[6], "board"?: string, "pen"?: string, "theme"?: string}.
 * Zwraca kosmetyki albo {error}.
 */
export function rpcUpdateCosmetics(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  let body: { emotes?: unknown; board?: unknown; pen?: unknown; theme?: unknown } | null = null;
  try {
    body = JSON.parse(payload);
  } catch (e) {
    // zły JSON: odpowiedź niżej
  }
  const refuse = (error: Refusal) => JSON.stringify({ error });
  if (!body || typeof body !== 'object') return refuse('invalid');
  if (body.emotes === undefined && body.board === undefined && body.pen === undefined && body.theme === undefined) {
    return refuse('invalid');
  }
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
  if (body.pen !== undefined) {
    const problem = penProblem(body.pen, next.owned);
    if (problem) return refuse(problem);
    next.pen = body.pen as string;
  }
  if (body.theme !== undefined) {
    const problem = themeProblem(body.theme, next.owned);
    if (problem) return refuse(problem);
    next.theme = body.theme as string;
  }
  nk.storageWrite([{
    collection: COLLECTION,
    key: LOADOUT_KEY,
    userId,
    value: { emotes: next.emotes, board: next.board, pen: next.pen, theme: next.theme },
    permissionRead: 0,
    permissionWrite: 0,
  }]);
  return JSON.stringify(next);
}
