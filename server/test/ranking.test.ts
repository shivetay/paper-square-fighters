import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  awardRankedPoints,
  createLeaderboards,
  LEADERBOARDS,
  matchKind,
  pairKey,
  PAIR_LIMIT,
  PAIR_WINDOW_MS,
  pairAllows,
  parseMode,
  pointsFor,
  RankedPlayer,
  RESET_SCHEDULE,
} from '../src/ranking';

const HOUR = 60 * 60 * 1000;

test('tryb: znane przechodzą, nieznany i zły typ to Moment', () => {
  assert.deepEqual(['moment', 'frenzy', 'combo'].map(parseMode), ['moment', 'frenzy', 'combo']);
  for (const bad of ['Combo', '', undefined, null, 1, ['combo'], 'toString']) assert.equal(parseMode(bad), 'moment');
});

test('punkty: wygrana 3, remis 1, przegrana 0 (ADR 0011)', () => {
  assert.equal(pointsFor('a', 'a'), 3);
  assert.equal(pointsFor('a', 'b'), 0);
  assert.equal(pointsFor('a', null), 1, 'winner null to remis');
});

test('rodzaj meczu: punkty tylko z matchmakera, nie z botem i nie w wyzwaniu', () => {
  assert.equal(matchKind(false, false), 'ranked');
  assert.equal(matchKind(true, false), 'challenge');
  assert.equal(matchKind(true, true), 'bot');
  assert.equal(matchKind(false, true), 'bot', 'bot wygrywa z flagą publiczności');
});

test('klucz pary nie zależy od kolejności graczy', () => {
  assert.equal(pairKey('b', 'a'), pairKey('a', 'b'));
  assert.notEqual(pairKey('a', 'b'), pairKey('a', 'c'));
});

test('limit pary: 3 punktowane mecze w kroczącym oknie 24 h', () => {
  const now = 100 * HOUR;
  assert.equal(PAIR_LIMIT, 3);
  assert.equal(PAIR_WINDOW_MS, 24 * HOUR);
  assert.equal(pairAllows([], now), true);
  assert.equal(pairAllows([now - HOUR, now - 2 * HOUR], now), true);
  assert.equal(pairAllows([now - HOUR, now - 2 * HOUR, now - 3 * HOUR], now), false);
  // Mecz sprzed dokładnie 24 h wypada z okna.
  assert.equal(pairAllows([now - 24 * HOUR, now - 2 * HOUR, now - 3 * HOUR], now), true);
  assert.equal(pairAllows([now - 23 * HOUR, now - 2 * HOUR, now - 3 * HOUR], now), false);
});

// ---------- Zapis do Nakamy (atrapa w pamięci) ----------

interface Rec {
  score: number;
  subscore: number;
  username: string;
}

/** [gone]: usunięte konta. [goneOnWrite]: konto znika w chwili pierwszego zapisu rekordu (wyścig z usuwaniem). */
function fakeNk(opts: { failWrite?: boolean; gone?: string[]; goneOnWrite?: string } = {}) {
  const gone = new Set(opts.gone);
  const boards: { [id: string]: { [owner: string]: Rec } } = {};
  const storage: { [k: string]: { value: any; version: string; permissionRead?: number; permissionWrite?: number } } = {};
  let v = 0;
  const writes: string[] = [];
  const nk = {
    usersGetId: (ids: string[]) => ids.filter((id) => !gone.has(id)).map((userId) => ({ userId })),
    leaderboardRecordDelete(id: string, owner: string) {
      delete boards[id]?.[owner];
    },
    sqlExec(_query: string, [collection, owner, like]: string[]) {
      const id = like.replace(/%/g, '');
      for (const k of Object.keys(storage)) {
        if (k.startsWith(`${collection}/`) && k.endsWith(`/${owner}`) && k.includes(id)) delete storage[k];
      }
    },
    leaderboardRecordWrite(id: string, owner: string, username: string, score: number, subscore: number) {
      if (opts.goneOnWrite) gone.add(opts.goneOnWrite);
      if (opts.failWrite) throw new Error('db down');
      writes.push(`${id}:${owner}:${score}:${subscore}`);
      const b = (boards[id] ??= {});
      const r = (b[owner] ??= { score: 0, subscore: 0, username });
      r.score += score;
      r.subscore += subscore;
      r.username = username;
      return { ownerId: owner, score: r.score, subscore: r.subscore, username: r.username };
    },
    leaderboardRecordsList(id: string, owners: string[]) {
      const b = boards[id] ?? {};
      return { records: [], ownerRecords: owners.filter((o) => b[o]).map((o) => ({ ownerId: o, score: b[o].score })) };
    },
    storageRead(keys: { collection: string; key: string; userId: string }[]) {
      return keys
        .map((k) => storage[`${k.collection}/${k.key}/${k.userId}`] && { ...k, ...storage[`${k.collection}/${k.key}/${k.userId}`] })
        .filter(Boolean);
    },
    storageWrite(reqs: any[]) {
      for (const r of reqs) {
        const id = `${r.collection}/${r.key}/${r.userId ?? SYSTEM}`;
        const cur = storage[id];
        if (r.version === '*' && cur) throw new Error('version conflict');
        if (r.version && r.version !== '*' && cur?.version !== r.version) throw new Error('version conflict');
        storage[id] = { value: r.value, version: String(++v), permissionRead: r.permissionRead, permissionWrite: r.permissionWrite };
      }
      return [];
    },
  } as unknown as nkruntime.Nakama;
  return { nk, boards, storage, writes };
}
const SYSTEM = '00000000-0000-0000-0000-000000000000';

