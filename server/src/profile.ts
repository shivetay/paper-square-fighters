// Profil gracza (ADR 0003, ADR 0012): nick, awatar i usuwanie konta. Zmienia je tylko serwer, przez RPC.
// Nick małymi literami to nazwa konta Nakamy (unikalność pilnuje baza), pisownia gracza to displayName.
import { avatarRefusal, changeAvatar } from './cosmetics';
import { leaveAllGroups } from './groups';
import { releasePurchases } from './purchases';
import { deleteRankingData } from './ranking';
import { forgetRoom } from './room';

export const NICK_COOLDOWN_MS = 7 * 24 * 60 * 60 * 1000;

const NICK_PATTERN = /^[A-Za-z0-9_]{3,16}$/;
const PROFILE_COLLECTION = 'profile';
const NICK_KEY = 'nick';
export const AVATAR_PREFIX = 'avatar:';
/** Awatar niewybrany, ale pole zajęte, żeby Nakama nie wpisała w nie zdjęcia z Google (google.ts). */
export const NO_AVATAR = AVATAR_PREFIX;
/** Najwięcej nicków na jedno zapytanie get_nicks. */
const NICKS_MAX = 100;
export const UUID_PATTERN = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;

/** Rdzenie wulgaryzmów (PL i EN) szukane w środku nicku, więc bez krótkich, które trafiają w zwykłe słowa. */
const PROFANITY = [
  'kurw', 'kurew', 'chuj', 'huj', 'jeba', 'jebi', 'zjeb', 'pierdol', 'pierdal', 'pizd', 'cipa', 'cipk', 'kutas',
  'dziwk', 'cwel', 'pedal', 'ciota',
  'fuck', 'shit', 'cunt', 'nigger', 'nigga', 'faggot', 'whore', 'slut', 'bitch', 'asshole', 'dickhead', 'cocksuck',
  'pussy', 'penis', 'vagina', 'retard', 'rapist', 'porn', 'hitler', 'nazi',
];
const LEET: { [c: string]: string } = { 0: 'o', 1: 'i', 3: 'e', 4: 'a', 5: 's', 7: 't' };
const PLAIN: { [c: string]: string } = { ą: 'a', ć: 'c', ę: 'e', ł: 'l', ń: 'n', ó: 'o', ś: 's', ź: 'z', ż: 'z' };

const NICK_FIRST = ['Ink', 'Paper', 'Doodle', 'Blue', 'Red', 'Tiny', 'Swift', 'Lucky', 'Sharp', 'Bold', 'Quick', 'Brave'];
const NICK_SECOND = ['Fox', 'Owl', 'Cat', 'Bear', 'Wolf', 'Crab', 'Frog', 'Hawk', 'Moth', 'Panda', 'Tiger', 'Otter'];

export type NickError = 'invalid' | 'profanity' | 'taken' | 'cooldown';

interface Profile {
  nick: string;
  avatar: number | null; // null = gracz jeszcze nie wybrał
  nextNickAt: number; // kiedy można znów zmienić nick; 0 = od razu
  google: boolean; // czy konto jest powiązane z Google; samego identyfikatora klient nie dostaje
}

/** Filtr wulgaryzmów w nicku i w słowie nazwy grupy: także z cyframi zamiast liter, separatorami i powtórzeniami. */
export function hasProfanity(word: string): boolean {
  const letters = word.toLowerCase()
    .replace(/[0-9]/g, (d) => LEET[d] ?? '')
    .replace(/[ąćęłńóśźż]/g, (c) => PLAIN[c])
    .replace(/[_-]/g, '');
  const variants = [letters, letters.replace(/(.)\1+/g, '$1'), letters.replace(/(.)\1{2,}/g, '$1$1')];
  return variants.some((v) => PROFANITY.some((p) => v.indexOf(p) >= 0));
}

