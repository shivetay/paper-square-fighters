// Grupy graczy (ADR 0014): zakładanie, wejście kodem, członkowie i właściciel. Zmienia je tylko serwer, przez RPC.
// Grupa Nakamy: `name` to kod wejścia (unikalność pilnuje baza), nazwa od gracza jest w metadata.name.
// Właściciel to superadmin grupy, pozostali są zwykłymi członkami.
import { areFriends } from './friends';
import { deletePlaces, GROUP_PLACES, refreshLimit } from './group_places';
import { deleteGroupRanking, forgetGroupPoints, groupStandings } from './group_ranking';
import { hasProfanity, requireUser, UUID_PATTERN } from './profile';
import { MODES } from './ranking';
import {
  createTournament,
  deleteTournaments,
  forgetTournamentPlayer,
  joinTournament,
  leaveTournament,
  readTournaments,
  startTournament,
  TournamentError,
  tournamentsView,
} from './tournament';

export const GROUPS_PER_PLAYER = 5;

const NAME_MIN = 3;
const NAME_MAX = 20;
/** Słowa z liter (także polskich), cyfr, `_` i `-`, rozdzielone pojedynczą spacją. */
const NAME_PATTERN = /^[A-Za-z0-9ĄĆĘŁŃÓŚŹŻąćęłńóśźż_-]+( [A-Za-z0-9ĄĆĘŁŃÓŚŹŻąćęłńóśźż_-]+)*$/;
/** 32 znaki bez mylących się 0/O i 1/I. Osiem znaków to 40 bitów: kodu nie da się zgadnąć próbami. */
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const CODE_PATTERN = /^[A-HJ-NP-Z2-9]{8}$/;
/** Bajty UUID v4 bez tych, które mają stałe bity wersji i wariantu. */
const CODE_BYTES = [0, 1, 2, 3, 4, 5, 9, 10];

/** Ponowienia wejścia, gdy kilku graczy wchodzi w tej samej chwili. */
const JOIN_RETRIES = 20;

/** Stany członka w Nakamie: 0 superadmin, 1 admin, 2 członek, 3 prośba o przyjęcie. */
const STATE_OWNER = 0;
const STATE_MEMBER = 2;

export type GroupError =
  'invalid' | 'profanity' | 'limit' | 'full' | 'not_found' | 'not_owner' | 'not_friend' | 'friend_limit';

interface Member {
  userId: string;
  username: string;
  nick: string;
  state: number;
}

interface MyGroup {
  group: nkruntime.Group;
  members: Member[]; // właściciel pierwszy, dalej według stażu
}

const refuse = (error: GroupError | TournamentError) => JSON.stringify({ error });

/** Co jest nie tak z nazwą grupy; null = dobra. */
export function groupNameProblem(name: unknown): 'invalid' | 'profanity' | null {
  if (typeof name !== 'string' || name.length < NAME_MIN || name.length > NAME_MAX || !NAME_PATTERN.test(name)) {
    return 'invalid';
  }
  // Pojedyncze litery sklejamy („f u c k”), całych słów nie: „Push it” nie jest wulgarne.
  const words = name.replace(/(^| )(\S)(?= \S( |$))/g, '$1$2\u0000').replace(/\u0000 /g, '').split(' ');
  return words.some(hasProfanity) ? 'profanity' : null;
}

/** Kod grupy z losowego UUID (generator kryptograficzny Nakamy). */
export function codeFromUuid(uuid: string): string {
  const hex = uuid.replace(/-/g, '');
  return CODE_BYTES.map((i) => CODE_ALPHABET[parseInt(hex.substr(i * 2, 2), 16) % 32]).join('');
}

/** Kod wpisany przez gracza: wielkość liter, spacje i myślniki bez znaczenia. null = to nie jest kod. */
export function parseCode(code: unknown): string | null {
  if (typeof code !== 'string' || code.length > 32) return null;
  const clean = code.toUpperCase().replace(/[\s-]/g, '');
  return CODE_PATTERN.test(clean) ? clean : null;
}

function readBody(payload: string): { [key: string]: unknown } {
  try {
    const body = JSON.parse(payload);
    if (body && typeof body === 'object') return body;
  } catch (e) {
    // zły JSON: pusta treść nie przejdzie walidacji pól
  }
  return {};
}

