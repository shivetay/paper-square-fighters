// Pakiet 6 miejsc w grupie (ADR 0034): przypisanie, zwrot, granica 100 miejsc i naprawa limitu po przerwanym zapisie.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHash, randomUUID } from 'node:crypto';
import { rpcCreateGroup, rpcDeleteGroup, rpcGetGroup, rpcJoinGroup, rpcLeaveGroup } from '../src/groups';
import { deletePlayer } from '../src/profile';
import { onGooglePurchaseNotification, rpcClaimPurchase, rpcGetPurchases } from '../src/purchases';

const SYSTEM = '00000000-0000-0000-0000-000000000000';
const token = (i: number) => `token-pakietu-miejsc-nr-${i}.AO-J1Ow`;
const sha = (text: string) => createHash('sha256').update(text).digest('hex');

interface FakeGroup {
  id: string;
  name: string;
  metadata: unknown;
  maxCount: number;
  edges: { userId: string; state: number; at: number }[];
}

/** Nakama w pamięci: grupy, storage z wersjami i transakcją, Google i tabela zakupów. */
function fake() {
  const groups: FakeGroup[] = [];
  const storage = new Map<string, any>();
  const bought = new Map<string, string>();
  const google: { [token: string]: string | { [k: string]: unknown } } = {};
  const receipts: { [k: string]: unknown }[] = [];
  const lines: string[] = [];
  const cache = new Map<string, unknown>();
  const hooks: { beforeWrite?: () => void; afterWrite?: () => void; beforeGroupUpdate?: () => void } = {};
  const fire = (name: keyof typeof hooks) => {
    const hook = hooks[name];
    delete hooks[name];
    hook?.();
  };
  /** Nakama nie zapisuje zmian grup. */
  const outage = { on: false };
  let clock = 0;
  const id = (o: any) => `${o.collection}/${o.key}/${o.userId ?? SYSTEM}`;
  const byId = (groupId: string) => groups.find((g) => g.id === groupId)!;
  const drop = (groupId: string) => { groups.splice(groups.indexOf(byId(groupId)), 1); };
  const view = (g: FakeGroup) => ({ id: g.id, name: g.name, metadata: g.metadata, maxCount: g.maxCount, edgeCount: g.edges.length });
  const nk = {
    uuidv4: randomUUID,
    sha256Hash: sha,
    localcacheGet: (key: string, def: unknown) => cache.get(key) ?? def,
    localcachePut: (key: string, value: unknown) => cache.set(key, value),
    groupCreate(userId: string, name: string, _c: any, _l: any, _d: any, _a: any, _o: any, metadata: any, maxCount: number) {
      const g = { id: randomUUID(), name, metadata, maxCount, edges: [{ userId, state: 0, at: clock++ }] };
      groups.push(g);
      return view(g);
    },
    // Jak UpdateGroup w core_group.go 3.43.1: zmienia tylko podane pola, a limitu nie porównuje z liczbą członków.
    groupUpdate(groupId: string, ...[userId, name, creator, lang, desc, avatar, open, metadata, maxCount]: any[]) {
      fire('beforeGroupUpdate');
      if (outage.on) throw new Error('baza');
      const g = byId(groupId);
      if (!g) throw new Error('GoError: group not updated');
      assert.ok([userId, creator, lang, desc, avatar, open].every((v) => v === null || v === undefined));
      if (name) g.name = name;
      if (metadata) g.metadata = metadata;
      if (maxCount > 0) {
        // CHECK (edge_count <= max_count) w tabeli groups.
        if (maxCount < g.edges.length) throw new Error('GoError: error while trying to update group: groups_check');
        g.maxCount = maxCount;
      }
    },
    groupDelete: drop,
    groupsGetId: (ids: string[]) => groups.filter((g) => ids.includes(g.id)).map(view),
    groupsList: (name: string) => ({ groups: groups.filter((g) => g.name === name).map(view) }),
    groupUsersList: (groupId: string) => ({
      groupUsers: [...byId(groupId).edges].sort((a, b) => a.state - b.state || a.at - b.at)
        .map((e) => ({ user: { userId: e.userId, username: e.userId }, state: e.state })),
    }),
    userGroupsList: (userId: string) => ({
      userGroups: groups.flatMap((g) => g.edges.filter((e) => e.userId === userId).map((e) => ({ group: view(g), state: e.state }))),
    }),
    groupUsersAdd(groupId: string, ids: string[]) {
      const g = byId(groupId);
      if (g.edges.length + ids.length > g.maxCount) throw new Error('group full');
      for (const userId of ids) g.edges.push({ userId, state: 2, at: clock++ });
    },
    groupUsersPromote(groupId: string, ids: string[]) {
      for (const e of byId(groupId).edges) if (ids.includes(e.userId)) e.state = Math.max(0, e.state - 1);
    },
    groupUserLeave(groupId: string, userId: string) {
      const g = byId(groupId);
      g.edges = g.edges.filter((e) => e.userId !== userId);
      if (g.edges.length === 0) drop(groupId);
    },
    purchaseValidateGoogle(userId: string, receipt: string) {
      const r = JSON.parse(receipt);
      receipts.push(r);
      const answer = google[r.purchaseToken] ?? { purchaseState: 0, productId: 'group_places_6' };
      if (typeof answer === 'string') throw new Error(`GoError: error validating Google receipt: ${answer}`);
      return {
        validatedPurchases: [{
          userId, productId: r.productId, transactionId: r.purchaseToken, environment: 'SANDBOX',
          providerResponse: JSON.stringify({ purchaseTimeMillis: '1700000000000', ...answer }),
        }],
      };
    },
    purchasesStore: (list: any[]) => list.map((p) => {
      if (!bought.has(p.transactionId)) bought.set(p.transactionId, `${p.productId}:${p.userId}`);
      return { ...p, userId: bought.get(p.transactionId)!.split(':')[1] };
    }),
    sqlExec: () => ({ rowsAffected: 1 }),
    storageRead: (keys: any[]) => keys.flatMap((k) => (storage.has(id(k)) ? [structuredClone(storage.get(id(k)))] : [])),
    multiUpdate: (_accounts: unknown, writes: never[]) => nk.storageWrite(writes),
    storageWrite(writes: any[]) {
      fire('beforeWrite');
      for (const w of writes) {
        if (w.version !== undefined && w.version !== (storage.get(id(w))?.version ?? '*')) throw new Error('version check failed');
      }
      for (const w of writes) storage.set(id(w), { ...structuredClone(w), version: `v${++clock}` });
      fire('afterWrite');
    },
    storageDelete: (keys: any[]) => keys.forEach((k) => storage.delete(id(k))),
    leaderboardRecordDelete: () => undefined,
    authenticateCustom: (customId: string) => ({ userId: `konto-${customId}`, username: customId, created: false }),
    // Klucz obcy tabeli purchase: ON DELETE SET DEFAULT, czyli użytkownik zerowy, którego Nakama oddaje jako ''.
    accountDeleteId(userId: string) {
      for (const [t, row] of bought) if (row.endsWith(`:${userId}`)) bought.set(t, row.slice(0, -userId.length));
    },
  } as unknown as nkruntime.Nakama;
  const add = (m: string) => lines.push(m);
  const log = { info: add, warn: add, error: add, debug: add } as unknown as nkruntime.Logger;
  const ctx = (userId?: string) => ({ userId, env: { GOOGLE_PURCHASES: 'on' } }) as unknown as nkruntime.Context;
  const call = (rpc: typeof rpcGetGroup, userId: string, body: unknown = {}) => JSON.parse(rpc(ctx(userId), log, nk, JSON.stringify(body)));
  const f = {
    nk, groups, storage, bought, google, receipts, lines, hooks, outage, call,
    /** Grupa z właścicielem 'a' i członkami w podanej kolejności wejścia. */
    group(...ids: string[]) {
      const g = call(rpcCreateGroup, 'a', { name: 'Klasa 3B' });
      for (const userId of ids) call(rpcJoinGroup, userId, { code: g.code });
      return g as { id: string; code: string };
    },
    claim: (userId: string, groupId: unknown, i = 1, extra: object = {}) =>
      call(rpcClaimPurchase, userId, { product: 'group_places_6', token: token(i), groupId, ...extra }),
    join: (userId: string, code: string) => call(rpcJoinGroup, userId, { code }),
    limit: (groupId: string, userId = 'a') => call(rpcGetGroup, userId, { id: groupId }).limit,
    refund: (i = 1, productId = 'group_places_6') => onGooglePurchaseNotification(
      ctx(), log, nk, { transactionId: token(i), productId } as nkruntime.ValidatedPurchase, '{}', 'REFUNDED' as nkruntime.IAPNotificationType,
    ),
    /** Zwrot jak googleNotificationHandler w core_subscription.go 3.43.1: bez wiersza z profilem nie woła naszej funkcji. */
    googleRefund(i = 1) {
      if (bought.get(token(i))?.split(':')[1]) f.refund(i);
    },
    /** Same pakiety, bez wierszy tokenów (te zostają na zawsze). */
    packs: () => [...storage.keys()].filter((k) => k.startsWith('group_places/')),
  };
  return f;
}