/** Co jest nie tak z nickiem; null = dobry. Nie sprawdza, czy jest wolny. */
export function nickProblem(nick: unknown): 'invalid' | 'profanity' | null {
  if (typeof nick !== 'string' || !NICK_PATTERN.test(nick)) return 'invalid';
  return hasProfanity(nick) ? 'profanity' : null;
}

/** Nick na start, np. InkFox4821. Nie jest zasadą meczu, więc losowość nie idzie z ziarna. */
export function randomNick(): string {
  const pick = (list: string[]) => list[Math.floor(Math.random() * list.length)];
  return `${pick(NICK_FIRST)}${pick(NICK_SECOND)}${1000 + Math.floor(Math.random() * 9000)}`;
}

export function requireUser(ctx: nkruntime.Context): string {
  if (!ctx.userId) throw Error('wymagane zalogowanie');
  return ctx.userId;
}

function readNickChange(nk: nkruntime.Nakama, userId: string): { nextNickAt: number; version: string } {
  const obj = nk.storageRead([{ collection: PROFILE_COLLECTION, key: NICK_KEY, userId }])[0];
  const changedAt = obj?.value?.changedAt;
  return {
    nextNickAt: typeof changedAt === 'number' ? changedAt + NICK_COOLDOWN_MS : 0,
    version: obj ? obj.version : '*',
  };
}

/** Numer awatara z pola avatarUrl konta; null = gracz jeszcze nie wybrał. */
export function readAvatar(url: string | undefined): number | null {
  return url && url.indexOf(AVATAR_PREFIX) === 0 && url !== NO_AVATAR ? Number(url.slice(AVATAR_PREFIX.length)) : null;
}

export function readProfile(nk: nkruntime.Nakama, userId: string): Profile {
  const user = nk.usersGetId([userId])[0];
  if (!user) throw Error('konto nie istnieje');
  return {
    nick: user.displayName || user.username,
    avatar: readAvatar(user.avatarUrl),
    nextNickAt: readNickChange(nk, userId).nextNickAt,
    google: !!user.googleId,
  };
}

/** Zmienia nick, jeśli wolno. Zwraca powód odmowy albo null. */
function changeNick(nk: nkruntime.Nakama, userId: string, nick: unknown): { error: NickError; nextNickAt?: number } | null {
  const problem = nickProblem(nick);
  if (problem) return { error: problem };
  const wanted = nick as string;
  if (readProfile(nk, userId).nick === wanted) return null;
  const now = Date.now();
  const { nextNickAt, version } = readNickChange(nk, userId);
  if (now < nextNickAt) return { error: 'cooldown', nextNickAt };
  const username = wanted.toLowerCase();
  if (nk.usersGetUsername([username]).some((u) => u.userId !== userId)) return { error: 'taken' };
  // Jedna transakcja: wersja zapisu blokuje dwie równoległe zmiany, a unikalność nazwy pilnuje baza.
  nk.multiUpdate(
    [{ userId, username, displayName: wanted }],
    [{
      collection: PROFILE_COLLECTION,
      key: NICK_KEY,
      userId,
      value: { changedAt: now },
      version,
      permissionRead: 0,
      permissionWrite: 0,
    }],
    null,
    null,
  );
  return null;
}

/** Własny profil: {nick, avatar, nextNickAt, google}. */
export function rpcGetProfile(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, _p: string): string {
  return JSON.stringify(readProfile(nk, requireUser(ctx)));
}

/** Zmiana własnego profilu. payload: {"nick"?: string, "avatar"?: number}. Płatny awatar musi być posiadany (cosmetics.ts). Zwraca profil albo {error, nextNickAt?}. */
export function rpcUpdateProfile(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  let body: { nick?: unknown; avatar?: unknown } | null = null;
  try {
    body = JSON.parse(payload);
  } catch (e) {
    // zły JSON: odpowiedź niżej
  }
  if (!body || typeof body !== 'object') return JSON.stringify({ error: 'invalid' });
  const avatar = body.avatar;
  if (avatar !== undefined) {
    const error = avatarRefusal(nk, userId, avatar);
    if (error) return JSON.stringify({ error });
  }
  if (body.nick !== undefined) {
    const refused = changeNick(nk, userId, body.nick);
    if (refused) return JSON.stringify(refused);
  }
  if (avatar !== undefined) {
    const error = changeAvatar(nk, userId, avatar);
    if (error) return JSON.stringify({ error }); // zwrot pakietu w trakcie; nowy nick już został zapisany
  }
  return JSON.stringify(readProfile(nk, userId));
}

