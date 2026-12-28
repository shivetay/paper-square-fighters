import { test } from 'node:test';
import assert from 'node:assert/strict';
import { DEFAULT_EMOTES, readMatchLook, rpcGetCosmetics, rpcUpdateCosmetics } from '../src/cosmetics';
import { rpcGetProfile, rpcUpdateProfile } from '../src/profile';

/** Nakama w pamięci: jedno konto i storage. */
function fake(avatarUrl = '') {
  const user = { userId: 'a', username: 'anna', displayName: 'Anna', avatarUrl };
  const storage: { [k: string]: any } = {};
  let version = 0;
  const path = (k: any) => `${k.collection}/${k.key}/${k.userId}`;
  const nk = {
    usersGetId: () => [{ ...user }],
    storageRead: (keys: any[]) => keys.map((k) => storage[path(k)]).filter(Boolean),
    storageWrite(writes: any[]) {
      for (const w of writes) {
        const cur = storage[path(w)];
        if (w.version && (w.version === '*' ? cur : cur?.version !== w.version)) throw new Error('version conflict');
        storage[path(w)] = { ...w, version: String(++version) };
      }
    },
    multiUpdate(accounts: any[], writes: any[]) {
      nk.storageWrite(writes);
      for (const a of accounts) user.avatarUrl = a.avatarUrl;
    },
  } as unknown as nkruntime.Nakama;
  const log = {} as nkruntime.Logger;
  const ctx = (userId?: string) => ({ userId }) as unknown as nkruntime.Context;
  const own = (...items: string[]) => {
    storage['cosmetics/owned/a'] = { collection: 'cosmetics', key: 'owned', userId: 'a', value: { items }, version: String(++version) };
  };
  return {
    storage, own, ctx, log, nk,
    get: () => JSON.parse(rpcGetCosmetics(ctx('a'), log, nk, '')),
    update: (body: unknown) => JSON.parse(rpcUpdateCosmetics(ctx('a'), log, nk, JSON.stringify(body))),
    avatar: (avatar: number) => JSON.parse(rpcUpdateProfile(ctx('a'), log, nk, JSON.stringify({ avatar }))),
    profile: () => JSON.parse(rpcGetProfile(ctx('a'), log, nk, '')),
  };
}

const FREE = ['hello', 'oops', 'bringItOn', 'haha', 'gg', 'niceMove'];

test('nowy gracz: nic kupionego, szóstka darmowych emotek po jednej z kategorii, zwykła kratka, kreskowanie i zeszyt', () => {
  assert.deepEqual(DEFAULT_EMOTES, FREE);
  assert.deepEqual(fake().get(), { owned: [], emotes: FREE, board: 'grid', pen: 'hatch', theme: 'notebook' });
});

test('wybór darmowych emotek zapisuje się, a zapis widzi tylko serwer', () => {
  const f = fake();
  const mine = [...FREE.slice(0, 5), 'fast'];
  assert.deepEqual(f.update({ emotes: mine }).emotes, mine);
  assert.deepEqual(f.get().emotes, mine);
  const row = f.storage['cosmetics/loadout/a'];
  assert.equal(row.permissionRead, 0);
  assert.equal(row.permissionWrite, 0);
});

test('płatnej emotki i planszy bez posiadania nie da się włączyć; odmowa niczego nie zapisuje', () => {
  const f = fake();
  assert.deepEqual(f.update({ emotes: ['wave', ...FREE.slice(1)] }), { error: 'not_owned' });
  assert.deepEqual(f.update({ board: 'lined' }), { error: 'not_owned' });
  assert.deepEqual(f.update({ emotes: [...FREE.slice(0, 5), 'fast'], board: 'lined' }), { error: 'not_owned' });
  assert.deepEqual(f.storage, {});
});

test('posiadane płatne rzeczy można włączyć, a zmiana jednej nie rusza drugiej', () => {
  const f = fake();
  f.own('emote:wave', 'board:lined');
  const mine = ['wave', ...FREE.slice(1)];
  f.update({ emotes: mine });
  assert.deepEqual(f.update({ board: 'lined' }), { owned: ['emote:wave', 'board:lined'], emotes: mine, board: 'lined', pen: 'hatch', theme: 'notebook' });
});

test('rzecz cofnięta po zwrocie zakupu wraca do darmowej', () => {
  const f = fake();
  f.own('emote:wave', 'board:lined');
  f.update({ emotes: ['wave', ...FREE.slice(1)], board: 'lined' });
  f.own();
  assert.deepEqual(f.get(), { owned: [], emotes: FREE, board: 'grid', pen: 'hatch', theme: 'notebook' });
});

test('każda płatna plansza, każdy płatny styl i motyw: bez zakupu odmowa, po zakupie działa', () => {
  const paid = {
    board: ['lined', 'millimeter', 'cardboard', 'cream', 'mint', 'sky', 'lavender', 'bristolWhite', 'bristolPink'],
    pen: ['splat', 'highlighter', 'crayon', 'dots', 'crosses', 'spiral'],
    theme: ['chalkboard', 'wood', 'brick'],
  };
  for (const kind of ['board', 'pen', 'theme'] as const) {
    for (const name of paid[kind]) {
      const f = fake();
      assert.deepEqual(f.update({ [kind]: name }), { error: 'not_owned' }, name);
      assert.deepEqual(f.storage, {}, name);
      f.own(`${kind}:${name}`);
      assert.equal(f.update({ [kind]: name })[kind], name);
    }
  }
});