function membersOf(nk: nkruntime.Nakama, groupId: string): Member[] {
  return (nk.groupUsersList(groupId, 100).groupUsers ?? [])
    .map(({ user, state }) => ({
      userId: user.userId,
      username: user.username,
      nick: user.displayName || user.username,
      state: Number(state ?? STATE_OWNER),
    }))
    .filter((m) => m.state <= STATE_MEMBER);
}

function groupsOf(nk: nkruntime.Nakama, userId: string): nkruntime.UserGroupListUserGroup[] {
  return (nk.userGroupsList(userId, 100).userGroups ?? []).filter((g) => Number(g.state ?? STATE_OWNER) <= STATE_MEMBER);
}

/** Grupa, do której gracz należy. Obca i nieistniejąca wyglądają tak samo: null. */
function myGroup(nk: nkruntime.Nakama, userId: string, groupId: unknown): MyGroup | null {
  if (typeof groupId !== 'string' || !UUID_PATTERN.test(groupId)) return null;
  const group = nk.groupsGetId([groupId])[0];
  if (!group) return null;
  const members = membersOf(nk, groupId);
  return members.some((m) => m.userId === userId) ? { group, members } : null;
}

const ownerOf = (members: Member[]) => members[0].userId;

function details(nk: nkruntime.Nakama, userId: string, groupId: string): string {
  const mine = myGroup(nk, userId, groupId);
  if (!mine) return refuse('not_found');
  const ids = mine.members.map((m) => m.userId);
  const now = Date.now();
  return JSON.stringify({
    id: mine.group.id,
    name: mine.group.metadata.name,
    code: mine.group.name,
    owner: ownerOf(mine.members),
    limit: refreshLimit(nk, mine.group),
    members: mine.members.map((m) => ({ userId: m.userId, nick: m.nick })),
    ranking: {
      moment: groupStandings(nk, groupId, 'moment', ids, now),
      frenzy: groupStandings(nk, groupId, 'frenzy', ids, now),
      combo: groupStandings(nk, groupId, 'combo', ids, now),
    },
    tournaments: tournamentsView(readTournaments(nk, groupId, now), userId, now),
  });
}

/** Wykonuje [change] z nowym kodem; przy zajętym kodzie losuje kolejny. */
function withNewCode<T>(nk: nkruntime.Nakama, change: (code: string) => T): T {
  for (let i = 0; ; i++) {
    try {
      return change(codeFromUuid(nk.uuidv4()));
    } catch (e) {
      if (i >= 2) throw e;
    }
  }
}

function rotateCode(nk: nkruntime.Nakama, groupId: string): void {
  withNewCode(nk, (code) => nk.groupUpdate(groupId, null, code));
}

function forgetMember(nk: nkruntime.Nakama, groupId: string, userId: string): void {
  forgetGroupPoints(nk, groupId, userId);
  forgetTournamentPlayer(nk, groupId, userId);
}

function forgetGroup(nk: nkruntime.Nakama, groupId: string): void {
  deleteGroupRanking(nk, groupId);
  deleteTournaments(nk, groupId);
  deletePlaces(nk, groupId);
}

/** Gracz wychodzi. Po właścicielu grupę przejmuje członek z najdłuższym stażem; po ostatnim grupa znika. */
function leave(nk: nkruntime.Nakama, group: MyGroup, userId: string): void {
  const { members } = group;
  const me = members.find((m) => m.userId === userId)!;
  const others = members.filter((m) => m !== me);
  if (me.state === STATE_OWNER && others.length > 0 && !others.some((m) => m.state === STATE_OWNER)) {
    // Każdy awans to jeden stopień: członek → admin → superadmin.
    for (let s = others[0].state; s > STATE_OWNER; s--) nk.groupUsersPromote(group.group.id, [others[0].userId]);
  }
  nk.groupUserLeave(group.group.id, userId, me.username);
  if (others.length > 0) forgetMember(nk, group.group.id, userId);
  else forgetGroup(nk, group.group.id);
}

