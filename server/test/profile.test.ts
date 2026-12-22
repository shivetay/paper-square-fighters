import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  afterAuthenticateDevice,
  AVATAR_COUNT,
  beforeAuthenticateDevice,
  NICK_COOLDOWN_MS,
  nickProblem,
  randomNick,
  rejectDeleteAccount,
  rejectRequest,
  rpcDeleteAccount,
  rpcGetNicks,
  rpcGetProfile,
  rpcUpdateProfile,
} from '../src/profile';
import { PAIR_COLLECTION } from '../src/ranking';

const DAY = 24 * 60 * 60 * 1000;

test('nick: 3–16 znaków, tylko litery bez polskich znaków, cyfry i _', () => {
  for (const ok of ['abc', 'Ink_Fox', 'a234567890123456', 'Anna99']) assert.equal(nickProblem(ok), null, ok);
  for (const bad of ['ab', 'a2345678901234567', 'Zażółć', 'a b c', 'abc!', '', ' abc', 'abc\n', 5, null, undefined, {}]) {
    assert.equal(nickProblem(bad), 'invalid', String(bad));
  }
});

test('nick: filtr wulgaryzmów po polsku i angielsku, także z cyframi, podkreśleniami i powtórzeniami', () => {
  for (const bad of ['Kurwa1', 'xX_chuj_Xx', 'FUCKyou', 'f_u_c_k', 'fuuuuck', 'sh1t', 'P1zda', 'n1gg3r']) {
    assert.equal(nickProblem(bad), 'profanity', bad);
  }
  for (const ok of ['Dickens', 'Peacock', 'Assassin', 'Scunner', 'Classic']) assert.equal(nickProblem(ok), null, ok);
});

test('losowy nick zawsze spełnia zasady', () => {
  for (let i = 0; i < 5000; i++) {
    const nick = randomNick();
    assert.equal(nickProblem(nick), null, nick);
  }
});

// ---------- Nakama w pamięci ----------

interface FakeUser {
  userId: string;
  username: string;
  displayName: string;
  avatarUrl: string;
}

function fake(users: FakeUser[] = []) {
  const storage: { [k: string]: { value: any; version: string; permissionRead?: number; permissionWrite?: number } } = {};
  const sql: { query: string; args: any[] }[] = [];
  const deleted: string[] = [];
  const calls: string[] = [];
  let version = 0;
  const set = (u: FakeUser, a: { username?: string | null; displayName?: string | null; avatarUrl?: string | null }) => {
    if (a.username && users.some((o) => o !== u && o.username === a.username)) throw new Error('Username is already in use.');
    if (a.username != null) u.username = a.username;
    if (a.displayName != null) u.displayName = a.displayName;
    if (a.avatarUrl != null) u.avatarUrl = a.avatarUrl;
  };
  const byId = (id: string) => users.find((u) => u.userId === id)!;
  const nk = {
    usersGetId: (ids: string[]) => users.filter((u) => ids.includes(u.userId)).map((u) => ({ ...u })),
    usersGetUsername: (names: string[]) => users.filter((u) => names.includes(u.username)).map((u) => ({ ...u })),
    accountUpdateId(id: string, username: any, displayName: any, _t: any, _l: any, _g: any, avatarUrl: any) {
      set(byId(id), { username, displayName, avatarUrl });
    },
    multiUpdate(accounts: any[], writes: any[]) {
      for (const w of writes) {
        const cur = storage[`${w.collection}/${w.key}/${w.userId}`];
        if (w.version === '*' ? cur : cur?.version !== w.version) throw new Error('version conflict');
      }
      for (const a of accounts) set(byId(a.userId), a);
      for (const w of writes) storage[`${w.collection}/${w.key}/${w.userId}`] = { ...w, version: String(++version) };
      return {};
    },
    storageRead: (keys: any[]) =>
      keys.map((k) => storage[`${k.collection}/${k.key}/${k.userId}`]).filter(Boolean),
    sqlExec: (query: string, args: any[]) => {
      calls.push('pairs');
      sql.push({ query, args });
    },
    leaderboardRecordDelete: (board: string, id: string) => calls.push(`${board}:${id}`),
    userGroupsList: () => ({}), // bez grup; wychodzenie z grup sprawdza groups.test.ts
    accountDeleteId: (id: string) => {
      calls.push('account');
      deleted.push(id);
    },
  } as unknown as nkruntime.Nakama;
  const lines: string[] = [];
  const add = (m: string) => lines.push(m);
  const log = { info: add, warn: add, error: add, debug: add } as unknown as nkruntime.Logger;
  const ctx = (userId?: string) => ({ userId }) as unknown as nkruntime.Context;
  const update = (id: string, body: unknown) => JSON.parse(rpcUpdateProfile(ctx(id), log, nk, JSON.stringify(body)));
  return { nk, log, lines, ctx, users, storage, sql, deleted, calls, update };
}