const members = (n: number, prefix = 'm') => Array.from({ length: n }, (_, i) => `${prefix}${i}`);

test('grupa ma 10 miejsc, a pakiet od zwykłego członka dodaje 6 na stałe', () => {
  const f = fake();
  const g = f.group(...members(9));
  assert.equal(f.limit(g.id), 10);
  assert.deepEqual(f.join('x0', g.code), { error: 'full' });
  assert.deepEqual(f.claim('m3', g.id), { limit: 16 });
  assert.equal(f.limit(g.id), 16);
  for (const id of members(6, 'x')) assert.equal(f.join(id, g.code).limit, 16);
  assert.deepEqual(f.join('siedemnasty', g.code), { error: 'full' });
  assert.equal(f.groups[0].name, g.code, 'kod bez zmian');
  assert.deepEqual(f.groups[0].metadata, { name: 'Klasa 3B' }, 'nazwa bez zmian');
});

test('ponowne zgłoszenie tego samego tokenu niczego nie dodaje i nie przenosi miejsc', () => {
  const f = fake();
  const one = f.group('b');
  const two = f.group('b');
  f.claim('b', one.id);
  f.google[token(1)] = 'timeout';
  assert.deepEqual(f.claim('b', one.id), { limit: 16 });
  assert.deepEqual(f.claim('a', one.id), { limit: 16 });
  assert.deepEqual(f.claim('b', two.id), { error: 'used' });
  assert.deepEqual(f.claim('obcy', one.id), { error: 'used' }, 'obcy nie poznaje limitu cudzej grupy');
  assert.deepEqual([f.limit(one.id), f.limit(two.id)], [16, 10]);
  assert.equal(f.receipts.length, 1);
});

