import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import {
  groupNameProblem,
  GROUPS_PER_PLAYER,
  rpcAddGroupFriend,
  rpcCreateGroup,
  rpcDeleteGroup,
  rpcGetGroup,
  rpcJoinGroup,
  rpcLeaveGroup,
  rpcListGroups,
  rpcUpdateGroup,
} from '../src/groups';
import { codeFromUuid, parseCode } from '../src/codes';
import { GROUP_PLACES } from '../src/group_places';
import { awardGroupPoints, GROUP_PAIR_LIMIT, rankingYear } from '../src/group_ranking';
import { deletePlayer } from '../src/profile';
import { Mode } from '../src/ranking';

test('nazwa grupy: 3–20 znaków, słowa z liter (także polskich) i cyfr', () => {
  for (const ok of ['Klasa 3B', 'Żółwie', 'abc', 'Team-A_1', 'a2345678901234567890', 'Push it']) {
    assert.equal(groupNameProblem(ok), null, ok);
  }
  for (const bad of ['ab', 'a23456789012345678901', ' abc', 'abc ', 'a  bc', 'abc!', 'a\nbc', '<b>x</b>', '', 5, null, undefined, {}]) {
    assert.equal(groupNameProblem(bad), 'invalid', String(bad));
  }
});

test('nazwa grupy: filtr wulgaryzmów jak przy nicku, także z polskimi znakami i literami po spacji', () => {
  for (const bad of ['Kurwa team', 'team fuck', 'Pedały', 'f u c k', 'my f u c k', 'f-u-c-k', 'sh1t 3B']) {
    assert.equal(groupNameProblem(bad), 'profanity', bad);
  }
});

test('kod: 8 znaków bez 0/O i 1/I; wpisany małymi literami i z myślnikiem też działa', () => {
  const seen = new Set<string>();
  for (let i = 0; i < 2000; i++) {
    const code = codeFromUuid(randomUUID());
    assert.match(code, /^[A-HJ-NP-Z2-9]{8}$/);
    assert.equal(parseCode(`${code.slice(0, 4)}-${code.slice(4)} `.toLowerCase()), code);
    seen.add(code);
  }
  assert.equal(seen.size, 2000);
  for (const bad of ['', 'ABCDEFG', 'ABCDEFGHJ', 'ABCDEFG0', 'ABCDEFG%', 5, null, {}, 'A'.repeat(1000)]) {
    assert.equal(parseCode(bad), null, String(bad));
  }
});

// ---------- grupy Nakamy w pamięci ----------

interface FakeGroup {
  id: string;
  name: string;
  metadata: any;
  maxCount: number;
  edges: { userId: string; state: number; at: number }[];
}