test('styl rysowania: płatny tylko po zakupie, po zwrocie wraca kreskowanie', () => {
  const f = fake();
  assert.deepEqual(f.update({ pen: 'splat' }), { error: 'not_owned' });
  assert.deepEqual(f.update({ board: 'grid', pen: 'splat' }), { error: 'not_owned' });
  assert.deepEqual(f.storage, {});
  f.own('pen:splat', 'board:mint');
  assert.equal(f.update({ pen: 'splat' }).pen, 'splat');
  assert.deepEqual(f.update({ board: 'mint' }), { owned: ['pen:splat', 'board:mint'], emotes: FREE, board: 'mint', pen: 'splat', theme: 'notebook' });
  f.own();
  assert.equal(f.get().pen, 'hatch');
  assert.equal(f.update({ pen: 'hatch' }).pen, 'hatch');
});

test('motyw: płatny tylko po zakupie, po zwrocie wraca zeszyt, a rywal go nie dostaje', () => {
  const f = fake();
  assert.deepEqual(f.update({ pen: 'hatch', theme: 'chalkboard' }), { error: 'not_owned' });
  assert.deepEqual(f.storage, {});
  f.own('theme:chalkboard', 'board:mint');
  assert.equal(f.update({ theme: 'chalkboard' }).theme, 'chalkboard');
  // Kartka wybrana przy innym motywie zostaje zapamiętana, a stary klient bez pola theme go nie kasuje.
  assert.equal(f.update({ board: 'mint' }).theme, 'chalkboard');
  assert.equal(f.get().board, 'mint');
  assert.deepEqual(Object.keys(readMatchLook(f.nk, 'a')).sort(), ['avatar', 'emotes', 'pen']);
  f.own();
  assert.equal(f.get().theme, 'notebook');
  assert.equal(f.update({ theme: 'notebook' }).theme, 'notebook');
});

test('złe dane: błąd invalid, bez zapisu', () => {
  const f = fake();
  const bad: unknown[] = [
    null, 5, [], {}, { owned: ['board:lined'] },
    { emotes: 'hello' }, { emotes: FREE.slice(1) }, { emotes: [...FREE, 'fast'] },
    { emotes: ['oops', 'hello', ...FREE.slice(2)] }, // zła kategoria na miejscu
    { emotes: ['hello', 'hello', ...FREE.slice(2)] },
    { emotes: ['nope', ...FREE.slice(1)] }, { emotes: ['toString', ...FREE.slice(1)] }, { emotes: [1, ...FREE.slice(1)] },
    { board: 'nope' }, { board: 'constructor' }, { board: 3 }, { board: null },
    { pen: 'nope' }, { pen: 'constructor' }, { pen: 3 }, { pen: null }, { pen: ['hatch'] },
    { theme: 'nope' }, { theme: 'constructor' }, { theme: 3 }, { theme: null }, { theme: ['notebook'] },
  ];
  for (const b of bad) assert.deepEqual(f.update(b), { error: 'invalid' }, JSON.stringify(b));
  assert.deepEqual(JSON.parse(rpcUpdateCosmetics(f.ctx('a'), f.log, f.nk, '{')), { error: 'invalid' });
  assert.deepEqual(f.storage, {});
});

test('awatar: darmowe są 4, płatny tylko po zakupie', () => {
  const f = fake();
  for (const free of [0, 1, 2, 3]) assert.equal(f.avatar(free).avatar, free);
  for (const paid of [4, 7, 8, 17]) assert.deepEqual(f.avatar(paid), { error: 'not_owned' }, String(paid));
  assert.deepEqual(f.avatar(18), { error: 'invalid' });
  assert.equal(f.profile().avatar, 3);
  f.own('avatar:9');
  assert.equal(f.avatar(9).avatar, 9);
});

test('awatar, który nigdy nie był darmowy, nie staje się własnością przez samo używanie', () => {
  const f = fake('avatar:9');
  assert.deepEqual(f.get().owned, []);
  f.avatar(0);
  assert.deepEqual(f.avatar(9), { error: 'not_owned' });
});

test('kto używał dawnego darmowego awatara, zachowuje go także po zmianie na inny', () => {
  const f = fake('avatar:4');
  assert.deepEqual(f.get().owned, ['avatar:4']);
  assert.equal(f.avatar(0).avatar, 0);
  assert.deepEqual(f.get().owned, ['avatar:4']);
  assert.deepEqual(f.avatar(5), { error: 'not_owned' }, 'tylko ten jeden');
  assert.equal(f.avatar(4).avatar, 4);
});

test('RPC bez zalogowanego gracza są odrzucane', () => {
  const f = fake();
  for (const rpc of [rpcGetCosmetics, rpcUpdateCosmetics]) assert.throws(() => rpc(f.ctx(undefined), f.log, f.nk, '{}'));
});