test('dwa zgłoszenia naraz tego samego tokenu: jeden pakiet w jednej grupie', () => {
  const f = fake();
  const one = f.group('b');
  const two = f.group('b');
  f.hooks.beforeWrite = () => assert.deepEqual(f.claim('b', one.id), { limit: 16 });
  assert.deepEqual(f.claim('a', one.id), { limit: 16 });
  f.hooks.beforeWrite = () => assert.deepEqual(f.claim('b', two.id, 2), { limit: 16 });
  assert.deepEqual(f.claim('a', one.id, 2), { error: 'used' });
  assert.deepEqual([f.limit(one.id), f.limit(two.id)], [16, 16]);
});

test('15 pakietów daje dokładnie 100 miejsc, szesnasty serwer odrzuca bez pytania Google', () => {
  const f = fake();
  const g = f.group('b', 'c');
  for (let i = 1; i <= 15; i++) assert.deepEqual(f.claim(['a', 'b', 'c'][i % 3], g.id, i), { limit: 10 + 6 * i });
  assert.equal(f.limit(g.id), 100);
  assert.deepEqual(f.claim('a', g.id, 16), { error: 'limit' });
  assert.equal(f.receipts.length, 15);
  const other = f.group();
  assert.deepEqual(f.claim('a', other.id, 16), { limit: 16 }, 'odrzucony zakup działa w innej grupie');
});

test('dwa różne tokeny naraz przy 94 miejscach: przechodzi jeden, drugi zostaje do użycia', () => {
  const f = fake();
  const g = f.group('b', 'c');
  for (let i = 1; i <= 14; i++) f.claim(['a', 'b', 'c'][i % 3], g.id, i);
  f.hooks.beforeWrite = () => assert.deepEqual(f.claim('c', g.id, 21), { limit: 100 });
  assert.deepEqual(f.claim('b', g.id, 20), { error: 'limit' });
  assert.equal(f.limit(g.id), 100);
  assert.deepEqual(f.claim('a', f.group().id, 20), { limit: 16 });
});

test('kto nie jest w grupie, nie doda jej miejsc; złe dane odpadają bez pytania Google', () => {
  const f = fake();
  const g = f.group('b');
  assert.deepEqual(f.claim('obcy', g.id), { error: 'not_found' });
  assert.deepEqual(f.claim('a', randomUUID()), { error: 'not_found' });
  for (const bad of [undefined, null, 5, '', 'x', {}, [g.id], `${g.id}'`, g.id.toUpperCase()]) {
    const { error } = f.claim('a', bad);
    assert.ok(error === 'invalid' || error === 'not_found', String(bad));
  }
  assert.deepEqual(f.claim('a', g.id, 1, { token: '../x' }), { error: 'invalid' });
  assert.equal(f.receipts.length, 0);
  assert.equal(f.limit(g.id), 10);
});

