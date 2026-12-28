import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { onGooglePurchaseNotification, releasePurchases, rpcClaimPurchase, rpcGetPurchases } from '../src/purchases';

const SYSTEM = '00000000-0000-0000-0000-000000000000';
const TOKEN = 'token-pierwszego-zakupu.AO-J1Ow';
const TOKEN_2 = 'token-drugiego-zakupu.AO-J1Oz';
const OK = { removeAds: true };

interface Row {
  userId: string;
  value: { [k: string]: unknown };
  version: string;
  permissionRead?: number;
  permissionWrite?: number;
}

/** Nakama w pamięci: Google i tabela zakupów jak w core_purchase.go, storage z wersjami i transakcją (3.43.1). */
function fake(env: { [k: string]: string } = { GOOGLE_PURCHASES: 'on' }) {
  const storage = new Map<string, Row>();
  const bought = new Map<string, string>(); // tabela purchase: token -> profil
  const google: { [token: string]: { [k: string]: unknown } | string } = {
    [TOKEN]: { purchaseState: 0 },
    [TOKEN_2]: { purchaseState: 0 },
  };
  const receipts: { [k: string]: unknown }[] = [];
  const lines: string[] = [];
  const cache = new Map<string, unknown>();
  let version = 0;
  let beforeWrite: (() => void) | null = null;
  const id = (o: { collection: string; key: string; userId?: string }) => `${o.collection}/${o.key}/${o.userId ?? SYSTEM}`;
  const nk = {
    purchaseValidateGoogle(userId: string, receipt: string, persist: boolean) {
      assert.equal(persist, false, 'odrzucony zakup nie trafia do bazy');
      const r = JSON.parse(receipt);
      receipts.push(r);
      const answer = google[r.purchaseToken] ?? 'non-200 response from Google service, status=404, payload={"secret"}';
      if (typeof answer === 'string') throw new Error(`GoError: error validating Google receipt: ${answer}`);
      return {
        validatedPurchases: [{
          userId, productId: r.productId, transactionId: r.purchaseToken, purchaseTime: 0, environment: 'SANDBOX',
          store: 'GOOGLE_PLAY_STORE', providerResponse: JSON.stringify({ purchaseTimeMillis: '1700000000000', ...answer }),
        }],
      };
    },
    purchasesStore(list: { userId: string; transactionId: string; purchaseTime: number }[]) {
      return list.map((p) => {
        assert.equal(p.purchaseTime, 1700000000);
        const seenBefore = bought.has(p.transactionId);
        if (!seenBefore) bought.set(p.transactionId, p.userId);
        return { ...p, userId: bought.get(p.transactionId), seenBefore };
      });
    },
    sqlExec(_q: string, [userId, hash]: string[]) {
      for (const token of bought.keys()) if (sha(token) === hash) bought.set(token, userId);
      return { rowsAffected: 1 };
    },
    sha256Hash: sha,
    localcacheGet: (key: string, def: unknown) => cache.get(key) ?? def,
    localcachePut: (key: string, value: unknown) => cache.set(key, value),
    storageRead: (reads: { collection: string; key: string; userId: string }[]) => reads.flatMap((r) => {
      const row = storage.get(id(r));
      return row ? [{ ...structuredClone(row), collection: r.collection, key: r.key }] : [];
    }),
    storageWrite(writes: (Row & { collection: string; key: string })[]) {
      const race = beforeWrite;
      beforeWrite = null;
      race?.();
      for (const w of writes) {
        if (w.version !== (storage.get(id(w))?.version ?? '*')) throw new Error('GoError: version check failed');
      }
      for (const w of writes) storage.set(id(w), { ...structuredClone(w), userId: w.userId ?? SYSTEM, version: `v${++version}` });
    },
  } as unknown as nkruntime.Nakama;
  const add = (m: string) => lines.push(m);
  const log = { info: add, warn: add, error: add, debug: add } as unknown as nkruntime.Logger;
  const ctx = (userId?: string) => ({ userId, env }) as unknown as nkruntime.Context;
  const f = {
    storage, bought, google, receipts, lines, nk,
    claim: (userId: string | undefined, body: unknown = {}) => {
      const payload = typeof body === 'string' ? body : JSON.stringify({ product: 'remove_ads', token: TOKEN, ...(body as object) });
      return JSON.parse(rpcClaimPurchase(ctx(userId), log, nk, payload));
    },
    restore: (userId: string, token = TOKEN) => f.claim(userId, { token, restore: true }),
    has: (userId: string) => JSON.parse(rpcGetPurchases(ctx(userId), log, nk, '')).removeAds as boolean,
    status: (userId?: string) => JSON.parse(rpcGetPurchases(ctx(userId), log, nk, '')),
    refund: (token = TOKEN, type = 'REFUNDED', productId = 'remove_ads') => onGooglePurchaseNotification(
      ctx(), log, nk, { transactionId: token, productId, userId: 'ktokolwiek' } as nkruntime.ValidatedPurchase, '{}',
      type as nkruntime.IAPNotificationType,
    ),
    race: (action: () => void) => { beforeWrite = action; },
  };
  return f;
}

