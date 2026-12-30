import { randomUUID } from 'node:crypto';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { deletePlayer } from '../src/profile';
import { forgetRoom, GUESTS_MAX, ROOM_MS, ROOMS_PER_HOUR, rpcCreateRoom, rpcEnterRoom, rpcGetRoom } from '../src/room';

const uuid = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const HOUR = 60 * 60 * 1000;

/** Nakama w pamięci: storage z wersjami, blokady i mecze. Czas przesuwa [pass]. */
function fake(t: { mock: { method: typeof import('node:test').mock.method } }) {
  let now = 1_800_000_000_000;
  t.mock.method(Date, 'now', () => now);
  const storage = new Map<string, any>();
  const blocked = new Set<string>();
  const matches: { id: string; params: any }[] = [];
  const over = new Set<string>();
  const logs: string[] = [];
  const hooks: { beforeWrite?: () => void } = {};
  let version = 0;
  const id = (k: any) => `${k.collection}/${k.key}/${k.userId}`;
  const checkVersion = (k: any) => {
    const v = storage.get(id(k))?.version;
    if (k.version === '*' ? v !== undefined : k.version && k.version !== v) throw new Error('version check failed');
  };
  const write = (writes: any[], deletes: any[]) => {
    const hook = hooks.beforeWrite;
    delete hooks.beforeWrite;
    hook?.();
    writes.concat(deletes).forEach(checkVersion);
    deletes.forEach((k) => storage.delete(id(k)));
    for (const w of writes) {
      assert.deepEqual([w.permissionRead, w.permissionWrite], [0, 0], 'klient nie czyta ani nie pisze');
      storage.set(id(w), { ...w, value: JSON.parse(JSON.stringify(w.value)), version: String(++version) });
    }
  };
  const nk = {
    uuidv4: randomUUID,
    storageRead: (keys: any[]) => keys.map((k) => storage.get(id(k))).filter(Boolean),
    storageWrite: (w: any[]) => write(w, []),
    storageDelete: (d: any[]) => write([], d),
    multiUpdate: (_a: unknown, w: any[] | null, d: any[] | null) => write(w ?? [], d ?? []),
    usersGetId: (ids: string[]) => ids.map((userId) => ({ userId, username: 'x', displayName: `Gracz${Number(userId.slice(-12))}` })),
    usersGetFriendStatus: (a: string, [b]: string[]) => (blocked.has(`${a}>${b}`) ? [{ state: 3 }] : []),
    matchCreate(_m: string, params: any) {
      matches.push({ id: `m${matches.length + 1}`, params });
      return `m${matches.length}`;
    },
    matchGet: (m: string) => (over.has(m) ? null : { matchId: m }),
    userGroupsList: () => ({ userGroups: [] }),
    leaderboardRecordDelete() {},
    sqlExec() {},
    accountDeleteId: (u: string) => [...storage.keys()].filter((k) => k.endsWith(u)).forEach((k) => storage.delete(k)),
  } as unknown as nkruntime.Nakama;
  const logger = new Proxy({}, { get: () => (m: string) => logs.push(m) }) as nkruntime.Logger;
  const call = (rpc: typeof rpcEnterRoom, n: number, payload: unknown) =>
    JSON.parse(rpc({ userId: uuid(n) } as nkruntime.Context, logger, nk, typeof payload === 'string' ? payload : JSON.stringify(payload)));
  return {
    nk, storage, blocked, matches, over, logs, hooks, call,
    pass: (ms: number) => (now += ms),
    create: (n: number, mode = 'moment'): string => call(rpcCreateRoom, n, { mode }).room.code,
    enter: (n: number, code: string, done?: unknown, look?: unknown) => call(rpcEnterRoom, n, { code, done, look }),
    get: (n: number) => call(rpcGetRoom, n, {}).room,
    rows: (collection: string) => [...storage.values()].filter((r) => r.collection === collection),
  };
}

test('pokój: kod, tryb i 24 godziny; drugi pokój unieważnia pierwszy', (t) => {
  const f = fake(t);
  const { room } = f.call(rpcCreateRoom, 1, { mode: 'combo' });
  assert.match(room.code, /^[A-HJ-NP-Z2-9]{8}$/);
  assert.deepEqual({ ...room, code: '' }, { code: '', mode: 'combo', expiresInMs: 24 * HOUR, waiting: null });
  assert.deepEqual(f.get(1), room);
  const next = f.create(1);
  assert.deepEqual(f.enter(2, room.code), { error: 'not_found' });
  assert.equal(f.enter(2, next).state, 'waiting');
  assert.equal(f.rows('rooms').length, 1);
  assert.equal(f.rows('room_codes').length, 1, 'stary kod nie zostaje');
});

