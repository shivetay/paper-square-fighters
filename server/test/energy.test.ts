import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  beforeMatchmakerAdd,
  chargeMatch,
  ENERGY_COLLECTION,
  readEnergy,
  rpcGetEnergy,
} from '../src/energy';

const MIN = 60 * 1000;
const T0 = 1_800_000_000_000;

/** Storage z wersjami i zapisem wszystko albo nic, jak w Nakamie. */
function fakeNk(hooks: { beforeWrite?: () => void } = {}) {
  const storage: { [k: string]: any } = {};
  let version = 0;
  const writes: any[][] = [];
  const nk = {
    storageRead: (keys: any[]) => keys.map((k) => storage[k.userId]).filter(Boolean),
    storageWrite: (rows: any[]) => {
      hooks.beforeWrite?.();
      for (const r of rows) {
        const old = storage[r.userId];
        if (r.version === '*' ? old : old?.version !== r.version) throw new Error('version conflict');
      }
      for (const r of rows) storage[r.userId] = { ...r, version: String(++version) };
      writes.push(rows);
    },
  } as unknown as nkruntime.Nakama;
  const set = (userId: string, value: number, at: number) =>
    (storage[userId] = { userId, value: { value, at }, version: String(++version) });
  return { nk, storage, writes, set };
}

const errors: string[] = [];
const log = { error: (m: string) => errors.push(m) } as unknown as nkruntime.Logger;
const on = (userId = 'a') => ({ userId, env: { ENERGY: 'on' } }) as unknown as nkruntime.Context;
const off = { userId: 'a', env: {} } as unknown as nkruntime.Context;

test('nowy gracz ma pełne 25 i nic się nie odnawia', () => {
  assert.deepEqual(readEnergy(fakeNk().nk, 'a', T0), { energy: 25, max: 25, nextInMs: 0 });
});

test('mecz kosztuje 1 energię obu graczy, a pierwsza wraca po 20 minutach', () => {
  const f = fakeNk();
  assert.deepEqual(chargeMatch(f.nk, log, ['a', 'b'], T0), []);
  assert.deepEqual(readEnergy(f.nk, 'a', T0), { energy: 24, max: 25, nextInMs: 20 * MIN });
  assert.equal(readEnergy(f.nk, 'b', T0).energy, 24);
  assert.deepEqual(readEnergy(f.nk, 'a', T0 + 20 * MIN - 1), { energy: 24, max: 25, nextInMs: 1 });
  assert.deepEqual(readEnergy(f.nk, 'a', T0 + 20 * MIN), { energy: 25, max: 25, nextInMs: 0 });
});

test('kolejny mecz nie cofa odliczania do następnej energii', () => {
  const f = fakeNk();
  chargeMatch(f.nk, log, ['a'], T0);
  chargeMatch(f.nk, log, ['a'], T0 + 15 * MIN);
  assert.deepEqual(readEnergy(f.nk, 'a', T0 + 15 * MIN), { energy: 23, max: 25, nextInMs: 5 * MIN });
  assert.deepEqual(readEnergy(f.nk, 'a', T0 + 20 * MIN), { energy: 24, max: 25, nextInMs: 20 * MIN });
});

test('od zera do pełna mija 8 h 20 min i odnawianie staje na 25', () => {
  const f = fakeNk();
  f.set('a', 0, T0);
  assert.equal(readEnergy(f.nk, 'a', T0 + 499 * MIN).energy, 24);
  assert.equal(readEnergy(f.nk, 'a', T0 + 500 * MIN).energy, 25);
  assert.equal(readEnergy(f.nk, 'a', T0 + 9000 * MIN).energy, 25);
});

test('zegar cofnięty na serwerze nie zabiera energii', () => {
  const f = fakeNk();
  f.set('a', 3, T0);
  assert.deepEqual(readEnergy(f.nk, 'a', T0 - 5 * MIN), { energy: 3, max: 25, nextInMs: 20 * MIN });
});

test('brak energii u jednego: nikt nie płaci, a wynik wskazuje, komu brakuje', () => {
  const f = fakeNk();
  f.set('a', 0, T0);
  assert.deepEqual(chargeMatch(f.nk, log, ['a', 'b'], T0), ['a']);
  assert.equal(f.writes.length, 0);
  assert.equal(readEnergy(f.nk, 'b', T0).energy, 25);
});

test('zapis tylko dla serwera, w jednej transakcji dla obu graczy', () => {
  const f = fakeNk();
  chargeMatch(f.nk, log, ['a', 'b'], T0);
  assert.equal(f.writes.length, 1);
  for (const r of f.writes[0]) {
    assert.deepEqual([r.collection, r.permissionRead, r.permissionWrite], [ENERGY_COLLECTION, 0, 0]);
  }
});

test('równoległy mecz tego samego gracza: konflikt wersji ponawia odczyt i oba mecze są zapłacone', () => {
  let raced = false;
  const f: ReturnType<typeof fakeNk> = fakeNk({
    beforeWrite: () => {
      if (raced) return;
      raced = true;
      f.set('a', 1, T0);
    },
  });
  assert.deepEqual(chargeMatch(f.nk, log, ['a'], T0), []);
  assert.equal(readEnergy(f.nk, 'a', T0).energy, 0);
});

test('awaria zapisu nie psuje meczu: gra bez opłaty, w logu bez danych gracza', () => {
  errors.length = 0;
  const f = fakeNk({ beforeWrite: () => { throw new Error('baza'); } });
  assert.deepEqual(chargeMatch(f.nk, log, ['gracz-a', 'gracz-b'], T0), []);
  assert.equal(errors.length, 1);
  assert.doesNotMatch(errors[0], /gracz-/);
});

test('kolejka: bez energii serwer odmawia, z energią albo bez limitu przepuszcza', () => {
  const f = fakeNk();
  const envelope = { matchmakerAdd: {} } as unknown as nkruntime.EnvelopeMatchmakerAdd;
  assert.equal(beforeMatchmakerAdd(on(), log, f.nk, envelope), envelope);
  f.set('a', 0, Date.now());
  assert.throws(() => beforeMatchmakerAdd(on(), log, f.nk, envelope), /no_energy/);
  assert.equal(beforeMatchmakerAdd(off, log, f.nk, envelope), envelope);
});

test('get_energy: stan z sesji gracza, a przy wyłączonym limicie tylko enabled: false', () => {
  const f = fakeNk();
  f.set('a', 7, Date.now());
  f.set('b', 1, Date.now());
  const res = JSON.parse(rpcGetEnergy(on(), log, f.nk, '{"userId":"b","energy":99}'));
  assert.equal(res.enabled, true);
  assert.equal(res.energy, 7);
  assert.deepEqual(JSON.parse(rpcGetEnergy(off, log, f.nk, '')), { enabled: false });
  assert.throws(() => rpcGetEnergy({ env: {} } as unknown as nkruntime.Context, log, f.nk, ''));
});