const user = (userId: string, nick: string): FakeUser => ({ userId, username: nick.toLowerCase(), displayName: nick, avatarUrl: '' });

function atTime(t: any, now: number) {
  t.mock.timers.enable({ apis: ['Date'], now });
}

test('zmiana nicku: pierwsza od razu, kolejna dopiero po 7 dniach', (t) => {
  atTime(t, 100 * DAY);
  assert.equal(NICK_COOLDOWN_MS, 7 * DAY);
  const f = fake([user('a', 'InkFox1000')]);
  const first = f.update('a', { nick: 'Anna' });
  assert.equal(first.nick, 'Anna');
  assert.equal(first.nextNickAt, 107 * DAY);
  assert.equal(f.users[0].username, 'anna', 'unikalna nazwa małymi literami');

  t.mock.timers.setTime(107 * DAY - 1);
  assert.deepEqual(f.update('a', { nick: 'Ola' }), { error: 'cooldown', nextNickAt: 107 * DAY });
  assert.equal(f.users[0].displayName, 'Anna');
  t.mock.timers.setTime(107 * DAY);
  assert.equal(f.update('a', { nick: 'Ola' }).nick, 'Ola');
});

test('nick zajęty bez względu na wielkość liter; nieudana próba nie zużywa zmiany', () => {
  const f = fake([user('a', 'InkFox1000'), user('b', 'Bartek')]);
  assert.deepEqual(f.update('a', { nick: 'bARTEK' }), { error: 'taken' });
  assert.deepEqual(f.update('a', { nick: 'x' }), { error: 'invalid' });
  assert.deepEqual(f.update('a', { nick: 'kurwa' }), { error: 'profanity' });
  assert.equal(f.update('a', { nick: 'Anna' }).nick, 'Anna');
});

test('ten sam nick nie zużywa zmiany', () => {
  const f = fake([user('a', 'Anna')]);
  assert.equal(f.update('a', { nick: 'Anna' }).nextNickAt, 0);
});

test('historia zmiany nicku jest ukryta przed klientami', () => {
  const f = fake([user('a', 'InkFox1000')]);
  f.update('a', { nick: 'Anna' });
  const [obj] = Object.values(f.storage);
  assert.equal(obj.permissionRead, 0);
  assert.equal(obj.permissionWrite, 0);
});

test('awatar: tylko numer z listy', () => {
  const f = fake([user('a', 'Anna')]);
  assert.equal(f.update('a', { avatar: AVATAR_COUNT - 1 }).avatar, AVATAR_COUNT - 1);
  for (const bad of [-1, AVATAR_COUNT, 1.5, '1', null, 'http://x']) {
    assert.deepEqual(f.update('a', { avatar: bad }), { error: 'invalid' }, String(bad));
  }
  assert.equal(f.users[0].avatarUrl, `avatar:${AVATAR_COUNT - 1}`);
});