function sha(text: string): string {
  return createHash('sha256').update(text).digest('hex');
}

test('zakup daje uprawnienie tylko temu, kto go zgłosił, a zapisy są zamknięte dla klientów', () => {
  const f = fake();
  assert.deepEqual(f.status('a'), { available: true, removeAds: false });
  assert.deepEqual(f.claim('a'), OK);
  assert.deepEqual([f.has('a'), f.has('b')], [true, false]);
  assert.ok(f.storage.size > 0 && [...f.storage.values()].every((r) => r.permissionRead === 0 && r.permissionWrite === 0));
  assert.ok(!JSON.stringify([...f.storage]).includes(TOKEN), 'storage ma tylko skrót tokenu');
});

test('ponowne zgłoszenie jest idempotentne i nie pyta drugi raz Google', () => {
  const f = fake();
  f.claim('a');
  f.google[TOKEN] = 'timeout';
  assert.deepEqual(f.claim('a'), OK);
  assert.deepEqual(f.restore('a'), OK);
  assert.equal(f.receipts.length, 1);
});

test('nazwę paczki i produkt w zapytaniu do Google wybiera serwer', () => {
  const f = fake();
  f.claim('a', { packageName: 'com.obca.gra', productId: 'coins', purchaseState: 0 });
  assert.deepEqual(f.receipts, [{
    packageName: 'com.papersquare.paper_square_fighters', productId: 'remove_ads', purchaseToken: TOKEN, purchaseState: 0,
  }]);
});

test('zakup innego profilu: bez prośby gracza odmowa, na prośbę przeniesienie', () => {
  const f = fake();
  f.claim('a');
  assert.deepEqual(f.claim('b'), { error: 'in_use' });
  assert.deepEqual(f.claim('b', { restore: 'tak' }), { error: 'in_use' }, 'restore tylko jako prawdziwe true');
  assert.deepEqual([f.has('a'), f.has('b')], [true, false]);
  assert.deepEqual(f.restore('b'), OK);
  assert.deepEqual([f.has('a'), f.has('b')], [false, true]);
  assert.equal(f.bought.get(TOKEN), 'b', 'zapis Nakamy idzie za korzystającym, inaczej po usunięciu konta A zwrot by przepadł');
});

test('dwa przeniesienia naraz: korzysta dokładnie jeden profil', () => {
  const f = fake();
  f.claim('a');
  f.race(() => assert.deepEqual(f.restore('c'), OK));
  assert.deepEqual(f.restore('b'), OK);
  assert.deepEqual(['a', 'b', 'c'].filter(f.has), ['b']);

  const fresh = fake();
  fresh.race(() => assert.deepEqual(fresh.claim('c'), OK));
  assert.deepEqual(fresh.claim('b'), { error: 'in_use' });
  assert.deepEqual(['b', 'c'].filter(fresh.has), ['c']);
});

test('zwrot zabiera uprawnienie obecnemu profilowi i token już nie wraca', () => {
  const f = fake();
  f.claim('a');
  f.restore('b');
  f.refund();
  assert.deepEqual([f.has('a'), f.has('b')], [false, false]);
  for (const user of ['a', 'b', 'c']) assert.deepEqual(f.restore(user), { error: 'refunded' });
  f.refund(); // Google ponawia powiadomienia
  assert.equal(f.has('b'), false);
});

test('zwrot w trakcie przenoszenia wygrywa', () => {
  const f = fake();
  f.claim('a');
  f.race(() => f.refund());
  assert.deepEqual(f.restore('b'), { error: 'refunded' });
  assert.deepEqual(['a', 'b'].filter(f.has), []);
});

test('zwrot przed zgłoszeniem zakupu też go blokuje; inne powiadomienia nic nie zmieniają', () => {
  const f = fake();
  f.refund();
  assert.deepEqual(f.claim('a'), { error: 'refunded' });
  f.claim('a', { token: TOKEN_2 });
  f.refund(TOKEN_2, 'CANCELLED');
  f.refund(TOKEN_2, 'REFUNDED', 'coins');
  assert.equal(f.has('a'), true);
});

test('dwa zakupy na jednym profilu: zwrot albo przeniesienie jednego zostawia drugi', () => {
  const f = fake();
  f.claim('a');
  f.claim('a', { token: TOKEN_2 });
  f.refund();
  assert.equal(f.has('a'), true);
  assert.deepEqual(f.restore('b', TOKEN_2), OK);
  assert.deepEqual([f.has('a'), f.has('b')], [false, true]);
});

test('zwrot, którego nie da się zapisać, zgłasza błąd, żeby Google ponowił', () => {
  const f = fake();
  f.claim('a');
  (f.nk as { storageWrite: unknown }).storageWrite = () => { throw new Error('baza'); };
  assert.throws(() => f.refund());
});