test('token „Bez reklam” nie daje miejsc, a token miejsc nie wyłącza reklam', () => {
  const f = fake();
  const g = f.group();
  f.google[token(1)] = { purchaseState: 0, productId: 'remove_ads' };
  assert.deepEqual(f.claim('a', g.id), { error: 'invalid' });
  assert.deepEqual(f.call(rpcClaimPurchase, 'a', { product: 'remove_ads', token: token(2) }), { error: 'invalid' });
  assert.deepEqual(f.receipts.map((r) => r.productId), ['group_places_6', 'remove_ads']);
  // Także gdy odpowiedź Google nie podaje produktu, a token jest już użyty.
  f.google[token(1)] = f.google[token(2)] = { purchaseState: 0 };
  assert.deepEqual(f.call(rpcClaimPurchase, 'a', { product: 'remove_ads', token: token(1) }), { removeAds: true });
  assert.deepEqual(f.claim('a', g.id, 1), { error: 'invalid' });
  assert.deepEqual(f.claim('a', g.id, 2), { limit: 16 });
  assert.deepEqual(f.call(rpcClaimPurchase, 'b', { product: 'remove_ads', token: token(2), restore: true }), { error: 'invalid' });
  assert.deepEqual([...f.bought.values()].map((row) => row.split(':')[0]), ['remove_ads', 'group_places_6']);
});

test('zakup kilku sztuk naraz nie daje pakietu, jedna sztuka daje', () => {
  const f = fake();
  const g = f.group();
  f.google[token(1)] = { purchaseState: 0, quantity: 3 };
  assert.deepEqual(f.claim('a', g.id), { error: 'invalid' });
  assert.deepEqual([f.limit(g.id), f.bought.size], [10, 0]);
  f.google[token(1)] = { purchaseState: 0, quantity: 1 };
  assert.deepEqual(f.claim('a', g.id), { limit: 16 });
});

test('czekająca płatność, odmowa i błąd Google nie dają miejsc', () => {
  const f = fake();
  const g = f.group();
  for (const [answer, error] of [
    [{ purchaseState: 2 }, 'pending'], [{ purchaseState: 1 }, 'invalid'], ['timeout', 'later'],
    ['non-200 response from Google service, status=404, payload={}', 'invalid'],
  ] as const) {
    f.google[token(1)] = answer;
    assert.deepEqual(f.claim('a', g.id), { error });
  }
  assert.equal(f.limit(g.id), 10);
  assert.equal(f.bought.size, 0);
});

test('zwrot zabiera jeden pakiet raz; obecni zostają, a nowi nie wejdą', () => {
  const f = fake();
  const g = f.group(...members(9));
  f.claim('a', g.id, 1);
  f.claim('b0', g.id, 9); // obcy, bez skutku
  f.claim('m1', g.id, 2);
  for (const id of members(8, 'x')) f.join(id, g.code);
  f.refund(1);
  f.refund(1);
  assert.equal(f.limit(g.id), 16);
  assert.equal(f.call(rpcGetGroup, 'a', { id: g.id }).members.length, 18);
  assert.deepEqual(f.join('nowy', g.code), { error: 'full' });
  for (const id of ['x0', 'x1', 'x2']) f.call(rpcLeaveGroup, id, { id: g.id });
  assert.equal(f.join('nowy', g.code).members.length, 16);
  assert.deepEqual(f.join('nowszy', g.code), { error: 'full' });
  assert.deepEqual(f.claim('a', g.id, 1), { error: 'refunded' });
  f.refund(2, 'remove_ads');
  assert.equal(f.limit(g.id), 16, 'powiadomienie o innym produkcie nic nie zmienia');
});

test('zwrot w trakcie zgłaszania albo przed nim wygrywa', () => {
  const f = fake();
  const g = f.group();
  f.hooks.beforeWrite = () => f.refund(1);
  assert.deepEqual(f.claim('a', g.id, 1), { error: 'refunded' });
  f.refund(2);
  assert.deepEqual(f.claim('a', g.id, 2), { error: 'refunded' });
  assert.equal(f.limit(g.id), 10);
});