function fake() {
  const groups: FakeGroup[] = [];
  let clock = 0;
  const hooks: { beforeAdd?: () => void; beforeWrite?: () => void } = {};
  const storage: { [k: string]: any } = {};
  const deleted: string[] = [];
  const friends: { [userId: string]: string[] } = {};
  const byId = (id: string) => groups.find((g) => g.id === id)!;
  const view = (g: FakeGroup) => ({ id: g.id, name: g.name, metadata: g.metadata, maxCount: g.maxCount, edgeCount: g.edges.length });
  const drop = (id: string) => groups.splice(groups.indexOf(byId(id)), 1);
  const user = (userId: string) => ({ userId, username: userId, displayName: `Nick_${userId}`, googleId: `google-${userId}` });
  const nk = {
    uuidv4: randomUUID,
    groupCreate(userId: string, name: string, _c: any, _l: any, _d: any, _a: any, open: boolean, metadata: any, maxCount: number) {
      assert.equal(open, false, 'grupa zamknięta: wejście tylko kodem');
      if (groups.some((g) => g.name === name)) throw new Error('name in use');
      const g = { id: randomUUID(), name, metadata, maxCount, edges: [{ userId, state: 0, at: clock++ }] };
      groups.push(g);
      return view(g);
    },
    groupUpdate(id: string, _u: any, name: any, _c?: any, _l?: any, _d?: any, _a?: any, _o?: any, metadata?: any) {
      if (name) byId(id).name = name;
      if (metadata) byId(id).metadata = metadata;
    },
    groupDelete: drop,
    groupsGetId: (ids: string[]) => groups.filter((g) => ids.includes(g.id)).map(view),
    groupsList: (name: string) => ({ groups: groups.filter((g) => g.name === name).map(view) }),
    groupUsersList: (id: string) => ({
      groupUsers: [...byId(id).edges].sort((a, b) => a.state - b.state || a.at - b.at)
        .map((e) => ({ user: user(e.userId), state: e.state })),
    }),
    usersGetFriendStatus: (userId: string, [id]: string[]) =>
      ((friends[userId] ?? []).includes(id) ? [{ user: user(id), state: 0 }] : []),
    userGroupsList: (userId: string) => ({
      userGroups: groups.flatMap((g) => g.edges.filter((e) => e.userId === userId).map((e) => ({ group: view(g), state: e.state }))),
    }),
    groupUsersAdd(id: string, ids: string[]) {
      hooks.beforeAdd?.();
      const g = byId(id);
      if (g.edges.length + ids.length > g.maxCount) throw new Error('group full');
      for (const userId of ids) g.edges.push({ userId, state: 2, at: clock++ });
    },
    groupUsersPromote(id: string, ids: string[]) {
      for (const e of byId(id).edges) if (ids.includes(e.userId)) e.state = Math.max(0, e.state - 1);
    },
    groupUsersKick(id: string, ids: string[]) {
      byId(id).edges = byId(id).edges.filter((e) => !ids.includes(e.userId));
    },
    groupUserLeave(id: string, userId: string) {
      const g = byId(id);
      const rest = g.edges.filter((e) => e.userId !== userId);
      if (rest.length === 0) return drop(id);
      if (!rest.some((e) => e.state === 0)) throw new Error('last superadmin');
      g.edges = rest;
    },
    sqlExec(_q: string, [collection, , like]: string[]) {
      for (const k of Object.keys(storage)) if (k.startsWith(collection) && k.includes(like.replace(/%/g, ''))) delete storage[k];
    },
    usersGetId: (ids: string[]) => ids.filter((id) => deleted.indexOf(id) < 0).map((userId) => ({ userId })),
    storageRead: (keys: any[]) => keys.map((k) => storage[`${k.collection}/${k.key}`]).filter(Boolean),
    storageWrite(reqs: any[]) {
      hooks.beforeWrite?.();
      for (const r of reqs) {
        const k = `${r.collection}/${r.key}`;
        if (r.version === '*' ? storage[k] : storage[k]?.version !== r.version) throw new Error('version conflict');
        storage[k] = { ...r, version: String(++clock) };
      }
    },
    storageDelete: (keys: any[]) => keys.forEach((k) => delete storage[`${k.collection}/${k.key}`]),
    leaderboardRecordDelete: () => undefined,
    accountDeleteId(id: string) {
      assert.ok(!groups.some((g) => g.edges.some((e) => e.userId === id)), 'konto usuwane dopiero po wyjściu z grup');
      deleted.push(id);
    },
  } as unknown as nkruntime.Nakama;
  type Rpc = typeof rpcGetGroup;
  const ctx = (userId?: string) => ({ userId }) as unknown as nkruntime.Context;
  const call = (rpc: Rpc, userId: string, body: unknown = {}) =>
    JSON.parse(rpc(ctx(userId), {} as nkruntime.Logger, nk, JSON.stringify(body)));
  /** Grupa z właścicielem 'a' i członkami w podanej kolejności wejścia. */
  const withMembers = (...ids: string[]) => {
    const g = call(rpcCreateGroup, 'a', { name: 'Klasa 3B' });
    for (const id of ids) call(rpcJoinGroup, id, { code: g.code });
    return g;
  };
  const lines: string[] = [];
  const add = (m: string) => lines.push(m);
  const log = { warn: add, error: add } as unknown as nkruntime.Logger;
  /** Mecz w grupie: wygrywa [winner], null = remis. */
  const play = (groupId: string, a: string, b: string, winner: string | null, opts: { mode?: Mode; now?: number; flagged?: boolean } = {}) =>
    awardGroupPoints(nk, log, 'mecz-1', groupId, opts.mode ?? 'moment',
      [a, b].map((userId) => ({ userId, username: userId, flagged: !!opts.flagged })), winner, opts.now ?? Date.now());
  return { nk, ctx, call, friends, groups, hooks, deleted, withMembers, storage, lines, play };
}