function fakeLog() {
  const lines: string[] = [];
  const add = (m: string) => lines.push(m);
  return { lines, log: { warn: add, error: add, info: add, debug: add } as unknown as nkruntime.Logger };
}

const players = (flagA = false, flagB = false): RankedPlayer[] => [
  { userId: 'u-a', username: 'anna', flagged: flagA },
  { userId: 'u-b', username: 'bartek', flagged: flagB },
];

test('wygrana zapisuje 3 punkty i 1 wygraną zwycięzcy, przegrany bez zapisu ma 0', () => {
  const f = fakeNk();
  const { log } = fakeLog();
  const pts = awardRankedPoints(f.nk, log, 'm1', 'moment', players(), 'u-a', 1000);
  assert.deepEqual(pts, { 'u-a': { gained: 3, total: 3 }, 'u-b': { gained: 0, total: 0 } });
  assert.deepEqual(f.writes, [`${LEADERBOARDS.moment}:u-a:3:1`]);
  assert.equal(f.boards.moment_points['u-a'].username, 'anna', 'nazwa konta w rekordzie');
});

test('remis daje po 1 punkcie obu, bez wygranej w subscore', () => {
  const f = fakeNk();
  const pts = awardRankedPoints(f.nk, fakeLog().log, 'm1', 'frenzy', players(), null, 1000);
  assert.deepEqual(pts, { 'u-a': { gained: 1, total: 1 }, 'u-b': { gained: 1, total: 1 } });
  assert.deepEqual(f.writes.sort(), ['frenzy_points:u-a:1:0', 'frenzy_points:u-b:1:0']);
});

test('punkty się sumują, a total to wynik po zapisie', () => {
  const f = fakeNk();
  const { log } = fakeLog();
  awardRankedPoints(f.nk, log, 'm1', 'moment', players(), 'u-a', 1000);
  const pts = awardRankedPoints(f.nk, log, 'm2', 'moment', players(), 'u-b', 2000);
  assert.deepEqual(pts, { 'u-a': { gained: 0, total: 3 }, 'u-b': { gained: 3, total: 3 } });
  assert.equal(f.boards.moment_points['u-a'].subscore, 1);
});

test('tryby mają osobne tablice', () => {
  const f = fakeNk();
  const { log } = fakeLog();
  awardRankedPoints(f.nk, log, 'm1', 'moment', players(), 'u-a', 1000);
  const pts = awardRankedPoints(f.nk, log, 'm2', 'frenzy', players(), 'u-a', 2000);
  assert.equal(pts!['u-a'].total, 3);
  assert.equal(f.boards.moment_points['u-a'].score, 3);
  assert.equal(f.boards.frenzy_points['u-a'].score, 3);
  assert.equal(awardRankedPoints(f.nk, log, 'm3', 'combo', players(), 'u-a', 3000)!['u-a'].total, 3);
  assert.equal(f.boards.combo_points['u-a'].score, 3);
});

test('czwarty mecz pary w ciągu doby gra się bez punktów, po dobie punkty wracają', () => {
  const f = fakeNk();
  const { log } = fakeLog();
  const t0 = 10 * HOUR;
  for (let i = 0; i < 3; i++) awardRankedPoints(f.nk, log, `m${i}`, 'moment', players(), 'u-a', t0 + i * HOUR);
  const fourth = awardRankedPoints(f.nk, log, 'm4', 'moment', players(), 'u-a', t0 + 3 * HOUR);
  assert.deepEqual(fourth, {
    'u-a': { gained: 0, total: 9, blocked: 'pair_limit' },
    'u-b': { gained: 0, total: 0, blocked: 'pair_limit' },
  });
  // Limit liczy się osobno dla każdej tablicy: Szał tej samej pary ma własny licznik.
  const frenzy = awardRankedPoints(f.nk, log, 'm5', 'frenzy', players(), 'u-a', t0 + 3 * HOUR);
  assert.equal(frenzy!['u-a'].gained, 3);
  const later = awardRankedPoints(f.nk, log, 'm6', 'moment', players(), 'u-a', t0 + 24 * HOUR + 1);
  assert.equal(later!['u-a'].gained, 3, 'pierwszy mecz wypadł z okna');
});