test('zły tryb i zła treść są odrzucane, a bez logowania nic nie działa', (t) => {
  const f = fake(t);
  for (const p of ['', '{', 'null', '5', {}, { mode: 'turbo' }, { mode: 5 }]) {
    assert.deepEqual(f.call(rpcCreateRoom, 1, p), { error: 'invalid' }, JSON.stringify(p));
    assert.deepEqual(f.call(rpcEnterRoom, 1, p), { error: 'not_found' });
  }
  for (const rpc of [rpcCreateRoom, rpcEnterRoom, rpcGetRoom]) {
    assert.throws(() => rpc({} as nkruntime.Context, {} as nkruntime.Logger, f.nk, '{"mode":"moment"}'));
  }
  assert.equal(f.storage.size, 0);
});

test('najwyżej 10 nowych pokoi na godzinę, także przy żądaniach równoległych', (t) => {
  const f = fake(t);
  for (let i = 0; i < ROOMS_PER_HOUR - 1; i++) f.create(1);
  // Drugie żądanie zapisuje się między odczytem a zapisem pierwszego.
  f.hooks.beforeWrite = () => f.create(1);
  assert.deepEqual(f.call(rpcCreateRoom, 1, { mode: 'moment' }), { error: 'limit' });
  assert.equal(f.rows('room_codes').length, 1);
  assert.ok(f.get(1), 'odmowa nie kasuje obecnego pokoju');
  assert.ok(f.create(2), 'limit jest na gracza');
  f.pass(HOUR);
  assert.ok(f.create(1));
});

test('mecz powstaje dopiero, gdy autor i gość są razem, tylko dla nich, prywatny i w trybie autora', (t) => {
  const f = fake(t);
  const code = f.create(1, 'frenzy');
  assert.deepEqual(f.enter(2, code), { state: 'waiting', host: false, mode: 'frenzy', expiresInMs: ROOM_MS, nick: 'Gracz1' });
  assert.equal(f.matches.length, 0);
  f.pass(2000);
  assert.deepEqual(f.enter(1, code), { state: 'match', host: true, mode: 'frenzy', expiresInMs: ROOM_MS - 2000, nick: 'Gracz2', matchId: 'm1' });
  assert.equal(f.enter(2, code).matchId, 'm1');
  assert.deepEqual(f.matches.map((m) => m.params), [
    { private: 'true', mode: 'frenzy', room: 'true', players: JSON.stringify([uuid(1), uuid(2)]) },
  ]);
});

test('kod można wpisać małymi literami i z myślnikiem', (t) => {
  const f = fake(t);
  const code = f.create(1);
  assert.equal(f.enter(2, ` ${code.slice(0, 4)}-${code.slice(4)}`.toLowerCase()).state, 'waiting');
});

test('obecność wygasa po 5 s, a get_room jej nie daje', (t) => {
  const f = fake(t);
  const code = f.create(1);
  f.enter(2, code);
  f.pass(5000);
  assert.equal(f.get(1).waiting, 'Gracz2');
  f.pass(1);
  assert.equal(f.get(1).waiting, null);
  f.enter(2, code);
  f.get(1);
  assert.equal(f.enter(2, code).state, 'waiting', 'autor w menu nie jest w pokoju');
  assert.equal(f.enter(1, code).state, 'match');
});

test('gra pierwszy z czekających gości, pozostali widzą zajęty pokój', (t) => {
  const f = fake(t);
  const code = f.create(1);
  f.enter(2, code);
  f.enter(3, code);
  f.enter(2, code);
  assert.equal(f.enter(1, code).nick, 'Gracz2');
  assert.deepEqual(f.enter(3, code), { state: 'taken' });
  f.pass(HOUR);
  assert.deepEqual(f.enter(3, code), { state: 'taken' }, 'para zostaje do wygaśnięcia');
});

test('lista czekających ma limit i gubi nieobecnych', (t) => {
  const f = fake(t);
  const code = f.create(1);
  for (let i = 0; i < GUESTS_MAX + 5; i++) assert.equal(f.enter(10 + i, code).state, 'waiting');
  assert.equal(f.rows('rooms')[0].value.guests.length, GUESTS_MAX);
  f.pass(5001);
  f.enter(99, code);
  assert.deepEqual(f.rows('rooms')[0].value.guests.map((g: any) => g.id), [uuid(99)]);
});

test('nieistniejący, zły, wygasły i unieważniony kod oraz blokada w dowolną stronę odpowiadają tak samo', (t) => {
  const f = fake(t);
  const code = f.create(1);
  const missing = { error: 'not_found' };
  for (const bad of ['ABCDEFGH', '', 'x', 5, null, {}, 'A'.repeat(500)]) assert.deepEqual(f.enter(2, bad as string), missing);
  for (const pair of [`${uuid(1)}>${uuid(2)}`, `${uuid(2)}>${uuid(1)}`]) {
    f.blocked.clear();
    f.blocked.add(pair);
    assert.deepEqual(f.enter(2, code), missing);
    assert.deepEqual(f.enter(2, code, undefined, true), missing);
  }
  f.blocked.clear();
  f.pass(ROOM_MS - 1);
  assert.equal(f.enter(2, code).state, 'waiting');
  f.pass(1);
  assert.deepEqual(f.enter(2, code), missing);
  assert.deepEqual(f.enter(1, code), missing);
});

