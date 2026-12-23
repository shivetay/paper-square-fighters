import { test } from 'node:test';
import assert from 'node:assert/strict';
import { FRIENDS_MAX, INVITES_RECEIVED_MAX, INVITES_SENT_MAX, rpcListFriends, rpcUpdateFriends } from '../src/friends';

const uuid = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;

/** Relacje Nakamy w pamięci: edges[a][b] = stan b na liście a. */
function fake() {
  const edges: { [a: string]: { [b: string]: number } } = {};
  const of = (id: string) => (edges[id] = edges[id] ?? {});
  const user = (userId: string) => {
    const n = Number(userId.slice(-12));
    return { userId, username: `gracz${n}`, displayName: `Gracz${n}`, avatarUrl: 'avatar:3', googleId: `google-${n}` };
  };
  const cleaned: string[][] = [];
  const hooks: { beforeAdd?: () => void; afterAdd?: () => void } = {};
  const nk = {
    friendsList: (id: string, limit: number, state: number) => ({
      friends: Object.keys(of(id)).filter((o) => of(id)[o] === state).slice(0, limit).map((o) => ({ user: user(o), state })),
    }),
    usersGetFriendStatus: (id: string, [o]: string[]) => (of(id)[o] === undefined ? [] : [{ user: user(o), state: of(id)[o] }]),
    friendsAdd(id: string, _u: string, [o]: string[]) {
      hooks.beforeAdd?.();
      if (of(id)[o] === 3 || of(o)[id] === 3) return;
      if (of(id)[o] === 2) {
        of(id)[o] = 0;
        of(o)[id] = 0;
      } else if (of(id)[o] === undefined) {
        of(id)[o] = 1;
        of(o)[id] = 2;
      }
      hooks.afterAdd?.();
    },
    friendsDelete(id: string, _u: string, [o]: string[]) {
      delete of(id)[o];
      if (of(o)[id] !== 3) delete of(o)[id];
    },
    friendsBlock(id: string, _u: string, [o]: string[]) {
      of(id)[o] = 3;
      if (of(o)[id] !== 3) delete of(o)[id];
    },
    usersGetUsername: ([name]: string[]) => (/^gracz\d+$/.test(name) ? [user(uuid(Number(name.slice(5))))] : []),
    sqlExec: (_q: string, params: string[]) => cleaned.push(params),
  } as unknown as nkruntime.Nakama;
  const raw = (rpc: typeof rpcListFriends, n: number, payload: string) =>
    JSON.parse(rpc({ userId: uuid(n), username: `gracz${n}` } as nkruntime.Context, {} as nkruntime.Logger, nk, payload));
  const update = (n: number, body: unknown) => raw(rpcUpdateFriends, n, JSON.stringify(body));
  const list = (n: number) => {
    const l = raw(rpcListFriends, n, '');
    const nicks = (key: string) => l[key].map((u: any) => u.nick);
    return { friends: nicks('friends'), received: nicks('received'), sent: nicks('sent') };
  };
  const link = (a: number, b: number, state: number, back: number) => {
    of(uuid(a))[uuid(b)] = state;
    of(uuid(b))[uuid(a)] = back;
  };
  return { edges, cleaned, hooks, raw, update, list, link };
}

const none = { friends: [], received: [], sent: [] };

test('zaproszenie po nicku i przyjęcie: obie strony są znajomymi', () => {
  const f = fake();
  assert.equal(f.update(1, { action: 'invite', nick: 'GRACZ2' }).sent[0].nick, 'Gracz2');
  assert.deepEqual(f.list(2), { ...none, received: ['Gracz1'] });
  const after = f.update(2, { action: 'accept', userId: uuid(1) });
  assert.deepEqual(after.friends, [{ userId: uuid(1), nick: 'Gracz1', avatar: 3 }], 'bez identyfikatora Google');
  assert.deepEqual(f.list(1), { ...none, friends: ['Gracz2'] });
  assert.deepEqual(f.cleaned, [[uuid(2), uuid(1)], [uuid(1), uuid(2)]], 'powiadomienia Nakamy z nickiem skasowane');
});

test('zaproszenie w obie strony od razu daje znajomość', () => {
  const f = fake();
  f.update(1, { action: 'invite', nick: 'Gracz2' });
  assert.equal(f.update(2, { action: 'invite', nick: 'Gracz1' }).friends.length, 1);
});

test('odmowy: zły nick, nieznany gracz, własny nick, już znajomy', () => {
  const f = fake();
  f.link(1, 2, 0, 0);
  for (const nick of [undefined, 5, {}, '', 'ab', 'a b', 'x'.repeat(17)]) {
    assert.deepEqual(f.update(1, { action: 'invite', nick }), { error: 'invalid' }, String(nick));
  }
  assert.deepEqual(f.update(1, { action: 'invite', nick: 'nikt' }), { error: 'not_found' });
  assert.deepEqual(f.update(1, { action: 'invite', nick: 'Gracz1' }), { error: 'self' });
  assert.deepEqual(f.update(1, { action: 'invite', nick: 'Gracz2' }), { error: 'already' });
});