const ids = (g: any) => g.members.map((m: any) => m.userId);

test('założenie i wejście kodem: członkowie widzą nicki, bez identyfikatora Google', () => {
  const f = fake();
  const g = f.withMembers('b');
  assert.equal(g.name, 'Klasa 3B');
  const seen = f.call(rpcGetGroup, 'b', { id: g.id });
  assert.equal(seen.owner, 'a');
  assert.deepEqual(seen.members, [{ userId: 'a', nick: 'Nick_a' }, { userId: 'b', nick: 'Nick_b' }]);
  assert.ok(!JSON.stringify(seen).includes('google'));
  assert.deepEqual(f.call(rpcListGroups, 'b').groups, [{ id: g.id, name: 'Klasa 3B', members: 2, owner: false }]);
  assert.equal(f.call(rpcListGroups, 'a').groups[0].owner, true);
  assert.deepEqual(f.call(rpcListGroups, 'c').groups, []);
});

test('nazwy mogą się powtarzać, kody nie', () => {
  const f = fake();
  const one = f.call(rpcCreateGroup, 'a', { name: 'Klasa 3B' });
  const two = f.call(rpcCreateGroup, 'b', { name: 'Klasa 3B' });
  assert.equal(two.name, one.name);
  assert.notEqual(two.code, one.code);
});

test('drugie wejście tym samym kodem niczego nie zmienia', () => {
  const f = fake();
  const g = f.withMembers('b');
  assert.deepEqual(ids(f.call(rpcJoinGroup, 'b', { code: g.code })), ['a', 'b']);
});

test('obcy gracz nie zobaczy ani nie zmieni grupy, nawet znając jej id', () => {
  const f = fake();
  const g = f.withMembers('b');
  for (const rpc of [rpcGetGroup, rpcUpdateGroup, rpcLeaveGroup, rpcDeleteGroup]) {
    assert.deepEqual(f.call(rpc, 'obcy', { id: g.id, name: 'Moja', newCode: true }), { error: 'not_found' });
  }
  assert.equal(f.groups[0].metadata.name, 'Klasa 3B');
  assert.equal(f.groups[0].name, g.code);
});

test('członek bez roli właściciela nie zmienia, nie usuwa i nie kasuje', () => {
  const f = fake();
  const g = f.withMembers('b', 'c');
  for (const change of [{ name: 'Nowa' }, { newCode: true }, { kick: 'c' }, { kick: 'a' }]) {
    assert.deepEqual(f.call(rpcUpdateGroup, 'b', { id: g.id, ...change }), { error: 'not_owner' });
  }
  assert.deepEqual(f.call(rpcDeleteGroup, 'b', { id: g.id }), { error: 'not_owner' });
  assert.deepEqual(ids(f.call(rpcGetGroup, 'a', { id: g.id })), ['a', 'b', 'c']);
});

test('właściciel zmienia nazwę (z filtrem) i kod; stary kod przestaje działać', () => {
  const f = fake();
  const g = f.withMembers();
  assert.equal(f.call(rpcUpdateGroup, 'a', { id: g.id, name: 'Nowa nazwa' }).name, 'Nowa nazwa');
  assert.deepEqual(f.call(rpcUpdateGroup, 'a', { id: g.id, name: 'kurwa' }), { error: 'profanity' });
  const after = f.call(rpcUpdateGroup, 'a', { id: g.id, newCode: true });
  assert.notEqual(after.code, g.code);
  assert.equal(after.name, 'Nowa nazwa');
  assert.deepEqual(f.call(rpcJoinGroup, 'b', { code: g.code }), { error: 'not_found' });
});

