// Znajomi (ADR 0026): zaproszenie po dokładnym nicku, przyjęcie, odmowa, blokada. Zmienia je tylko serwer, przez RPC.
// Relacje trzyma Nakama (user_edge) i kasuje je razem z kontem.
import { readAvatar, requireUser, UUID_PATTERN } from './profile';

export const FRIENDS_MAX = 50;
/** Wysłane zaproszenia bez odpowiedzi. */
export const INVITES_SENT_MAX = 20;
/** Otrzymane zaproszenia bez odpowiedzi: wiele kont nie zasypie jednego gracza. */
export const INVITES_RECEIVED_MAX = 50;

/** Ponowienia zapisu, gdy kilka relacji zmienia się w tej samej chwili. */
const ADD_RETRIES = 20;

/** Stany relacji w Nakamie, z punktu widzenia właściciela listy. */
const FRIEND = 0;
const SENT = 1;
const RECEIVED = 2;
const BLOCKED = 3;

export type FriendError = 'invalid' | 'not_found' | 'self' | 'already' | 'limit' | 'sent_limit' | 'unavailable';

const refuse = (error: FriendError) => JSON.stringify({ error });

function edges(nk: nkruntime.Nakama, userId: string, state: number): nkruntime.User[] {
  return (nk.friendsList(userId, 100, state).friends ?? []).map((f) => f.user!);
}

/** Stan relacji [userId] z [otherId]; null = żadnej. Pyta o jednego gracza, więc długa lista blokad nie przeszkadza. */
function relation(nk: nkruntime.Nakama, userId: string, otherId: string): number | null {
  const found = nk.usersGetFriendStatus(userId, [otherId])[0];
  return found ? Number(found.state ?? FRIEND) : null;
}

export function areFriends(nk: nkruntime.Nakama, userId: string, otherId: string): boolean {
  return UUID_PATTERN.test(otherId) && relation(nk, userId, otherId) === FRIEND;
}

/** Czy któryś z dwóch graczy zablokował drugiego. Blokadę widać tylko po stronie tego, kto ją założył. */
export function isBlocked(nk: nkruntime.Nakama, userId: string, otherId: string): boolean {
  return relation(nk, userId, otherId) === BLOCKED || relation(nk, otherId, userId) === BLOCKED;
}

/** Tylko to, co widać na ekranie: identyfikator konta Google zostaje na serwerze. */
const view = (u: nkruntime.User) => ({ userId: u.userId, nick: u.displayName || u.username, avatar: readAvatar(u.avatarUrl) });

/** {friends, received, sent}, każde to [{userId, nick, avatar}]. Zablokowanych i samej blokady nie pokazuje. */
function listOf(nk: nkruntime.Nakama, userId: string): string {
  return JSON.stringify({
    friends: edges(nk, userId, FRIEND).map(view),
    received: edges(nk, userId, RECEIVED).map(view),
    sent: edges(nk, userId, SENT).map(view),
  });
}

/**
 * Nakama zapisuje drugiej stronie powiadomienie z nazwą gracza przy dodaniu i usunięciu. Gra ich nie używa,
 * a zostałyby po usunięciu konta nadawcy, więc kasujemy je od razu.
 */
function forgetNotifications(nk: nkruntime.Nakama, userId: string, otherId: string): void {
  nk.sqlExec('DELETE FROM notification WHERE user_id = $1 AND sender_id = $2', [otherId, userId]);
}

/** Wysyła zaproszenie, a otrzymane wcześniej przyjmuje. Zablokowanemu Nakama po cichu niczego nie zapisuje. */
function add(nk: nkruntime.Nakama, userId: string, username: string, otherId: string): void {
  // Klucz relacji to czas zapisu: baza odrzuca dwie zmiany w tej samej chwili, więc próbujemy ponownie.
  for (let i = 0; ; i++) {
    try {
      nk.friendsAdd(userId, username, [otherId], [], {});
      break;
    } catch (e) {
      if (i >= ADD_RETRIES) throw e;
    }
  }
  forgetNotifications(nk, userId, otherId);
}

function remove(nk: nkruntime.Nakama, userId: string, username: string, otherId: string): void {
  nk.friendsDelete(userId, username, [otherId], []);
  forgetNotifications(nk, userId, otherId);
}

