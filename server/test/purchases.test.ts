import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readMatchLook, rpcGetCosmetics, rpcUpdateCosmetics } from '../src/cosmetics';
import { rpcUpdateProfile } from '../src/profile';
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
  const avatars: { [userId: string]: number } = {}; // konta: numer awatara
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
        if (w.version && w.version !== (storage.get(id(w))?.version ?? '*')) throw new Error('GoError: version check failed');
      }
      for (const w of writes) storage.set(id(w), { ...structuredClone(w), userId: w.userId ?? SYSTEM, version: `v${++version}` });
    },
    /** Jedna transakcja: odrzucona wersja nie zmienia też kont. */
    multiUpdate(accounts: { userId: string; avatarUrl: string }[], writes: Row[]) {
      for (const w of writes) if (typeof w.userId !== 'string') throw new TypeError("expects 'userId' value to be a string");
      nk.storageWrite(writes as never[]);
      for (const a of accounts) avatars[a.userId] = Number(a.avatarUrl.replace('avatar:', ''));
    },
    usersGetId: ([userId]: string[]) => [{
      userId, username: userId, avatarUrl: avatars[userId] === undefined ? '' : `avatar:${avatars[userId]}`,
    }],
  } as unknown as nkruntime.Nakama;
  const add = (m: string) => lines.push(m);
  const log = { info: add, warn: add, error: add, debug: add } as unknown as nkruntime.Logger;
  const ctx = (userId?: string) => ({ userId, env }) as unknown as nkruntime.Context;
  const f = {
    storage, bought, google, receipts, lines, nk, avatars,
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
    looks: (userId: string) => JSON.parse(rpcGetCosmetics(ctx(userId), log, nk, '')),
    choose: (userId: string, body: unknown) => JSON.parse(rpcUpdateCosmetics(ctx(userId), log, nk, JSON.stringify(body))),
    avatar: (userId: string, avatar: number) => JSON.parse(rpcUpdateProfile(ctx(userId), log, nk, JSON.stringify({ avatar }))),
    race: (action: () => void) => { beforeWrite = action; },
  };
  return f;
}

function sha(text: string): string {
  return createHash('sha256').update(text).digest('hex');
}