test('profil: awatar null, dopóki gracz go nie wybrał; zły JSON to błąd invalid', () => {
  const f = fake([user('a', 'Anna')]);
  assert.deepEqual(JSON.parse(rpcGetProfile(f.ctx('a'), f.log, f.nk, '')), { nick: 'Anna', avatar: null, nextNickAt: 0, google: false });
  assert.deepEqual(JSON.parse(rpcUpdateProfile(f.ctx('a'), f.log, f.nk, '{')), { error: 'invalid' });
  assert.deepEqual(JSON.parse(rpcUpdateProfile(f.ctx('a'), f.log, f.nk, 'null')), { error: 'invalid' });
});

test('RPC bez zalogowanego gracza (klucz HTTP) są odrzucane', () => {
  const f = fake();
  for (const rpc of [rpcGetProfile, rpcUpdateProfile, rpcDeleteAccount, rpcGetNicks]) {
    assert.throws(() => rpc(f.ctx(undefined), f.log, f.nk, '{}'));
  }
  assert.equal(f.deleted.length, 0);
});

test('usunięcie konta: tylko własne, razem z historią par, bez danych gracza w logach', () => {
  const f = fake([user('a', 'Anna'), user('b', 'Bartek')]);
  rpcDeleteAccount(f.ctx('a'), f.log, f.nk, JSON.stringify({ userId: 'b' }));
  assert.deepEqual(f.deleted, ['a']);
  for (const { args } of f.sql) {
    assert.equal(args[0], PAIR_COLLECTION);
    assert.equal(args[2], '%a%');
  }
  assert.ok(f.lines.every((l) => !/Anna|\ba\b/.test(l)));
});

test('usunięcie konta: ranking czyszczony także po usunięciu, bo kończący się mecz mógł go w tym czasie zapisać', () => {
  const f = fake([user('a', 'Anna')]);
  rpcDeleteAccount(f.ctx('a'), f.log, f.nk, '');
  const after = f.calls.slice(f.calls.indexOf('account') + 1);
  assert.deepEqual(after.sort(), ['combo_points:a', 'frenzy_points:a', 'moment_points:a', 'pairs']);
});

test('logowanie: nazwa podana przez klienta jest ignorowana, nowe konto dostaje losowy nick', () => {
  const f = fake([user('a', 'temp'), user('b', 'Bartek')]);
  const req = beforeAuthenticateDevice(f.ctx(), f.log, f.nk, { account: { id: 'dev' }, create: true, username: 'kurwa' });
  assert.equal(req.username, '');
  afterAuthenticateDevice(f.ctx('a'), f.log, f.nk, { created: true }, req);
  assert.equal(nickProblem(f.users[0].displayName), null);
  assert.equal(f.users[0].username, f.users[0].displayName.toLowerCase());
  afterAuthenticateDevice(f.ctx('b'), f.log, f.nk, { created: false }, req);
  assert.equal(f.users[1].displayName, 'Bartek', 'istniejące konto zachowuje nick');
});

test('zapisy z pominięciem RPC są odrzucane', () => {
  assert.equal((rejectRequest as () => unknown)(), null);
  assert.throws(rejectDeleteAccount, 'przy usuwaniu konta null nie wystarcza');
});

test('nicki do rankingu: tylko nick po userId, bez innych danych konta', () => {
  const a = '11111111-1111-4111-8111-111111111111';
  const f = fake([{ ...user(a, 'Anna'), googleId: 'g-1' } as FakeUser]);
  const ask = (body: unknown) => JSON.parse(rpcGetNicks(f.ctx('x'), f.log, f.nk, JSON.stringify(body)));
  assert.deepEqual(ask({ ids: [a] }), { [a]: 'Anna' });
  assert.deepEqual(ask({ ids: [] }), {});
  for (const bad of [null, {}, { ids: 'x' }, { ids: ['nie-uuid'] }, { ids: [5] }, { ids: Array(101).fill(a) }]) {
    assert.deepEqual(ask(bad), { error: 'invalid' }, JSON.stringify(bad));
  }
});