test('skasowana grupa zabiera swoje pakiety, a tokenu nie da się użyć ponownie; zwrot nic już nie psuje', () => {
  const f = fake();
  const one = f.group('b');
  f.claim('b', one.id, 1);
  f.call(rpcDeleteGroup, 'a', { id: one.id });
  const two = f.group();
  f.claim('a', two.id, 2);
  f.call(rpcLeaveGroup, 'a', { id: two.id });
  const three = f.group();
  f.claim('a', three.id, 3);
  deletePlayer(f.nk, 'a');
  assert.equal(f.groups.length, 0);
  assert.deepEqual(f.packs(), []);
  const next = f.group('b');
  for (const i of [1, 2, 3]) {
    assert.deepEqual(f.claim('b', next.id, i), { error: 'used' });
    f.refund(i);
  }
  assert.equal(f.limit(next.id), 10);
  assert.deepEqual(f.packs(), []);
});

test('grupa skasowana w trakcie zgłoszenia: not_found, a zakup działa w innej grupie i tylko w jednej', () => {
  for (const moment of ['beforeWrite', 'afterWrite'] as const) {
    const f = fake();
    const [gone, one, two] = [f.group('b'), f.group('b'), f.group('b')];
    f.hooks[moment] = () => f.call(rpcDeleteGroup, 'a', { id: gone.id });
    assert.deepEqual(f.claim('b', gone.id), { error: 'not_found' }, moment);
    assert.deepEqual(f.packs(), []);
    assert.deepEqual(f.claim('b', gone.id), { error: 'not_found' });
    assert.deepEqual(f.claim('b', one.id), { limit: 16 });
    assert.deepEqual(f.claim('b', two.id), { error: 'used' });
    assert.deepEqual([f.limit(one.id), f.limit(two.id)], [16, 10]);
  }
});

test('grupa skasowana w trakcie zgłoszenia, a zwrot przychodzi, zanim token się zwolni: zwrot wygrywa', () => {
  const f = fake();
  const gone = f.group('b');
  f.hooks.afterWrite = () => {
    f.call(rpcDeleteGroup, 'a', { id: gone.id });
    f.hooks.beforeWrite = () => f.refund();
  };
  assert.deepEqual(f.claim('b', gone.id), { error: 'refunded' });
  assert.deepEqual(f.claim('b', f.group('b').id), { error: 'refunded' });
});

test('grupa skasowana w trakcie ponownego zgłoszenia: token, który dał jej miejsca, nie wraca do użycia', () => {
  const f = fake();
  const [gone, other] = [f.group('b'), f.group('b')];
  f.claim('b', gone.id);
  // Grupa znika między sprawdzeniem członków a odczytem limitu.
  const list = f.nk.groupUsersList;
  f.nk.groupUsersList = (id, ...rest) => {
    const found = list(id, ...rest);
    f.nk.groupUsersList = list;
    f.call(rpcDeleteGroup, 'a', { id });
    return found;
  };
  assert.deepEqual(f.claim('b', gone.id), { error: 'used' });
  assert.deepEqual(f.claim('b', other.id), { error: 'used' });
  assert.deepEqual(f.packs(), []);
});

test('kupujący odchodzi albo usuwa konto: miejsca zostają w grupie, a storage go nie zna', () => {
  const f = fake();
  const g = f.group('kupujacy', 'c');
  f.claim('kupujacy', g.id, 1);
  f.claim('kupujacy', g.id, 2);
  assert.ok(![...f.storage].some(([, row]) => JSON.stringify(row).includes('kupujacy')));
  assert.ok(![...f.storage].some(([, row]) => JSON.stringify(row).includes('token-')), 'tylko skróty tokenów');
  assert.ok([...f.storage.values()].every((row) => row.permissionRead === 0 && row.permissionWrite === 0));
  f.call(rpcLeaveGroup, 'kupujacy', { id: g.id });
  deletePlayer(f.nk, 'kupujacy');
  assert.equal(f.limit(g.id), 22);
  f.refund(1);
  assert.equal(f.limit(g.id), 16);
});