test('usunięcie członka zmienia kod, więc nie wróci starym', () => {
  const f = fake();
  const g = f.withMembers('b', 'c');
  const after = f.call(rpcUpdateGroup, 'a', { id: g.id, kick: 'b' });
  assert.deepEqual(ids(after), ['a', 'c']);
  assert.notEqual(after.code, g.code);
  assert.deepEqual(f.call(rpcJoinGroup, 'b', { code: g.code }), { error: 'not_found' });
  for (const kick of ['a', 'obcy', 5, null, {}]) {
    assert.deepEqual(f.call(rpcUpdateGroup, 'a', { id: g.id, kick }), { error: 'invalid' }, String(kick));
  }
});

test('po właścicielu grupę przejmuje najstarszy stażem; po ostatnim grupa znika', () => {
  const f = fake();
  const g = f.withMembers('b', 'c');
  assert.deepEqual(f.call(rpcLeaveGroup, 'a', { id: g.id }), {});
  assert.equal(f.call(rpcGetGroup, 'c', { id: g.id }).owner, 'b');
  f.call(rpcLeaveGroup, 'b', { id: g.id });
  assert.equal(f.call(rpcGetGroup, 'c', { id: g.id }).owner, 'c');
  f.call(rpcLeaveGroup, 'c', { id: g.id });
  assert.equal(f.groups.length, 0);
});

test('usunięcie konta: gracz znika z grup, a jego grupy dostają następcę', () => {
  const f = fake();
  const g = f.withMembers('b');
  f.call(rpcCreateGroup, 'a', { name: 'Sama' });
  deletePlayer(f.nk, 'a');
  assert.deepEqual(f.deleted, ['a']);
  assert.equal(f.groups.length, 1);
  assert.deepEqual(ids(f.call(rpcGetGroup, 'b', { id: g.id })), ['b']);
});

test('limit grup na gracza, także przy równoległych żądaniach', () => {
  const f = fake();
  const other = f.call(rpcCreateGroup, 'b', { name: 'Cudza' });
  for (let i = 0; i < GROUPS_PER_PLAYER - 1; i++) f.call(rpcCreateGroup, 'a', { name: `Grupa ${i}` });
  // Drugie żądanie zajmuje ostatnie miejsce między sprawdzeniem a zapisem.
  f.hooks.beforeAdd = () => {
    f.hooks.beforeAdd = undefined;
    f.call(rpcCreateGroup, 'a', { name: 'Ostatnia' });
  };
  assert.deepEqual(f.call(rpcJoinGroup, 'a', { code: other.code }), { error: 'limit' });
  assert.equal(f.call(rpcListGroups, 'a').groups.length, GROUPS_PER_PLAYER);
  assert.deepEqual(f.call(rpcCreateGroup, 'a', { name: 'Za dużo' }), { error: 'limit' });
  assert.deepEqual(f.call(rpcJoinGroup, 'a', { code: other.code }), { error: 'limit' });
});

test('limit członków, także gdy ostatnie miejsce zniknie w trakcie wejścia', () => {
  const f = fake();
  const g = f.withMembers(...Array.from({ length: GROUP_PLACES - 2 }, (_, i) => `m${i}`));
  f.hooks.beforeAdd = () => {
    f.hooks.beforeAdd = undefined;
    f.call(rpcJoinGroup, 'szybszy', { code: g.code });
  };
  assert.deepEqual(f.call(rpcJoinGroup, 'x', { code: g.code }), { error: 'full' });
  assert.deepEqual(f.call(rpcJoinGroup, 'y', { code: g.code }), { error: 'full' });
  assert.equal(f.groups[0].edges.length, GROUP_PLACES);
});

test('wejście w tej samej chwili co inny gracz: serwer ponawia, a trwały błąd bazy zgłasza', () => {
  const f = fake();
  const g = f.withMembers();
  let failures = 2;
  f.hooks.beforeAdd = () => {
    if (failures-- > 0) throw new Error('duplicate key group_edge_pkey');
  };
  assert.deepEqual(ids(f.call(rpcJoinGroup, 'b', { code: g.code })), ['a', 'b']);
  failures = Infinity;
  assert.throws(() => f.call(rpcJoinGroup, 'c', { code: g.code }));
});

