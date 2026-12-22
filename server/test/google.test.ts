import { test } from 'node:test';
import assert from 'node:assert/strict';
import { rpcLinkGoogle, rpcSwitchToGoogle } from '../src/google';

const TOKEN = 'a.b.c'; // konto Google „g-1”
const OTHER = 'd.e.f'; // konto Google „g-2”
const GOOGLE: { [token: string]: string } = { [TOKEN]: 'g-1', [OTHER]: 'g-2' };

interface FakeAccount {
  userId: string;
  username: string;
  displayName: string;
  avatarUrl: string;
  googleId: string;
  devices: string[];
}

const account = (userId: string, nick: string, more: Partial<FakeAccount> = {}): FakeAccount =>
  ({ userId, username: nick.toLowerCase(), displayName: nick, avatarUrl: 'avatar:2', googleId: '', devices: [`dev-${userId}`], ...more });

/** Nakama w pamięci: zachowanie Google odtworzone z core_link.go i core_authenticate.go (3.43.1). */
function fake(accounts: FakeAccount[], env: { [k: string]: string } = { GOOGLE_LOGIN: 'on' }) {
  const imported: boolean[] = [];
  let checks = 0;
  const get = (id: string) => {
    const a = accounts.find((x) => x.userId === id);
    if (!a) throw new Error('GoError: account not found');
    return a;
  };
  const googleId = (token: string) => {
    checks++;
    if (!GOOGLE[token]) throw new Error('GoError: rpc error: code = Unauthenticated desc = Could not authenticate Google profile.');
    return GOOGLE[token];
  };
  const fill = (a: FakeAccount) => {
    a.displayName = a.displayName || 'Jan Kowalski';
    a.avatarUrl = a.avatarUrl || 'https://google/photo';
  };
  const nk = {
    authenticateGoogle(token: string, _u: unknown, create: boolean, importEmail: boolean) {
      assert.equal(create, false, 'logowanie nie zakłada kont');
      imported.push(importEmail);
      const id = googleId(token);
      const a = accounts.find((x) => x.googleId === id);
      if (!a) throw new Error('GoError: error authenticating: rpc error: code = NotFound desc = User account not found.');
      fill(a);
      return { userId: a.userId, username: a.username, created: false };
    },
    linkGoogle(id: string, token: string, importEmail: boolean) {
      imported.push(importEmail);
      const g = googleId(token);
      get(id).googleId = g;
      fill(get(id));
    },
    linkDevice(id: string, device: string) {
      assert.ok(accounts.every((a) => !a.devices.includes(device)), 'urządzenie jest jeszcze zajęte');
      get(id).devices.push(device);
    },
    accountGetId: (id: string) => ({ user: { ...get(id) }, devices: get(id).devices.map((d) => ({ id: d })) }),
    accountUpdateId(id: string, _u: unknown, displayName: string | null, _t: unknown, _l: unknown, _g: unknown, avatarUrl: string | null) {
      if (displayName != null) get(id).displayName = displayName;
      if (avatarUrl != null) get(id).avatarUrl = avatarUrl;
    },
    userGroupsList: () => ({}), // bez grup
    accountDeleteId: (id: string) => accounts.splice(accounts.indexOf(get(id)), 1),
    usersGetId: (ids: string[]) => accounts.filter((a) => ids.includes(a.userId)).map((a) => ({ ...a })),
    storageRead: () => [],
    sqlExec: () => ({}),
    leaderboardRecordDelete: () => undefined,
  } as unknown as nkruntime.Nakama;
  const lines: string[] = [];
  const add = (m: string) => lines.push(m);
  const log = { info: add, warn: add, error: add, debug: add } as unknown as nkruntime.Logger;
  const call = (rpc: typeof rpcLinkGoogle, userId: string | undefined, body: unknown) =>
    JSON.parse(rpc({ userId, env } as unknown as nkruntime.Context, log, nk, typeof body === 'string' ? body : JSON.stringify(body)));
  return {
    accounts, imported, lines,
    checks: () => checks,
    link: (id: string | undefined, body: unknown = { token: TOKEN }) => call(rpcLinkGoogle, id, body),
    switchTo: (id: string | undefined, body: unknown = { token: TOKEN }) => call(rpcSwitchToGoogle, id, body),
  };
}