test('zwrot zabiera pakiet także po usunięciu kont kupującego i kolejnych właścicieli', () => {
  const f = fake();
  const g = f.group('kupujacy', 'c', 'd');
  assert.deepEqual(f.claim('kupujacy', g.id, 1), { limit: 16 });
  assert.deepEqual(f.claim('kupujacy', g.id, 2), { limit: 22 });
  assert.deepEqual(f.claim('kupujacy', g.id, 1), { limit: 22 }, 'ponowne zgłoszenie');
  for (const id of ['kupujacy', 'a', 'c']) deletePlayer(f.nk, id);
  assert.equal(f.limit(g.id, 'd'), 22);
  f.googleRefund(1);
  assert.equal(f.limit(g.id, 'd'), 16);
  f.googleRefund(1);
  f.googleRefund(2);
  assert.equal(f.limit(g.id, 'd'), 10);
});

test('tabela zakupów Nakamy nie wskazuje kupującego ani nikogo z grupy', () => {
  const f = fake();
  const g = f.group('b');
  f.claim('b', g.id);
  assert.deepEqual([...f.bought.values()], ['group_places_6:konto-system.group_places']);
});

test('awaria między pakietem a limitem Nakamy: naprawia ją odczyt grupy, wejście albo ponowne zgłoszenie', () => {
  const broken = (repair: (f: ReturnType<typeof fake>, g: { id: string; code: string }) => void) => {
    const f = fake();
    const g = f.group(...members(9));
    f.outage.on = true;
    assert.deepEqual(f.claim('a', g.id), { error: 'later' });
    f.outage.on = false;
    assert.equal(f.groups[0].maxCount, 10);
    repair(f, g);
    assert.equal(f.groups[0].maxCount, 16);
  };
  broken((f, g) => assert.equal(f.limit(g.id), 16));
  broken((f, g) => assert.equal(f.join('nowy', g.code).members.length, 11));
  broken((f, g) => assert.deepEqual(f.claim('a', g.id), { limit: 16 }));
});

test('awaria przy zwrocie: Google ponawia, a do tego czasu wejście i tak pilnuje niższego limitu', () => {
  const f = fake();
  const g = f.group(...members(9));
  f.claim('a', g.id);
  f.outage.on = true;
  assert.throws(() => f.refund());
  f.outage.on = false;
  assert.equal(f.groups[0].maxCount, 16);
  assert.deepEqual(f.join('nowy', g.code), { error: 'full' });
  f.groups[0].maxCount = 16;
  f.refund();
  assert.equal(f.groups[0].maxCount, 10);
});

test('spóźniona naprawa limitu nie cofa nowszego pakietu', () => {
  const f = fake();
  const g = f.group();
  f.claim('a', g.id, 1);
  f.groups[0].maxCount = 10; // przerwany zapis
  f.hooks.beforeGroupUpdate = () => assert.deepEqual(f.claim('a', g.id, 2), { limit: 22 });
  assert.equal(f.limit(g.id), 22);
  assert.equal(f.groups[0].maxCount, 22);
});

test('stan zakupów gracza nie zależy od miejsc, a logi nie mają tokenu, gracza ani grupy', () => {
  const f = fake();
  const g = f.group('gracz-b');
  f.claim('gracz-b', g.id);
  f.refund();
  assert.deepEqual(f.call(rpcGetPurchases, 'gracz-b'), { available: true, removeAds: false, packs: [] });
  assert.ok(f.lines.length >= 2);
  assert.ok(f.lines.every((l) => !l.includes('token') && !l.includes('gracz-b') && !l.includes(g.id)), f.lines.join('\n'));
});

test('po zwrocie przy zbyt wielu członkach grupa działa, a miejsca zamykają się, gdy ktoś wychodzi', () => {
  const f = fake();
  const g = f.group(...members(9));
  f.claim('a', g.id);
  for (const id of members(3, 'x')) f.join(id, g.code);
  // Ktoś wchodzi między odczytem grupy a zapisem limitu: zapis się nie uda i trzeba policzyć go od nowa.
  f.hooks.beforeGroupUpdate = () => f.groups[0].edges.push({ userId: 'x3', state: 2, at: 999 });
  f.refund();
  const after = f.call(rpcGetGroup, 'a', { id: g.id });
  assert.deepEqual([after.limit, after.members.length, f.groups[0].maxCount], [10, 14, 14]);
  f.call(rpcLeaveGroup, 'x3', { id: g.id });
  assert.deepEqual(f.join('nowy', g.code), { error: 'full' });
  for (const id of ['x0', 'x1', 'x2', 'm8']) f.call(rpcLeaveGroup, id, { id: g.id });
  assert.equal(f.join('nowy', g.code).members.length, 10);
  assert.deepEqual(f.join('nowy2', g.code), { error: 'full' });
  assert.equal(f.groups[0].maxCount, 10);
});