test('nie da się przyjąć własnego zaproszenia ani działać na graczu spoza listy', () => {
  const f = fake();
  f.update(1, { action: 'invite', nick: 'Gracz2' });
  assert.deepEqual(f.update(1, { action: 'accept', userId: uuid(2) }), { error: 'not_found' });
  for (const action of ['accept', 'remove', 'block']) {
    assert.deepEqual(f.update(1, { action, userId: uuid(3) }), { error: 'not_found' }, action);
    assert.deepEqual(f.update(1, { action, userId: 'x' }), { error: 'invalid' }, action);
  }
  assert.deepEqual(f.update(1, { action: 'hack', userId: uuid(2) }), { error: 'invalid' });
  for (const payload of ['', 'null', '{', '5']) assert.deepEqual(f.raw(rpcUpdateFriends, 1, payload), { error: 'invalid' });
  assert.deepEqual(f.list(2), { ...none, received: ['Gracz1'] });
});

test('remove: odmowa, cofnięcie zaproszenia i usunięcie znajomego znikają u obu', () => {
  for (const [state, back] of [[0, 0], [1, 2], [2, 1]]) {
    const f = fake();
    f.link(1, 2, state, back);
    f.update(1, { action: 'remove', userId: uuid(2) });
    assert.deepEqual([f.list(1), f.list(2)], [none, none]);
    assert.deepEqual(f.cleaned, [[uuid(2), uuid(1)]], 'powiadomienie Nakamy z nazwą gracza skasowane');
  }
});

test('blokada: kolejne zaproszenie nie dociera, a nadawca nie dostaje o niej informacji', () => {
  const f = fake();
  f.update(1, { action: 'invite', nick: 'Gracz2' });
  f.update(2, { action: 'block', userId: uuid(1) });
  const again = f.update(1, { action: 'invite', nick: 'Gracz2' });
  assert.equal(again.error, undefined);
  assert.deepEqual(f.list(2), none);
  // Zablokowany nie zdejmie blokady, a blokujący zdejmuje ją, gdy sam zaprosi.
  assert.deepEqual(f.update(1, { action: 'remove', userId: uuid(2) }), { error: 'not_found' });
  f.update(2, { action: 'invite', nick: 'Gracz1' });
  assert.deepEqual(f.list(1), { ...none, received: ['Gracz2'] });
});

test('limity: znajomi, wysłane i otrzymane zaproszenia', () => {
  const f = fake();
  for (let i = 0; i < INVITES_SENT_MAX; i++) f.link(1, 100 + i, 1, 2);
  assert.deepEqual(f.update(1, { action: 'invite', nick: 'Gracz2' }), { error: 'sent_limit' });
  for (let i = 0; i < INVITES_RECEIVED_MAX; i++) f.link(3, 200 + i, 2, 1);
  assert.deepEqual(f.update(4, { action: 'invite', nick: 'Gracz3' }), { error: 'unavailable' });
  for (let i = 0; i < FRIENDS_MAX; i++) f.link(5, 300 + i, 0, 0);
  assert.deepEqual(f.update(5, { action: 'invite', nick: 'Gracz2' }), { error: 'limit' });
  f.link(5, 6, 2, 1);
  assert.deepEqual(f.update(5, { action: 'accept', userId: uuid(6) }), { error: 'limit' });
  f.link(7, 5, 2, 1);
  assert.deepEqual(f.update(7, { action: 'accept', userId: uuid(5) }), { error: 'unavailable' });
});

test('równoległe zaproszenia nie przebijają limitu', () => {
  const f = fake();
  for (let i = 0; i < INVITES_SENT_MAX - 1; i++) f.link(1, 100 + i, 1, 2);
  f.hooks.afterAdd = () => f.link(1, 999, 1, 2);
  assert.deepEqual(f.update(1, { action: 'invite', nick: 'Gracz2' }), { error: 'sent_limit' });
  assert.deepEqual(f.list(2), none);
});

test('równoległe zaproszenia od wielu graczy nie przebijają limitu otrzymanych', () => {
  const f = fake();
  for (let i = 0; i < INVITES_RECEIVED_MAX - 1; i++) f.link(3, 200 + i, 2, 1);
  f.hooks.afterAdd = () => f.link(3, 999, 2, 1);
  assert.deepEqual(f.update(4, { action: 'invite', nick: 'Gracz3' }), { error: 'unavailable' });
  assert.equal(f.list(3).received.length, INVITES_RECEIVED_MAX);
  assert.deepEqual(f.list(4), none);
});

test('równoległe przyjęcia nie przebijają limitu znajomych po żadnej stronie', () => {
  for (const [full, error] of [[5, 'limit'], [6, 'unavailable']] as const) {
    for (const body of [{ action: 'accept', userId: uuid(6) }, { action: 'invite', nick: 'Gracz6' }]) {
      const f = fake();
      for (let i = 0; i < FRIENDS_MAX - 1; i++) f.link(full, 300 + i, 0, 0);
      f.link(5, 6, 2, 1);
      f.hooks.afterAdd = () => f.link(full, 999, 0, 0);
      assert.deepEqual(f.update(5, body), { error });
      assert.equal(f.list(full).friends.length, FRIENDS_MAX);
      assert.deepEqual(f.list(full === 5 ? 6 : 5), none);
    }
  }
});

test('blokadę zdejmuje zaproszenie także przy ponad 100 blokadach', () => {
  const f = fake();
  for (let i = 0; i < 120; i++) f.link(1, 400 + i, 3, 1);
  f.update(1, { action: 'invite', nick: 'Gracz519' });
  assert.equal(f.list(519).received.length, 1);
});

test('dwie zmiany w tej samej chwili: zapis jest ponawiany', () => {
  const f = fake();
  let failures = 3;
  f.hooks.beforeAdd = () => {
    if (failures-- > 0) throw new Error('duplicate key user_edge_pkey');
  };
  assert.equal(f.update(1, { action: 'invite', nick: 'Gracz2' }).sent.length, 1);
});