test('usunięcie konta zwalnia zakup i kasuje powiązanie; potem przywraca go inny profil', () => {
  const f = fake();
  f.claim('a');
  releasePurchases(f.nk, 'a');
  assert.ok(![...f.storage.values()].some((r) => r.value.userId === 'a'));
  assert.equal(f.has('a'), false);
  f.bought.set(TOKEN, ''); // tak Nakama zostawia zakup usuniętego konta
  assert.deepEqual(f.claim('b'), OK);
  assert.equal(f.bought.get(TOKEN), 'b');
  releasePurchases(f.nk, 'c'); // gracz bez zakupów
});

test('profil, którego już nie ma, nie blokuje zakupu', () => {
  const f = fake();
  f.claim('a');
  for (const [key, row] of f.storage) if (row.userId === 'a') f.storage.delete(key); // kaskada po usunięciu konta
  assert.deepEqual(f.claim('b'), OK);
  assert.equal(f.has('b'), true);
});

test('stan zakupu bierzemy z odpowiedzi Google, bo Nakama sprawdza tylko pole od klienta', () => {
  const f = fake();
  for (const [answer, error] of [
    [{ purchaseState: 1 }, 'invalid'],
    [{ purchaseState: 0, quantity: 2 }, 'invalid'],
    [{ purchaseState: 0, obfuscatedExternalAccountId: 'x' }, 'invalid'],
    [{ purchaseState: 0, obfuscatedExternalProfileId: 'x' }, 'invalid'],
    [{ purchaseState: 2 }, 'pending'],
    [{ purchaseState: undefined }, 'invalid'],
    [{ purchaseState: 0, productId: 'coins' }, 'invalid'],
  ] as const) {
    f.google[TOKEN] = answer;
    assert.deepEqual(f.claim('a'), { error }, JSON.stringify(answer));
  }
  assert.equal(f.has('a'), false);
  assert.equal(f.bought.size, 0);
});

test('odrzucony zakup różni się od chwilowego błędu Google', () => {
  const service = (status: number) => `non-200 response from Google service, status=${status}, payload={}`;
  for (const [answer, error] of [
    [service(400), 'invalid'], [service(404), 'invalid'], [service(410), 'invalid'],
    [service(401), 'later'], [service(403), 'later'], [service(429), 'later'], [service(503), 'later'],
    ['non-200 response from Google auth, status=400, payload={}', 'later'],
    ['Get "https://x": dial tcp: i/o timeout', 'later'], ['google IAP is not configured', 'later'],
  ]) {
    const f = fake();
    f.google[TOKEN] = answer;
    assert.deepEqual(f.claim('a'), { error }, answer);
    assert.equal(f.has('a'), false);
  }
});

test('baza nie przyjmuje zapisu: chwilowy błąd, nie odrzucenie', () => {
  const f = fake();
  (f.nk as { storageWrite: unknown }).storageWrite = () => { throw new Error('baza'); };
  assert.deepEqual(f.claim('a'), { error: 'later' });
});

test('zły payload: odmowa bez pytania Google', () => {
  const f = fake();
  for (const bad of [
    '{', 'null', '5', '[]', {}, { token: 5 }, { token: '' }, { token: 'krotki' }, { token: '../../../inny/zasob/tokens/x' },
    { token: 'a b'.repeat(10) }, { token: 'a'.repeat(513) }, { product: 'coins' }, { product: undefined }, { product: ['remove_ads'] },
  ]) {
    const body = typeof bad === 'string' ? bad : JSON.stringify(bad).length === 2 ? '{}' : bad;
    assert.deepEqual(f.claim('a', body), { error: 'invalid' }, JSON.stringify(bad).slice(0, 50));
  }
  assert.equal(f.receipts.length, 0);
});

test('limit prób na profil chroni limit zapytań do Google', () => {
  const f = fake();
  f.google[TOKEN] = 'timeout';
  for (let i = 0; i < 30; i++) assert.deepEqual(f.claim('a'), { error: 'later' });
  assert.equal(f.receipts.length, 10);
  assert.deepEqual(f.claim('b', { token: TOKEN_2 }), OK, 'inny gracz ma własny limit');
});

test('serwer bez kluczy: zakupy niedostępne, ale posiadane uprawnienie widać', () => {
  const f = fake({});
  assert.deepEqual(f.claim('a'), { error: 'unavailable' });
  assert.deepEqual(f.status('a'), { available: false, removeAds: false });
  assert.equal(f.receipts.length, 0);
});

test('bez zalogowanego gracza wyjątek, a logi nie zdradzają tokenu ani gracza', () => {
  const f = fake();
  assert.throws(() => f.claim(undefined));
  assert.throws(() => f.status(undefined));
  f.claim('gracz-a');
  f.restore('gracz-b');
  f.refund();
  f.google[TOKEN_2] = `Get "https://x/${TOKEN_2}?access_token=abc": timeout`;
  f.claim('gracz-a', { token: TOKEN_2 });
  assert.ok(f.lines.length > 0);
  assert.ok(f.lines.every((l) => !/token|gracz-|access|https/.test(l)), f.lines.join('\n'));
});