/**
 * Aktualne nicki innych graczy (ranking). payload: {"ids": string[]}, odpowiedź: {<userId>: nick}.
 * Zastępuje wbudowane GetUsers, które każdemu oddaje identyfikator konta Google gracza.
 */
export function rpcGetNicks(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  requireUser(ctx);
  let ids: unknown;
  try {
    ids = JSON.parse(payload)?.ids;
  } catch (e) {
    // zły JSON: odpowiedź niżej
  }
  if (!Array.isArray(ids) || ids.length > NICKS_MAX || !ids.every((id) => typeof id === 'string' && UUID_PATTERN.test(id))) {
    return JSON.stringify({ error: 'invalid' });
  }
  const nicks: { [userId: string]: string } = {};
  if (ids.length > 0) for (const u of nk.usersGetId(ids)) nicks[u.userId] = u.displayName || u.username;
  return JSON.stringify(nicks);
}

/**
 * Usuwa gracza; Nakama kasuje razem z nim storage i powiązanie z Google. Ranking czyścimy dwa razy:
 * przed usunięciem, żeby błąd bazy zostawił konto do ponownej próby, i po nim, bo kończący się mecz
 * mógł w międzyczasie zapisać punkty (patrz forgetDeletedPlayers). Grupy dostają następnego właściciela.
 * Pokój wyzwania kasujemy sami, bo jego kod nie należy do konta.
 * Zakupy stałe zostają bez profilu i da się je przywrócić na innym.
 */
export function deletePlayer(nk: nkruntime.Nakama, userId: string): void {
  leaveAllGroups(nk, userId);
  forgetRoom(nk, userId);
  releasePurchases(nk, userId);
  deleteRankingData(nk, userId);
  nk.accountDeleteId(userId, false);
  deleteRankingData(nk, userId);
}

/** Usuwa konto wywołującego. */
export function rpcDeleteAccount(ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama, _p: string): string {
  deletePlayer(nk, requireUser(ctx));
  logger.info('Konto usunięte na prośbę gracza');
  return '{}';
}

/** Klient nie nadaje sobie nazwy przy logowaniu: ominąłby filtr. */
export function beforeAuthenticateDevice(
  _c: nkruntime.Context, _l: nkruntime.Logger, _n: nkruntime.Nakama, data: nkruntime.AuthenticateDeviceRequest,
): nkruntime.AuthenticateDeviceRequest {
  data.username = '';
  return data;
}

/** Nowe konto dostaje losowy nick. */
export function afterAuthenticateDevice(
  ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama,
  data: nkruntime.Session, _r: nkruntime.AuthenticateDeviceRequest,
): void {
  if (!data.created) return;
  for (let i = 0; i < 5; i++) {
    const nick = randomNick();
    try {
      nk.accountUpdateId(ctx.userId!, nick.toLowerCase(), nick, null, null, null, null, null);
      return;
    } catch (e) {
      // nick zajęty: losujemy kolejny
    }
  }
  logger.error('Profil: nie udało się nadać losowego nicku');
}

/** Hook „before”, który odrzuca żądanie: zapis konta z pominięciem RPC i nieużywane sposoby logowania (także ich dopinanie). */
export function rejectRequest(): never {
  return null as never; // typy Nakamy nie przewidują null, choć to on odrzuca żądanie
}

/** Wbudowane usuwanie konta nie ma danych wejściowych i Nakama ignoruje w nim null: odrzuca je dopiero wyjątek. */
export function rejectDeleteAccount(): never {
  throw Error('konto usuwa RPC delete_account');
}