test('złe dane i brak logowania', () => {
  const f = fake();
  const g = f.withMembers();
  for (const body of [null, 5, 'x', {}, { id: 5 }, { id: "' OR 1=1" }]) {
    assert.deepEqual(f.call(rpcGetGroup, 'a', body), { error: 'not_found' });
  }
  assert.deepEqual(f.call(rpcCreateGroup, 'a', { name: 7 }), { error: 'invalid' });
  assert.deepEqual(f.call(rpcJoinGroup, 'b', { code: '%' }), { error: 'invalid' });
  assert.deepEqual(f.call(rpcUpdateGroup, 'a', { id: g.id }), { error: 'invalid' });
  for (const rpc of [rpcListGroups, rpcGetGroup, rpcCreateGroup, rpcJoinGroup, rpcUpdateGroup, rpcLeaveGroup, rpcDeleteGroup]) {
    assert.throws(() => rpc(f.ctx(undefined), {} as nkruntime.Logger, f.nk, '{}'));
  }
});

// ---------- ranking grupy ----------

const row = (userId: string, points: number, wins: number) => ({ userId, points, wins });

test('ranking grupy: 3/1/0, osobno w każdym trybie, wszyscy członkowie na liście', () => {
  const f = fake();
  const g = f.withMembers('b', 'c');
  assert.deepEqual(f.play(g.id, 'a', 'b', 'b'), { a: { gained: 0, total: 0 }, b: { gained: 3, total: 3 } });
  assert.deepEqual(f.play(g.id, 'a', 'b', null), { a: { gained: 1, total: 1 }, b: { gained: 1, total: 4 } });
  f.play(g.id, 'a', 'c', 'c', { mode: 'frenzy' });
  f.play(g.id, 'a', 'b', 'a', { mode: 'combo' });
  const { ranking } = f.call(rpcGetGroup, 'a', { id: g.id });
  assert.deepEqual(ranking.moment, [row('b', 4, 1), row('a', 1, 0), row('c', 0, 0)]);
  assert.deepEqual(ranking.frenzy, [row('c', 3, 1), row('a', 0, 0), row('b', 0, 0)]);
  assert.deepEqual(ranking.combo, [row('a', 3, 1), row('b', 0, 0), row('c', 0, 0)]);
});

test('ranking grupy: przy równych punktach więcej wygranych, potem kto był pierwszy', () => {
  const f = fake();
  const g = f.withMembers('b', 'c', 'd');
  const now = Date.now();
  for (let i = 0; i < 3; i++) f.play(g.id, 'a', 'b', null, { now: now + i });
  f.play(g.id, 'd', 'a', 'd', { now: now + 10 });
  f.play(g.id, 'c', 'a', 'c', { now: now + 20 });
  assert.deepEqual(f.call(rpcGetGroup, 'a', { id: g.id }).ranking.moment.map((r: any) => r.userId), ['d', 'c', 'a', 'b']);
});

test('ranking grupy: grupy są niezależne, a obcy nie widzi tabeli', () => {
  const f = fake();
  const one = f.withMembers('b');
  const two = f.withMembers('b');
  f.play(one.id, 'a', 'b', 'a');
  assert.equal(f.call(rpcGetGroup, 'a', { id: two.id }).ranking.moment[0].points, 0);
  assert.deepEqual(f.call(rpcGetGroup, 'obcy', { id: one.id }), { error: 'not_found' });
  assert.ok(Object.values(f.storage).every((o) => o.permissionRead === 0 && o.permissionWrite === 0));
});

test('ranking grupy: szósty mecz pary w dobie bez punktów, w innej grupie i trybie limit jest osobny', () => {
  const f = fake();
  const one = f.withMembers('b', 'c');
  const two = f.withMembers('b');
  assert.equal(GROUP_PAIR_LIMIT, 5);
  for (let i = 0; i < 5; i++) assert.equal(f.play(one.id, 'a', 'b', 'a')!.a.gained, 3);
  assert.deepEqual(f.play(one.id, 'b', 'a', 'a')!.a, { gained: 0, total: 15, blocked: 'pair_limit' });
  assert.equal(f.play(one.id, 'a', 'b', 'a', { mode: 'frenzy' })!.a.gained, 3);
  assert.equal(f.play(two.id, 'a', 'b', 'a')!.a.gained, 3);
  assert.equal(f.play(one.id, 'a', 'c', 'a')!.a.gained, 3);
});