/**
 * Równoległe żądania mogły przejść przez sprawdzenie limitów razem, więc liczymy jeszcze raz po zapisie
 * i cofamy to, co limit przekroczyło.
 */
function undoOverLimit(
  nk: nkruntime.Nakama, userId: string, username: string, otherId: string, state: number, max: number, otherState: number, otherMax: number,
): 'mine' | 'theirs' | null {
  const over = edges(nk, userId, state).length > max ? 'mine'
    : edges(nk, otherId, otherState).length > otherMax ? 'theirs' : null;
  if (over) remove(nk, userId, username, otherId);
  return over;
}

function accept(nk: nkruntime.Nakama, userId: string, username: string, otherId: string): FriendError | null {
  if (edges(nk, userId, FRIEND).length >= FRIENDS_MAX) return 'limit';
  if (edges(nk, otherId, FRIEND).length >= FRIENDS_MAX) return 'unavailable';
  add(nk, userId, username, otherId);
  const over = undoOverLimit(nk, userId, username, otherId, FRIEND, FRIENDS_MAX, FRIEND, FRIENDS_MAX);
  return over === 'mine' ? 'limit' : over && 'unavailable';
}

function invite(nk: nkruntime.Nakama, userId: string, username: string, nick: unknown): FriendError | null {
  if (typeof nick !== 'string' || !/^[A-Za-z0-9_]{3,16}$/.test(nick)) return 'invalid';
  const other = nk.usersGetUsername([nick.toLowerCase()])[0];
  if (!other) return 'not_found';
  const otherId = other.userId;
  if (otherId === userId) return 'self';
  const state = relation(nk, userId, otherId);
  if (state === FRIEND) return 'already';
  if (state === SENT) return null;
  if (state === RECEIVED) return accept(nk, userId, username, otherId);
  if (edges(nk, userId, FRIEND).length >= FRIENDS_MAX) return 'limit';
  if (edges(nk, userId, SENT).length >= INVITES_SENT_MAX) return 'sent_limit';
  if (edges(nk, otherId, RECEIVED).length >= INVITES_RECEIVED_MAX) return 'unavailable';
  // Zaproszenie kogoś, kogo gracz sam zablokował, zdejmuje blokadę.
  if (state === BLOCKED) remove(nk, userId, username, otherId);
  add(nk, userId, username, otherId);
  const over = undoOverLimit(nk, userId, username, otherId, SENT, INVITES_SENT_MAX, RECEIVED, INVITES_RECEIVED_MAX);
  return over === 'mine' ? 'sent_limit' : over && 'unavailable';
}

/** Znajomi i zaproszenia gracza: {friends, received, sent}. */
export function rpcListFriends(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, _p: string): string {
  return listOf(nk, requireUser(ctx));
}

/**
 * Zmiana na liście. payload: {"action": "invite", "nick"} albo {"action": "accept" | "remove" | "block", "userId"}.
 * remove kasuje znajomość, odmawia zaproszenia albo cofa własne. Zwraca listę jak list_friends albo {error}.
 */
export function rpcUpdateFriends(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  let body: { action?: unknown; nick?: unknown; userId?: unknown } | null = null;
  try {
    body = JSON.parse(payload);
  } catch (e) {
    // zły JSON: odpowiedź niżej
  }
  if (!body || typeof body !== 'object') return refuse('invalid');
  const username = ctx.username ?? '';
  let error: FriendError | null = null;
  if (body.action === 'invite') {
    error = invite(nk, userId, username, body.nick);
  } else {
    const otherId = body.userId;
    if (typeof otherId !== 'string' || !UUID_PATTERN.test(otherId)) return refuse('invalid');
    const state = relation(nk, userId, otherId);
    // Tylko gracze z własnej listy: po samym userId nie da się nikogo zaczepić.
    if (state === null || state === BLOCKED) return refuse('not_found');
    if (body.action === 'accept') {
      if (state === SENT) return refuse('not_found');
      if (state === RECEIVED) error = accept(nk, userId, username, otherId);
    } else if (body.action === 'remove') remove(nk, userId, username, otherId);
    else if (body.action === 'block') nk.friendsBlock(userId, username, [otherId], []);
    else return refuse('invalid');
  }
  return error ? refuse(error) : listOf(nk, userId);
}