test('historia par jest tylko serwerowa: bez odczytu i zapisu dla klienta', () => {
  const f = fakeNk();
  awardRankedPoints(f.nk, fakeLog().log, 'm1', 'moment', players(), 'u-a', 1000);
  const objs = Object.values(f.storage);
  assert.equal(objs.length, 1);
  assert.equal(objs[0].permissionRead, 0);
  assert.equal(objs[0].permissionWrite, 0);
});

test('flaga autoklikera u któregokolwiek gracza: zero punktów dla obu i log bez danych gracza', () => {
  const f = fakeNk();
  const { log, lines } = fakeLog();
  const pts = awardRankedPoints(f.nk, log, 'mecz-7', 'frenzy', players(false, true), 'u-a', 1000);
  assert.deepEqual(pts, {
    'u-a': { gained: 0, total: 0, blocked: 'flagged' },
    'u-b': { gained: 0, total: 0, blocked: 'flagged' },
  });
  assert.deepEqual(f.writes, []);
  assert.equal(lines.length, 1);
  assert.match(lines[0], /mecz-7/);
  assert.doesNotMatch(lines[0], /u-a|u-b|anna|bartek/);
});

test('mecz bez punktów (flaga) nie zużywa limitu pary', () => {
  const f = fakeNk();
  const { log } = fakeLog();
  awardRankedPoints(f.nk, log, 'm0', 'frenzy', players(true), 'u-a', 1000);
  for (let i = 1; i <= 3; i++) {
    assert.equal(awardRankedPoints(f.nk, log, `m${i}`, 'frenzy', players(), 'u-a', 1000 + i)!['u-a'].gained, 3);
  }
});

test('błąd zapisu nie rzuca wyjątku: brak punktów w wyniku i log bez danych gracza', () => {
  const f = fakeNk({ failWrite: true });
  const { log, lines } = fakeLog();
  assert.equal(awardRankedPoints(f.nk, log, 'm1', 'moment', players(), 'u-a', 1000), null);
  assert.equal(lines.length, 1);
  assert.doesNotMatch(lines[0], /u-a|u-b|anna|bartek/);
});

test('konto usunięte w trakcie meczu: bez rekordu i historii pary, rywal zachowuje swoje punkty', () => {
  const f = fakeNk({ gone: ['u-a'] });
  const lost = awardRankedPoints(f.nk, fakeLog().log, 'm1', 'moment', players(), 'u-b', 1000);
  assert.deepEqual(lost, { 'u-b': { gained: 3, total: 3 } });
  awardRankedPoints(f.nk, fakeLog().log, 'm2', 'moment', players(), 'u-a', 2000);
  awardRankedPoints(f.nk, fakeLog().log, 'm3', 'moment', players(), null, 3000);
  assert.deepEqual(Object.keys(f.boards.moment_points), ['u-b']);
  assert.deepEqual(f.storage, {});
});

test('konto usunięte między sprawdzeniem a zapisem punktów: zapis jest sprzątany, także po błędzie', () => {
  for (const failWrite of [false, true]) {
    const f = fakeNk({ goneOnWrite: 'u-a', failWrite });
    awardRankedPoints(f.nk, fakeLog().log, 'm1', 'moment', players(), 'u-a', 1000);
    assert.deepEqual(f.boards.moment_points ?? {}, {});
    assert.deepEqual(f.storage, {});
  }
});

test('tablice: authoritative, malejąco, sumowanie, zerowanie raz w roku i miejsca włączone', () => {
  const calls: unknown[][] = [];
  const nk = { leaderboardCreate: (...args: unknown[]) => calls.push(args) } as unknown as nkruntime.Nakama;
  createLeaderboards(nk, fakeLog().log);
  assert.deepEqual(calls, [
    [LEADERBOARDS.moment, true, 'descending', 'increment', RESET_SCHEDULE, null, true],
    [LEADERBOARDS.frenzy, true, 'descending', 'increment', RESET_SCHEDULE, null, true],
    ['combo_points', true, 'descending', 'increment', RESET_SCHEDULE, null, true],
  ]);
});

test('błąd tworzenia jednej tablicy nie blokuje pozostałych', () => {
  const made: string[] = [];
  const nk = {
    leaderboardCreate: (id: string) => {
      if (id === LEADERBOARDS.moment) throw new Error('boom');
      made.push(id);
    },
  } as unknown as nkruntime.Nakama;
  const { log, lines } = fakeLog();
  createLeaderboards(nk, log);
  assert.deepEqual(made, [LEADERBOARDS.frenzy, 'combo_points']);
  assert.equal(lines.length, 1);
});