test('zakup daje uprawnienie tylko temu, kto go zgłosił, a zapisy są zamknięte dla klientów', () => {
  const f = fake();
  assert.deepEqual(f.status('a'), { available: true, removeAds: false, packs: [] });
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
    { product: ['style_pens'] }, { product: 'constructor' }, { product: 'style_' }, { product: 'theme_notebook' },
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
  assert.deepEqual(f.status('a'), { available: false, removeAds: false, packs: [] });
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

// ---------- Pakiety stylistyczne (ADR 0036) ----------

/** Zawartość według tabeli w ADR 0036. */
const PACKS: { [product: string]: { kind: string; count: number } } = {
  style_emotes: { kind: 'emote', count: 6 },
  style_avatars: { kind: 'avatar', count: 14 },
  style_boards: { kind: 'board', count: 9 },
  style_pens: { kind: 'pen', count: 6 },
  style_themes: { kind: 'theme', count: 3 },
  theme_chalkboard: { kind: 'theme', count: 1 },
  theme_wood: { kind: 'theme', count: 1 },
  theme_brick: { kind: 'theme', count: 1 },
};
const buy = (f: ReturnType<typeof fake>, userId: string, product: string, token = TOKEN) => f.claim(userId, { product, token });
const FREE_EMOTES = ['hello', 'oops', 'bringItOn', 'haha', 'gg', 'niceMove'];

for (const [product, { kind, count }] of Object.entries(PACKS)) {
  test(`${product}: zakup, przeniesienie, zwrot i zwolnienie jak „Bez reklam”`, () => {
    const f = fake();
    assert.deepEqual(buy(f, 'a', product), { pack: product });
    assert.equal(f.receipts[0].productId, product);
    assert.deepEqual(f.status('a'), { available: true, removeAds: false, packs: [product] });
    const { owned } = f.looks('a');
    assert.equal(owned.length, count);
    assert.ok(owned.every((item: string) => item.startsWith(`${kind}:`)), owned.join());
    assert.deepEqual(f.storage.get('cosmetics/owned/a')?.value.items ?? [], [], 'rzeczy z pakietu nie są zapisane na stałe');

    assert.deepEqual(buy(f, 'b', product), { error: 'in_use' });
    assert.deepEqual(f.claim('b', { product, restore: true }), { pack: product });
    assert.deepEqual([f.looks('a').owned.length, f.looks('b').owned.length], [0, count]);

    releasePurchases(f.nk, 'b');
    assert.deepEqual(f.status('b').packs, []);
    assert.deepEqual(buy(f, 'c', product), { pack: product }, 'po usunięciu konta zakup jest wolny');

    f.refund(TOKEN, 'REFUNDED', product);
    assert.deepEqual([f.status('c').packs, f.looks('c').owned], [[], []]);
    assert.deepEqual(f.claim('c', { product, restore: true }), { error: 'refunded' });
  });
}

test('token jednego produktu nie daje innego, także po zwolnieniu i ze starym zapisem bez produktu', () => {
  const f = fake();
  buy(f, 'a', 'theme_wood');
  for (const product of ['style_themes', 'theme_brick', 'remove_ads']) {
    assert.deepEqual(f.claim('a', { product, restore: true }), { error: 'invalid' }, product);
  }
  releasePurchases(f.nk, 'a');
  assert.deepEqual(buy(f, 'a', 'style_themes'), { error: 'invalid' });
  assert.equal(f.receipts.length, 1, 'bez pytania Google');

  const old = fake();
  old.storage.set(`purchases/${sha(TOKEN)}/${SYSTEM}`, { userId: SYSTEM, value: { userId: 'a', refunded: false }, version: 'v' });
  old.storage.set('entitlements/remove_ads/a', { userId: 'a', value: { purchases: [sha(TOKEN)] }, version: 'v' });
  assert.equal(old.has('a'), true);
  assert.deepEqual(old.claim('a'), OK);
  assert.deepEqual(old.claim('a', { product: 'style_pens' }), { error: 'invalid' });
  assert.deepEqual(old.restore('b'), OK);
  old.refund();
  assert.equal(old.has('b'), false);
});

test('rzecz z dwóch źródeł zostaje po zwrocie jednego', () => {
  const f = fake();
  buy(f, 'a', 'theme_wood');
  buy(f, 'a', 'style_themes', TOKEN_2);
  assert.deepEqual(f.looks('a').owned.sort(), ['theme:brick', 'theme:chalkboard', 'theme:wood'], 'bez powtórzeń');
  f.choose('a', { theme: 'wood' });
  f.refund(TOKEN_2, 'REFUNDED', 'style_themes');
  assert.deepEqual([f.looks('a').owned, f.looks('a').theme], [['theme:wood'], 'wood']);
  f.refund(TOKEN, 'REFUNDED', 'theme_wood');
  assert.equal(f.looks('a').theme, 'notebook');
});

test('wybrane rzeczy działają w meczu i po zwrocie wracają do darmowych', () => {
  const f = fake();
  buy(f, 'a', 'style_pens');
  buy(f, 'a', 'style_emotes', TOKEN_2);
  f.choose('a', { pen: 'splat', emotes: ['wave', ...FREE_EMOTES.slice(1)] });
  const look = readMatchLook(f.nk, 'a');
  assert.deepEqual([look.pen, look.emotes.length], ['splat', 13]);
  f.refund(TOKEN, 'REFUNDED', 'style_pens');
  f.refund(TOKEN_2, 'REFUNDED', 'style_emotes');
  assert.deepEqual([readMatchLook(f.nk, 'a').pen, readMatchLook(f.nk, 'a').emotes.length], ['hatch', 7]);
  assert.deepEqual(f.looks('a').emotes, FREE_EMOTES);
});

test('awatar z pakietu: zwrot, przeniesienie i zwolnienie wracają do darmowego, choćby gracz go zmieniał', () => {
  for (const lose of [
    (f: ReturnType<typeof fake>) => f.refund(TOKEN, 'REFUNDED', 'style_avatars'),
    (f: ReturnType<typeof fake>) => f.claim('b', { product: 'style_avatars', restore: true }),
    (f: ReturnType<typeof fake>) => releasePurchases(f.nk, 'a'),
  ]) {
    for (const used of [5, 12]) {
      const f = fake();
      buy(f, 'a', 'style_avatars');
      for (const n of [used, 6, 2, used]) assert.equal(f.avatar('a', n).avatar, n);
      f.looks('a');
      lose(f);
      assert.equal(f.avatars.a, 0);
      assert.equal(readMatchLook(f.nk, 'a').avatar, 0);
      assert.deepEqual(f.looks('a').owned, []);
      assert.deepEqual([f.avatar('a', used), f.avatar('a', 6)], [{ error: 'not_owned' }, { error: 'not_owned' }]);
    }
  }
});

test('darmowy i posiadany skądinąd awatar zostaje po zwrocie', () => {
  const f = fake();
  f.storage.set('cosmetics/owned/a', { userId: 'a', value: { items: ['avatar:9'] }, version: 'v' });
  buy(f, 'a', 'style_avatars');
  f.avatar('a', 9);
  f.refund(TOKEN, 'REFUNDED', 'style_avatars');
  assert.deepEqual([f.avatars.a, f.looks('a').owned], [9, ['avatar:9']]);
  buy(f, 'a', 'style_avatars', TOKEN_2);
  f.avatar('a', 2);
  f.refund(TOKEN_2, 'REFUNDED', 'style_avatars');
  assert.equal(f.avatars.a, 2);
});

test('dawny darmowy awatar sprzed zakupu zostaje po zwrocie, nowe z pakietu nie', () => {
  const f = fake();
  f.avatars.a = 4;
  buy(f, 'a', 'style_avatars');
  f.avatar('a', 5);
  f.refund(TOKEN, 'REFUNDED', 'style_avatars');
  assert.deepEqual([f.avatars.a, f.looks('a').owned], [0, ['avatar:4']]);
  assert.equal(f.avatar('a', 4).avatar, 4);

  const still = fake();
  still.avatars.a = 4;
  buy(still, 'a', 'style_avatars');
  still.refund(TOKEN, 'REFUNDED', 'style_avatars');
  assert.equal(still.avatars.a, 4, 'nadal go używa');
});

test('zwrot i zmiana awatara naraz: gracz nie zostaje z awatarem z pakietu, bez względu na kolejność', () => {
  const refund = (f: ReturnType<typeof fake>) => f.refund(TOKEN, 'REFUNDED', 'style_avatars');
  const f = fake();
  buy(f, 'a', 'style_avatars');
  f.race(() => refund(f));
  assert.deepEqual(f.avatar('a', 5), { error: 'not_owned' });
  assert.deepEqual([f.avatars.a, f.looks('a').owned], [undefined, []]);

  const other = fake();
  buy(other, 'a', 'style_avatars');
  other.race(() => other.avatar('a', 5));
  refund(other);
  assert.deepEqual([other.avatars.a, other.looks('a').owned], [0, []]);
});

test('zwrot przerwany przez bazę niczego nie zmienia, a powtórka go kończy razem z awatarem', () => {
  const f = fake();
  buy(f, 'a', 'style_avatars');
  f.avatar('a', 5);
  const nk = f.nk as unknown as { storageWrite: unknown };
  const write = nk.storageWrite;
  nk.storageWrite = () => { throw new Error('baza'); };
  assert.throws(() => f.refund(TOKEN, 'REFUNDED', 'style_avatars'));
  assert.deepEqual([f.avatars.a, f.status('a').packs], [5, ['style_avatars']]);
  nk.storageWrite = write;
  f.refund(TOKEN, 'REFUNDED', 'style_avatars');
  assert.deepEqual([f.avatars.a, f.status('a').packs, f.looks('a').owned], [0, [], []]);
  f.avatar('a', 3);
  f.refund(TOKEN, 'REFUNDED', 'style_avatars'); // Google ponawia także udane
  assert.equal(f.avatars.a, 3);
});

test('usunięcie konta zwalnia wszystkie produkty gracza naraz', () => {
  const f = fake();
  f.claim('a');
  buy(f, 'a', 'style_avatars', TOKEN_2);
  releasePurchases(f.nk, 'a');
  assert.deepEqual(f.status('a'), { available: true, removeAds: false, packs: [] });
  assert.ok(![...f.storage].some(([key, r]) => key.startsWith('purchases/') && r.value.userId));
  assert.deepEqual([f.claim('b'), buy(f, 'b', 'style_avatars', TOKEN_2)], [OK, { pack: 'style_avatars' }]);
});