test('gość zablokowany w trakcie czekania nie dostaje meczu', (t) => {
  const f = fake(t);
  const code = f.create(1);
  f.enter(2, code);
  f.enter(3, code);
  f.blocked.add(`${uuid(1)}>${uuid(2)}`);
  assert.equal(f.get(1).waiting, 'Gracz3');
  assert.equal(f.enter(1, code).nick, 'Gracz3');
});

test('zgubiona odpowiedź: serwer oddaje ten sam mecz, dopóki gracz nie poda go jako done', (t) => {
  const f = fake(t);
  const code = f.create(1);
  f.enter(2, code);
  f.enter(1, code);
  for (const done of [undefined, 'm2', 5, {}, ['m1'], true]) assert.equal(f.enter(2, code, done).matchId, 'm1', String(done));
  assert.equal(f.enter(2, code, 'm1').state, 'waiting');
  assert.equal(f.enter(1, code).matchId, 'm1', 'done dotyczy tylko tego gracza');
  assert.equal(f.matches.length, 1);
});

test('rewanż: dopiero gdy obaj podali done, są obecni, a poprzedni mecz się skończył', (t) => {
  const f = fake(t);
  const code = f.create(1);
  f.enter(2, code);
  f.enter(1, code);
  f.over.add('m1');
  assert.equal(f.enter(1, code, 'm1').state, 'waiting');
  f.pass(5001);
  assert.equal(f.enter(2, code, 'm1').state, 'waiting', 'autor wyszedł z pokoju');
  assert.equal(f.enter(1, code, 'm1').matchId, 'm2');
  assert.equal(f.enter(2, code, 'm1').matchId, 'm2');
  // Nieskończony mecz blokuje następny, więc para nie zasypie serwera meczami.
  assert.equal(f.enter(1, code, 'm2').state, 'waiting');
  assert.equal(f.enter(2, code, 'm2').state, 'waiting');
  f.over.add('m2');
  assert.equal(f.enter(1, code, 'm2').matchId, 'm3');
  assert.deepEqual(f.matches.map((m) => m.params.players), Array(3).fill(JSON.stringify([uuid(1), uuid(2)])));
});

test('rewanż nie przedłuża pokoju', (t) => {
  const f = fake(t);
  const code = f.create(1);
  f.enter(2, code);
  f.enter(1, code);
  f.over.add('m1');
  f.pass(ROOM_MS);
  assert.deepEqual(f.enter(1, code, 'm1'), { error: 'not_found' });
});

test('done nie daje obcemu meczu ani miejsca', (t) => {
  const f = fake(t);
  const code = f.create(1);
  assert.equal(f.enter(2, code, 'm1').state, 'waiting');
  f.enter(1, code);
  assert.deepEqual(f.enter(3, code, 'm1'), { state: 'taken' });
});

test('dwóch graczy odpytuje w tej samej chwili: obaj dostają ten sam mecz', (t) => {
  const f = fake(t);
  const code = f.create(1);
  f.enter(2, code);
  let host: any;
  f.hooks.beforeWrite = () => (host = f.enter(1, code));
  const guest = f.enter(2, code);
  assert.equal(guest.matchId, host.matchId);
  assert.equal(f.rows('rooms')[0].value.matchId, host.matchId);
});

test('dwóch gości i autor naraz: miejsce dostaje jeden', (t) => {
  const f = fake(t);
  const code = f.create(1);
  f.enter(1, code);
  f.hooks.beforeWrite = () => assert.equal(f.enter(3, code).state, 'match');
  assert.deepEqual(f.enter(2, code), { state: 'taken' });
});

test('look podaje tryb bez obecności, więc nie zaczyna meczu', (t) => {
  const f = fake(t);
  const code = f.create(1, 'combo');
  f.enter(1, code);
  const { state, mode, nick } = f.enter(2, code, undefined, true);
  assert.deepEqual([state, mode, nick], ['waiting', 'combo', 'Gracz1']);
  assert.equal(f.matches.length, 0);
  assert.equal(f.get(1).waiting, null);
});

test('wygasły pokój znika ze storage przy pytaniu z menu', (t) => {
  const f = fake(t);
  f.create(1);
  f.pass(ROOM_MS);
  assert.equal(f.get(1), null);
  assert.equal(f.storage.size, 0);
  assert.equal(f.get(1), null);
});

test('usunięcie konta kasuje pokój i kod', (t) => {
  const f = fake(t);
  const code = f.create(1);
  f.create(2);
  deletePlayer(f.nk, uuid(1));
  assert.deepEqual(f.enter(3, code), { error: 'not_found' });
  assert.equal(f.rows('rooms').length + f.rows('room_codes').length, 2, 'został tylko pokój drugiego gracza');
  forgetRoom(f.nk, uuid(5)); // bez pokoju nic się nie dzieje
});

test('logi bez kodów, nicków i identyfikatorów', (t) => {
  const f = fake(t);
  const code = f.create(1);
  f.enter(2, code);
  f.enter(1, code);
  assert.deepEqual(f.logs, []);
});