test('ranking grupy: wyjście i powrót nie zerują limitu pary', () => {
  const f = fake();
  const g = f.withMembers('b');
  for (let i = 0; i < 5; i++) f.play(g.id, 'a', 'b', 'a');
  f.call(rpcLeaveGroup, 'b', { id: g.id });
  f.call(rpcJoinGroup, 'b', { code: g.code });
  assert.equal(f.play(g.id, 'a', 'b', 'a')!.a.blocked, 'pair_limit');
});

test('ranking grupy: flaga autoklikera to zero punktów dla obu i log bez danych gracza', () => {
  const f = fake();
  const g = f.withMembers('bartek');
  const r = f.play(g.id, 'a', 'bartek', 'a', { flagged: true });
  assert.deepEqual(r, { a: { gained: 0, total: 0, blocked: 'flagged' }, bartek: { gained: 0, total: 0, blocked: 'flagged' } });
  assert.equal(f.lines.length, 1);
  assert.doesNotMatch(f.lines[0], /bartek/);
});

test('ranking grupy: wyjście, usunięcie i usunięcie konta kasują punkty; powrót od zera', () => {
  const f = fake();
  const g = f.withMembers('b', 'c', 'd');
  for (const id of ['b', 'c', 'd']) f.play(g.id, 'a', id, id);
  f.call(rpcLeaveGroup, 'b', { id: g.id });
  const { code } = f.call(rpcUpdateGroup, 'a', { id: g.id, kick: 'c' });
  deletePlayer(f.nk, 'd');
  assert.ok(!Object.entries(f.storage).some(([k, o]) => k.startsWith('group_points') && Object.keys(o.value.scores).length));
  assert.ok(!Object.keys(f.storage).some((k) => /_d$|_d_/.test(k)), 'historia par usuniętego konta');
  for (const id of ['b', 'c']) f.call(rpcJoinGroup, id, { code });
  assert.ok(f.call(rpcGetGroup, 'a', { id: g.id }).ranking.moment.every((r: any) => r.points === 0));
});

test('ranking grupy: skasowana i opuszczona grupa nie zostawia danych', () => {
  const f = fake();
  const one = f.withMembers('b');
  f.play(one.id, 'a', 'b', 'a');
  f.call(rpcDeleteGroup, 'a', { id: one.id });
  const two = f.withMembers('b');
  f.play(two.id, 'a', 'b', 'a');
  for (const id of ['a', 'b']) f.call(rpcLeaveGroup, id, { id: two.id });
  assert.deepEqual(f.storage, {});
  assert.equal(f.play(one.id, 'a', 'b', 'a'), null, 'mecz kończy się po skasowaniu grupy');
  assert.deepEqual(f.storage, {});
});

test('ranking grupy: gracz, który wyszedł w trakcie meczu, nie dostaje punktów; rywal tak', () => {
  const f = fake();
  const g = f.withMembers('b');
  f.call(rpcLeaveGroup, 'b', { id: g.id });
  assert.deepEqual(f.play(g.id, 'a', 'b', 'a'), { a: { gained: 3, total: 3 } });
  assert.deepEqual(f.play(g.id, 'a', 'b', 'b'), { a: { gained: 0, total: 3 } });
  // Wyjście dokładnie między sprawdzeniem członków a zapisem punktów.
  f.call(rpcJoinGroup, 'b', { code: g.code });
  f.hooks.beforeWrite = () => {
    f.hooks.beforeWrite = undefined;
    f.call(rpcLeaveGroup, 'b', { id: g.id });
  };
  f.play(g.id, 'a', 'b', 'b');
  const scores = f.storage[`group_points/moment_${g.id}`].value.scores;
  assert.deepEqual(Object.keys(scores), ['a']);
});