test('powiązanie: profil bez zmian, e-mail się nie importuje', () => {
  const f = fake([account('a', 'Anna')]);
  assert.deepEqual(f.link('a'), { nick: 'Anna', avatar: 2, nextNickAt: 0, google: true });
  assert.equal(f.accounts[0].googleId, 'g-1');
  assert.ok(f.imported.length > 0 && f.imported.every((v) => v === false));
});

test('imię i zdjęcie z Google nie trafiają do profilu, nawet gdy pola są puste', () => {
  const f = fake([account('a', 'anna', { displayName: '', avatarUrl: '' }), account('b', 'Bartek')]);
  assert.deepEqual(f.link('a'), { nick: 'anna', avatar: null, nextNickAt: 0, google: true });
  f.link('b'); // logowanie na zapisane konto też uzupełnia puste pola
  assert.ok(!/google|Kowalski/.test(f.accounts[0].avatarUrl + f.accounts[0].displayName));
});

test('ponowne powiązanie tego samego konta nic nie zmienia, a drugiego konta Google nie da się dopiąć', () => {
  const f = fake([account('a', 'Anna')]);
  f.link('a');
  assert.equal(f.link('a').google, true);
  assert.deepEqual(f.link('a', { token: OTHER }), { error: 'already_linked' });
  assert.equal(f.accounts[0].googleId, 'g-1');
});

test('konto Google z innym profilem: odmowa z nickiem, nic nie jest zmieniane', () => {
  const f = fake([account('a', 'Anna', { googleId: 'g-1' }), account('b', 'Bartek')]);
  const before = JSON.stringify(f.accounts);
  assert.deepEqual(f.link('b'), { error: 'in_use', nick: 'Anna' });
  assert.equal(JSON.stringify(f.accounts), before);
});

test('przełączenie: urządzenie przechodzi na zapisany profil, dotychczasowy znika', () => {
  const f = fake([account('a', 'Anna', { googleId: 'g-1' }), account('b', 'Bartek')]);
  assert.equal(f.switchTo('b').nick, 'Anna');
  assert.deepEqual(f.accounts.map((a) => a.userId), ['a']);
  assert.deepEqual(f.accounts[0].devices, ['dev-a', 'dev-b'], 'stary telefon działa dalej');
  assert.ok(f.lines.every((l) => !/Anna|Bartek|dev-|g-1/.test(l)));
});

test('przełączenie nigdy nie usuwa profilu powiązanego z Google ani gdy nie ma na co przełączyć', () => {
  const linked = fake([account('a', 'Anna', { googleId: 'g-1' }), account('b', 'Bartek', { googleId: 'g-2' })]);
  assert.deepEqual(linked.switchTo('b'), { error: 'already_linked' });
  assert.equal(linked.accounts.length, 2);
  const none = fake([account('b', 'Bartek')]);
  assert.deepEqual(none.switchTo('b'), { error: 'not_found' });
  assert.equal(none.accounts.length, 1);
  const same = fake([account('a', 'Anna', { googleId: 'g-1' })]);
  assert.equal(same.switchTo('a').nick, 'Anna');
  assert.equal(same.accounts.length, 1);
});

test('zły token: odmowa, a śmieci i kody autoryzacji nie docierają do Nakamy', () => {
  for (const rpc of ['link', 'switchTo'] as const) {
    const f = fake([account('a', 'Anna')]);
    for (const bad of ['{', 'null', {}, { token: 5 }, { token: '' }, { token: '4/0AdQt8qh' }, { token: `a.b.${'c'.repeat(5000)}` }]) {
      assert.deepEqual(f[rpc]('a', bad), { error: 'token' }, JSON.stringify(bad).slice(0, 40));
    }
    assert.equal(f.checks(), 0);
    assert.deepEqual(f[rpc]('a', { token: 'zly.podpis.x' }), { error: 'token' });
    assert.equal(f.accounts.length, 1);
  }
});

test('serwer bez skonfigurowanych identyfikatorów klienta odmawia, zanim sprawdzi token', () => {
  const f = fake([account('a', 'Anna')], {});
  assert.deepEqual(f.link('a'), { error: 'unavailable' });
  assert.deepEqual(f.switchTo('a'), { error: 'unavailable' });
  assert.equal(f.checks(), 0);
});

test('bez zalogowanego gracza (klucz HTTP) wyjątek', () => {
  const f = fake([account('a', 'Anna')]);
  assert.throws(() => f.link(undefined));
  assert.throws(() => f.switchTo(undefined));
});