/** Równoległe żądania mogły przejść przez sprawdzenie limitu razem, więc liczymy jeszcze raz po zapisie. */
function undoOverLimit(nk: nkruntime.Nakama, userId: string, groupId: string): boolean {
  if (groupsOf(nk, userId).length <= GROUPS_PER_PLAYER) return false;
  const mine = myGroup(nk, userId, groupId);
  if (mine) leave(nk, mine, userId);
  return true;
}

/** Usuwane konto wychodzi ze wszystkich grup. Bez tego Nakama skasowałaby grupy, których gracz jest właścicielem. */
export function leaveAllGroups(nk: nkruntime.Nakama, userId: string): void {
  for (const g of groupsOf(nk, userId)) {
    const mine = myGroup(nk, userId, g.group!.id);
    if (mine) leave(nk, mine, userId);
  }
}

/** Własne grupy: {groups: [{id, name, members, owner}]}. */
export function rpcListGroups(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, _p: string): string {
  const groups = groupsOf(nk, requireUser(ctx)).map(({ group, state }) => ({
    id: group!.id,
    name: group!.metadata.name,
    members: group!.edgeCount,
    owner: Number(state ?? STATE_OWNER) === STATE_OWNER,
  }));
  return JSON.stringify({ groups });
}

/**
 * Grupa, do której gracz należy. payload: {"id"}. Zwraca
 * {id, name, code, owner, limit, members: [{userId, nick}], ranking: {moment, frenzy, combo: [{userId, points, wins}]},
 * tournaments: {current, last}}.
 */
export function rpcGetGroup(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  const { id } = readBody(payload);
  return typeof id === 'string' ? details(nk, userId, id) : refuse('not_found');
}

/** Zakłada grupę. payload: {"name"}. Zwraca grupę jak get_group. */
export function rpcCreateGroup(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  const { name } = readBody(payload);
  const problem = groupNameProblem(name);
  if (problem) return refuse(problem);
  if (groupsOf(nk, userId).length >= GROUPS_PER_PLAYER) return refuse('limit');
  const group = withNewCode(nk, (code) =>
    nk.groupCreate(userId, code, userId, null, null, null, false, { name }, GROUP_PLACES));
  if (undoOverLimit(nk, userId, group.id)) return refuse('limit');
  return details(nk, userId, group.id);
}

/**
 * Dopisuje gracza do grupy, w której go nie ma. Zwraca powód odmowy albo null.
 * [find] czyta grupę na nowo; null = już jej nie ma.
 */
function enter(nk: nkruntime.Nakama, userId: string, find: () => nkruntime.Group | undefined): 'limit' | 'full' | 'not_found' | null {
  const group = find();
  if (!group) return 'not_found';
  if (groupsOf(nk, userId).length >= GROUPS_PER_PLAYER) return 'limit';
  if (group.edgeCount >= refreshLimit(nk, group)) return 'full';
  forgetGroupPoints(nk, group.id, userId); // powrót zawsze od zera
  // Baza pilnuje limitu miejsc. Odrzuca też wejście w tej samej chwili co inny gracz (klucz to czas wejścia),
  // więc przy wolnym miejscu próbujemy ponownie.
  for (let i = 0; ; i++) {
    try {
      nk.groupUsersAdd(group.id, [userId]);
      break;
    } catch (e) {
      const now = find();
      if (now && now.edgeCount >= now.maxCount) return 'full';
      if (!now || i >= JOIN_RETRIES) throw e;
    }
  }
  return undoOverLimit(nk, userId, group.id) ? 'limit' : null;
}

/** Wejście do grupy kodem. payload: {"code"}. Zwraca grupę jak get_group. */
export function rpcJoinGroup(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  const code = parseCode(readBody(payload).code);
  if (!code) return refuse('invalid');
  const find = () => (nk.groupsList(code).groups ?? []).find((g) => g.name === code);
  const group = find();
  if (!group) return refuse('not_found');
  if (myGroup(nk, userId, group.id)) return details(nk, userId, group.id);
  const error = enter(nk, userId, find);
  return error ? refuse(error) : details(nk, userId, group.id);
}

/**
 * Dodaje znajomego do grupy (ADR 0026); może to każdy członek, bo każdy zna też kod.
 * payload: {"id", "userId"}. Zwraca grupę jak get_group.
 */