test('ranking grupy: konto usunięte w trakcie meczu nie zostawia śladu w punktach ani historii par', () => {
  const f = fake();
  const g = f.withMembers('bartek');
  deletePlayer(f.nk, 'bartek');
  assert.deepEqual(f.play(g.id, 'a', 'bartek', 'a'), { a: { gained: 3, total: 3 } });
  assert.doesNotMatch(JSON.stringify(f.storage), /bartek/);
});

test('ranking grupy: dwa mecze zapisujące naraz nie gubią punktów', () => {
  const f = fake();
  const g = f.withMembers('b', 'c');
  let writes = 0;
  f.hooks.beforeWrite = () => {
    // Drugi zapis pierwszego meczu to punkty; w tej chwili kończy się inny mecz.
    if (++writes === 2) f.play(g.id, 'a', 'c', 'c');
  };
  assert.equal(f.play(g.id, 'a', 'b', 'b')!.b.total, 3);
  assert.deepEqual(f.call(rpcGetGroup, 'a', { id: g.id }).ranking.moment.map((r: any) => r.points), [3, 3, 0]);
});

test('ranking grupy: rok zmienia się o polskiej północy, tabela zaczyna od zera', () => {
  const midnight = Date.UTC(2026, 11, 31, 23);
  assert.equal(rankingYear(midnight - 1), 2026);
  assert.equal(rankingYear(midnight), 2027);
  const f = fake();
  const g = f.withMembers('b');
  f.play(g.id, 'a', 'b', 'a', { now: midnight - 1 });
  assert.deepEqual(f.play(g.id, 'a', 'b', 'a', { now: midnight })!.a, { gained: 3, total: 3 });
});

test('ranking grupy: błąd bazy nie przerywa meczu', () => {
  const f = fake();
  const g = f.withMembers('b');
  f.hooks.beforeWrite = () => {
    throw new Error('db down');
  };
  assert.equal(f.play(g.id, 'a', 'b', 'a'), null);
  assert.equal(f.lines.length, 1);
});

const C = randomUUID();
const D = randomUUID();

test('dodanie znajomego: każdy członek, od razu i tylko znajomego', () => {
  const f = fake();
  const g = f.withMembers('b');
  f.friends.b = [C];
  assert.deepEqual(f.call(rpcAddGroupFriend, 'a', { id: g.id, userId: C }), { error: 'not_friend' });
  assert.deepEqual(ids(f.call(rpcAddGroupFriend, 'b', { id: g.id, userId: C })), ['a', 'b', C]);
  assert.deepEqual(ids(f.call(rpcAddGroupFriend, 'b', { id: g.id, userId: C })), ['a', 'b', C], 'drugi raz bez zmian');
  for (const userId of [undefined, 5, '', 'c', {}]) {
    assert.deepEqual(f.call(rpcAddGroupFriend, 'b', { id: g.id, userId }), { error: 'not_friend' });
  }
});

test('dodanie znajomego: obcy nie dopisze nikogo do cudzej grupy', () => {
  const f = fake();
  const g = f.withMembers();
  f.friends.obcy = [C];
  assert.deepEqual(f.call(rpcAddGroupFriend, 'obcy', { id: g.id, userId: C }), { error: 'not_found' });
  assert.deepEqual(ids(f.call(rpcGetGroup, 'a', { id: g.id })), ['a']);
});

test('dodanie znajomego: limit grup znajomego i pełna grupa', () => {
  const f = fake();
  const g = f.withMembers();
  f.friends.a = [C, D];
  for (let i = 0; i < GROUPS_PER_PLAYER; i++) f.call(rpcCreateGroup, C, { name: `Grupa ${i}` });
  assert.deepEqual(f.call(rpcAddGroupFriend, 'a', { id: g.id, userId: C }), { error: 'friend_limit' });
  for (let i = 1; i < GROUP_PLACES; i++) f.call(rpcJoinGroup, `m${i}`, { code: g.code });
  assert.deepEqual(f.call(rpcAddGroupFriend, 'a', { id: g.id, userId: D }), { error: 'full' });
});
