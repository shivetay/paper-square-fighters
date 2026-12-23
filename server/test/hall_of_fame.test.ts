import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  archiveMissedYear,
  archiveYear,
  HALL_COLLECTION,
  HALL_PLACES,
  lastReset,
  onLeaderboardReset,
  rpcGetHallOfFame,
} from '../src/hall_of_fame';
import { LEADERBOARDS } from '../src/ranking';

const RESET_2026 = Date.UTC(2026, 11, 31, 23) / 1000;
const RESET_2027 = Date.UTC(2027, 11, 31, 23) / 1000;

/** [boards]: kolejność graczy pod `<tablica>@<czas zerowania>`. */
function fake(boards: { [k: string]: string[] }) {
  const gone = new Set<string>();
  let storage: any[] = [];
  const hooks = { failWrite: false };
  const lines: string[] = [];
  const nk = {
    leaderboardRecordsList: (id: string, _o: string[], limit: number, _c: unknown, expiry: number) => ({
      records: (boards[`${id}@${expiry}`] ?? []).filter((u) => !gone.has(u)).slice(0, limit)
        .map((ownerId, i) => ({ ownerId, score: 100 - i, subscore: 30 - i })),
    }),
    usersGetId: (ids: string[]) => ids.filter((id) => !gone.has(id))
      .map((userId) => ({ userId, username: userId, displayName: `Nick_${userId}` })),
    storageRead: (keys: any[]) => storage.filter((o) => keys.some((k) => k.collection === o.collection && k.key === o.key && k.userId === o.userId)),
    storageWrite(reqs: any[]) {
      if (hooks.failWrite) throw new Error('db down');
      for (const r of reqs) {
        const same = storage.some((o) => o.collection === r.collection && o.key === r.key && o.userId === r.userId);
        if (r.version === '*' && same) throw new Error('version conflict');
      }
      storage.push(...reqs);
    },
    // Strony po 2 wpisy, żeby test przeszedł przez kursor.
    storageList(_u: undefined, collection: string, _limit: number, cursor?: string) {
      const all = storage.filter((o) => o.collection === collection);
      const from = Number(cursor ?? 0);
      return { objects: all.slice(from, from + 2), cursor: from + 2 < all.length ? String(from + 2) : '' };
    },
  } as unknown as nkruntime.Nakama;
  const add = (m: string) => lines.push(m);
  const log = { info: add, error: add } as unknown as nkruntime.Logger;
  return {
    nk, log, lines, hooks,
    entries: () => storage.filter((o) => o.collection === HALL_COLLECTION),
    all: () => storage,
    /** Usunięcie konta: Nakama kasuje jego storage i rekordy tablic. */
    remove(id: string) {
      gone.add(id);
      storage = storage.filter((o) => o.userId !== id);
    },
    hall: (userId?: string) => JSON.parse(rpcGetHallOfFame({ userId } as nkruntime.Context, log, nk, '')),
  };
}

test('ostatnie zerowanie: 31.12 o 23:00 UTC, dokładnie od tej chwili', () => {
  assert.equal(lastReset(RESET_2026 * 1000), RESET_2026);
  assert.equal(lastReset(RESET_2026 * 1000 - 1), Date.UTC(2025, 11, 31, 23) / 1000);
  assert.equal(lastReset(Date.UTC(2027, 5, 1)), RESET_2026);
});

test('zerowanie zapisuje top 10 trybu, a lista pokazuje tylko nr 1 z aktualnym nickiem', () => {
  const ids = Array.from({ length: 12 }, (_, i) => `u${i}`);
  const f = fake({ [`${LEADERBOARDS.combo}@${RESET_2026}`]: ids });
  onLeaderboardReset({} as nkruntime.Context, f.log, f.nk, { id: LEADERBOARDS.combo } as nkruntime.Leaderboard, RESET_2026);
  assert.equal(f.entries().length, HALL_PLACES);
  assert.deepEqual(f.entries()[1].value, { mode: 'combo', year: 2026, place: 2, points: 99, wins: 29 });
  assert.deepEqual(f.hall('u0'), { moment: [], frenzy: [], combo: [{ year: 2026, nick: 'Nick_u0', mine: true }] });
  assert.equal(f.hall('u1').combo[0].mine, false);
});

test('obca tablica nic nie zapisuje', () => {
  const f = fake({ [`inna@${RESET_2026}`]: ['a'] });
  onLeaderboardReset({} as nkruntime.Context, f.log, f.nk, { id: 'inna' } as nkruntime.Leaderboard, RESET_2026);
  assert.deepEqual(f.all(), []);
});

test('lata od najnowszego, ten sam gracz może wygrać kilka razy, tryby osobno', () => {
  const f = fake({
    [`${LEADERBOARDS.moment}@${RESET_2026}`]: ['a', 'b'],
    [`${LEADERBOARDS.moment}@${RESET_2027}`]: ['a', 'b'],
    [`${LEADERBOARDS.frenzy}@${RESET_2027}`]: ['b'],
  });
  archiveYear(f.nk, f.log, 'moment', RESET_2026);
  archiveMissedYear(f.nk, f.log, RESET_2027 * 1000 + 5);
  const hall = f.hall('b');
  assert.deepEqual(hall.moment.map((c: any) => [c.year, c.nick]), [[2027, 'Nick_a'], [2026, 'Nick_a']]);
  assert.deepEqual(hall.frenzy, [{ year: 2027, nick: 'Nick_b', mine: true }]);
});

test('usunięte konto mistrza znika, a drugi gracz nie wchodzi na jego miejsce, także po restarcie', () => {
  const f = fake({ [`${LEADERBOARDS.moment}@${RESET_2026}`]: ['a', 'b'] });
  archiveMissedYear(f.nk, f.log, RESET_2026 * 1000);
  f.remove('a');
  archiveMissedYear(f.nk, f.log, RESET_2026 * 1000 + 1000);
  assert.deepEqual(f.hall('b').moment, []);
  assert.equal(f.entries().length, 1);
});

test('nieudany zapis nie rzuca wyjątku i nadrabia się przy starcie serwera', () => {
  const f = fake({ [`${LEADERBOARDS.moment}@${RESET_2026}`]: ['a'] });
  f.hooks.failWrite = true;
  archiveYear(f.nk, f.log, 'moment', RESET_2026);
  assert.deepEqual(f.all(), []);
  assert.doesNotMatch(f.lines.join(), /Nick_|\ba\b/);
  f.hooks.failWrite = false;
  archiveMissedYear(f.nk, f.log, RESET_2026 * 1000 + 1000);
  assert.equal(f.hall('a').moment.length, 1);
});

test('pusta tablica nie zamyka roku: wyniki odczytane później nadal się zapiszą', () => {
  const boards: { [k: string]: string[] } = {};
  const f = fake(boards);
  archiveYear(f.nk, f.log, 'moment', RESET_2026);
  assert.deepEqual(f.all(), []);
  boards[`${LEADERBOARDS.moment}@${RESET_2026}`] = ['a'];
  archiveYear(f.nk, f.log, 'moment', RESET_2026);
  assert.equal(f.hall('a').moment.length, 1);
});

test('wpisy są niewidoczne dla klienta, a lista wymaga zalogowania', () => {
  const f = fake({ [`${LEADERBOARDS.moment}@${RESET_2026}`]: ['a'] });
  archiveMissedYear(f.nk, f.log, RESET_2026 * 1000);
  assert.equal(f.all().length, 2, 'wpis i znacznik tylko dla Momentu');
  assert.ok(f.all().every((o) => o.permissionRead === 0 && o.permissionWrite === 0));
  assert.throws(() => f.hall(undefined));
});