export function rpcAddGroupFriend(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  const body = readBody(payload);
  const mine = myGroup(nk, userId, body.id);
  if (!mine) return refuse('not_found');
  const friendId = body.userId;
  if (typeof friendId !== 'string' || !areFriends(nk, userId, friendId)) return refuse('not_friend');
  const id = mine.group.id;
  if (!mine.members.some((m) => m.userId === friendId)) {
    const error = enter(nk, friendId, () => nk.groupsGetId([id])[0]);
    if (error) return refuse(error === 'limit' ? 'friend_limit' : error);
  }
  return details(nk, userId, id);
}

/**
 * Zmiany właściciela. payload: {"id", "name"?: string, "newCode"?: true, "kick"?: userId}; jedna na żądanie.
 * Usunięcie członka zmienia też kod, bo stary usunięty zna. Zwraca grupę jak get_group.
 */
export function rpcUpdateGroup(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  const body = readBody(payload);
  const mine = myGroup(nk, userId, body.id);
  if (!mine) return refuse('not_found');
  if (ownerOf(mine.members) !== userId) return refuse('not_owner');
  const id = mine.group.id;
  if (body.name !== undefined) {
    const problem = groupNameProblem(body.name);
    if (problem) return refuse(problem);
    if (body.name !== mine.group.metadata.name) {
      nk.groupUpdate(id, null, null, null, null, null, null, null, { name: body.name });
    }
  } else if (body.newCode === true) {
    rotateCode(nk, id);
  } else if (body.kick !== undefined) {
    if (body.kick === userId || !mine.members.some((m) => m.userId === body.kick)) return refuse('invalid');
    rotateCode(nk, id); // najpierw kod, żeby usunięty nie zdążył wrócić starym
    nk.groupUsersKick(id, [body.kick as string]);
    forgetMember(nk, id, body.kick as string);
  } else {
    return refuse('invalid');
  }
  return details(nk, userId, id);
}

/** Wyjście z grupy. payload: {"id"}. */
export function rpcLeaveGroup(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  const mine = myGroup(nk, userId, readBody(payload).id);
  if (!mine) return refuse('not_found');
  leave(nk, mine, userId);
  return '{}';
}

/** Kasuje grupę; tylko właściciel. payload: {"id"}. */
export function rpcDeleteGroup(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  const mine = myGroup(nk, userId, readBody(payload).id);
  if (!mine) return refuse('not_found');
  if (ownerOf(mine.members) !== userId) return refuse('not_owner');
  nk.groupDelete(mine.group.id);
  forgetGroup(nk, mine.group.id);
  return '{}';
}

/**
 * Turniej w grupie (ADR 0015). payload: {"id", "action"?: "create" | "join" | "leave" | "start", "mode"?}.
 * Bez action tylko odczyt: klient odświeża nim drabinkę. Zwraca {current, last, nicks: {userId: nick}}.
 */
export function rpcGroupTournament(ctx: nkruntime.Context, _l: nkruntime.Logger, nk: nkruntime.Nakama, payload: string): string {
  const userId = requireUser(ctx);
  const body = readBody(payload);
  const mine = myGroup(nk, userId, body.id);
  if (!mine) return refuse('not_found');
  const id = mine.group.id;
  const now = Date.now();
  let error: TournamentError | null = null;
  if (body.action === 'create') {
    const mode = MODES.find((m) => m === body.mode);
    if (!mode) return refuse('invalid');
    error = createTournament(nk, id, userId, mode, now);
  } else if (body.action === 'join') error = joinTournament(nk, id, userId, now);
  else if (body.action === 'leave') error = leaveTournament(nk, id, userId, now);
  else if (body.action === 'start') error = startTournament(nk, id, userId, now);
  else if (body.action !== undefined) return refuse('invalid');
  if (error) return refuse(error);
  const all = readTournaments(nk, id, now);
  // Klient pyta co 2 s, a grupa może mieć 100 osób: wysyłamy tylko nicki graczy z drabinek.
  const playing = (all.current?.players ?? []).concat(all.last?.players ?? []);
  const nicks: { [userId: string]: string } = {};
  for (const m of mine.members) if (playing.indexOf(m.userId) >= 0) nicks[m.userId] = m.nick;
  return JSON.stringify({ ...tournamentsView(all, userId, now), nicks });
}
