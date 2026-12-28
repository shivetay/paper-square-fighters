// Turniej w grupie (ADR 0015): drabinka, awans, remisy, nieobecni, punkty i sprzątanie danych.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { awardGroupPoints, groupStandings } from '../src/group_ranking';
import { rpcDeleteGroup, rpcGetGroup, rpcGroupTournament, rpcLeaveGroup } from '../src/groups';
import { firstRound, LOBBY_EXPIRES_MS, readTournaments, reportPair, PairResult } from '../src/tournament';

const GROUP = '11111111-1111-4111-8111-111111111111';

function fake(n: number) {
  let members = Array.from({ length: n }, (_, i) => `p${i}`);
  let clock = 0;
  const storage: { [k: string]: any } = {};
  const matches: { [id: string]: any } = {};
  const lines: string[] = [];
  const hooks: { beforeWrite?: () => void } = {};
  const key = (k: any) => `${k.collection}/${k.key}`;
  const nk = {
    uuidv4: () => `t-${++clock}`,
    groupsGetId: (ids: string[]) => (members.length && ids[0] === GROUP ? [{ id: GROUP, name: 'KOD', metadata: { name: 'G' } }] : []),
    groupUsersList: () => ({ groupUsers: members.map((userId, i) => ({ user: { userId, displayName: `N_${userId}` }, state: i ? 2 : 0 })) }),
    groupUsersPromote: () => undefined,
    groupUserLeave: (_g: string, id: string) => (members = members.filter((m) => m !== id)),
    groupDelete: () => (members = []),
    usersGetId: (ids: string[]) => ids.map((userId) => ({ userId })),
    sqlExec: () => undefined,
    storageRead: (keys: any[]) => keys.map((k) => storage[key(k)]).filter(Boolean),
    storageWrite([r]: any[]) {
      hooks.beforeWrite?.();
      const old = storage[key(r)];
      if (r.version === '*' ? old : old?.version !== r.version) throw new Error('version conflict');
      storage[key(r)] = { ...r, value: JSON.parse(JSON.stringify(r.value)), version: String(++clock) };
    },
    storageDelete: (keys: any[]) => keys.forEach((k) => delete storage[key(k)]),
    matchCreate(_n: string, params: any) {
      const id = `m-${++clock}`;
      matches[id] = params;
      return id;
    },
    matchGet: (id: string) => matches[id] ?? null,
  } as unknown as nkruntime.Nakama;
  const add = (m: string) => lines.push(m);
  const log = { warn: add, error: add } as unknown as nkruntime.Logger;
  const call = (rpc: typeof rpcGetGroup, userId: string, body: object = {}) =>
    JSON.parse(rpc({ userId } as nkruntime.Context, log, nk, JSON.stringify({ id: GROUP, ...body })));
  const act = (userId: string, action?: string, mode?: string) => call(rpcGroupTournament, userId, { action, mode });
  /** Poczekalnia ze wszystkimi i start. */
  const start = () => {
    act('p0', 'create', 'moment');
    for (let i = 1; i < n; i++) act(`p${i}`, 'join');
    return act('p0', 'start');
  };
  const state = () => readTournaments(nk, GROUP, Date.now());
  const open = () => state().current!.rounds.at(-1)!.filter((p) => p.end === null);
  const report = (matchId: string, result: Partial<PairResult>) => {
    reportPair(nk, log, GROUP, matchId, { winner: null, end: 'match', scores: null, gained: 0, ...result }, Date.now());
    delete matches[matchId];
  };
  /** Mecz pary jak w match.ts: punkty, potem wynik. */
  const win = (matchId: string, a: string, b: string, winner: string) => {
    const pts = awardGroupPoints(nk, log, matchId, GROUP, 'moment',
      [a, b].map((userId) => ({ userId, username: userId, flagged: false })), winner, Date.now());
    report(matchId, { winner, scores: { [a]: 10, [b]: 5 }, gained: pts?.[winner]?.gained ?? 0 });
  };
  const points = () => {
    const out: { [id: string]: number } = {};
    for (const s of groupStandings(nk, GROUP, 'moment', members, Date.now())) out[s.userId] = s.points;
    return out;
  };
  return { nk, storage, matches, lines, hooks, call, act, start, state, open, report, win, points };
}

test('pierwsza runda: od 3 do 10 graczy, każdy raz, w drugiej rundzie potęga dwójki', () => {
  for (let n = 3; n <= 10; n++) {
    const ids = Array.from({ length: n }, (_, i) => `p${i}`);
    const round = firstRound(ids, 7);
    assert.deepEqual(round.flatMap((p) => (p.b ? [p.a, p.b] : [p.a])).sort(), ids.slice().sort());
    assert.ok([2, 4, 8].includes(round.length), `${n}: ${round.length}`);
    assert.deepEqual(round, firstRound(ids, 7), 'ta sama drabinka z tego samego ziarna');
  }
  const ten = firstRound(Array.from({ length: 10 }, (_, i) => `p${i}`), 1);
  assert.equal(ten.filter((p) => p.b).length, 2, 'przy 10 graczach 4 gra rundę wstępną');
  assert.equal(ten.filter((p) => !p.b).length, 6);
});

test('poczekalnia: jeden turniej naraz, start tylko zakładającego i od 3 graczy', () => {
  const f = fake(4);
  assert.deepEqual(f.act('p0', 'join'), { error: 'no_tournament' });
  assert.deepEqual(f.act('p0', 'create', 'inny'), { error: 'invalid' });
  assert.deepEqual(f.act('p0', 'create', 'frenzy').current.players, ['p0']);
  assert.deepEqual(f.act('p1', 'create', 'moment'), { error: 'busy' });
  f.act('p1', 'join');
  assert.deepEqual(f.act('p1', 'join').current.players, ['p0', 'p1'], 'drugie wejście nic nie zmienia');
  assert.deepEqual(f.act('p0', 'start'), { error: 'too_few' });
  f.act('p2', 'join');
  assert.deepEqual(f.act('p1', 'start'), { error: 'not_creator' });
  assert.equal(f.act('p0', 'leave').current.creator, 'p1', 'poczekalnię przejmuje kolejny');
  f.act('p3', 'join');
  assert.equal(f.act('p1', 'start').current.rounds.length, 1);
  assert.deepEqual(f.act('p0', 'join'), { error: 'started' });
  assert.deepEqual(f.act('p1', 'leave'), { error: 'started' });
  assert.deepEqual(f.act('p1', 'cokolwiek'), { error: 'invalid' });
});

test('większa grupa: w turnieju nadal najwyżej 10 graczy, także gdy ostatnie miejsce zajmują dwaj naraz', () => {
  const f = fake(16);
  f.act('p0', 'create', 'moment');
  for (let i = 1; i < 9; i++) f.act(`p${i}`, 'join');
  f.hooks.beforeWrite = () => {
    f.hooks.beforeWrite = undefined;
    assert.equal(f.act('p9', 'join').current.players.length, 10);
  };
  assert.deepEqual(f.act('p10', 'join'), { error: 'full' });
  assert.equal(f.act('p9', 'join').current.players.length, 10, 'kto już jest, wraca bez odmowy');
  f.act('p3', 'leave');
  assert.deepEqual(Object.keys(f.act('p10', 'join').nicks).sort(), f.state().current!.players.slice().sort(),
    'nicki tylko graczy turnieju, nie całej grupy');
  assert.equal(f.act('p0', 'start').current.players.length, 10);
});

test('poczekalnia znika po ostatnim graczu i po 10 minutach', () => {
  const f = fake(3);
  f.act('p0', 'create', 'moment');
  assert.equal(f.act('p0', 'leave').current, null);
  f.act('p0', 'create', 'moment');
  const t = Date.now();
  assert.ok(readTournaments(f.nk, GROUP, t + LOBBY_EXPIRES_MS - 1000).current);
  assert.equal(readTournaments(f.nk, GROUP, t + LOBBY_EXPIRES_MS + 1000).current, null);
});

test('obcy nie widzi turnieju i nie wejdzie, a identyfikator meczu widzi tylko jego para', () => {
  const f = fake(4);
  f.start();
  assert.deepEqual(f.act('obcy'), { error: 'not_found' });
  assert.deepEqual(f.act('obcy', 'join'), { error: 'not_found' });
  const [p, q] = f.open();
  const seen = f.act(p.a).current.rounds[0];
  assert.equal(seen[0].matchId, p.matchId);
  assert.equal(seen[1].matchId, null);
  assert.deepEqual(JSON.parse(f.matches[q.matchId!].players), [q.a, q.b]);
  assert.equal(f.storage[`group_tournaments/${GROUP}`].permissionRead, 0);
});

test('pełny turniej 10 graczy: 4 rundy, 3 punkty za mecz i 3 za turniej, bez premii za wolny los', () => {
  const f = fake(10);
  f.start();
  const won: { [id: string]: number } = {};
  let rounds = 0;
  while (f.state().current) {
    rounds++;
    for (const p of f.open()) {
      won[p.a] = (won[p.a] ?? 0) + 1;
      f.win(p.matchId!, p.a, p.b!, p.a);
    }
  }
  assert.equal(rounds, 4);
  const { last } = f.state();
  assert.equal(last!.bonus, true);
  assert.deepEqual(last!.rounds.map((r) => r.length), [8, 4, 2, 1]);
  assert.deepEqual(last!.rounds.at(-1)![0].score, [10, 5]);
  for (const [id, pts] of Object.entries(f.points())) {
    assert.equal(pts, (won[id] ?? 0) * 3 + (id === last!.champion ? 3 : 0), id);
  }
  const view = f.act('p3');
  assert.equal(view.last.champion, last!.champion);
  assert.equal(view.nicks.p3, 'N_p3');
});

test('3 graczy: turniej bez premii', () => {
  const f = fake(3);
  f.start();
  while (f.state().current) for (const p of f.open()) f.win(p.matchId!, p.a, p.b!, p.a);
  assert.equal(f.state().last!.bonus, false);
  assert.equal(Object.values(f.points()).reduce((a, b) => a + b, 0), 6);
});

test('remis: powtórka w nowym meczu, po drugim los; bez punktów', () => {
  const f = fake(4);
  f.start();
  const [p] = f.open();
  f.report(p.matchId!, { end: 'draw' });
  const again = f.open()[0];
  assert.equal(again.a, p.a);
  assert.notEqual(again.matchId, p.matchId);
  f.report(p.matchId!, { winner: p.b }); // spóźniony wynik starego meczu nic nie zmienia
  assert.equal(f.open().length, 2);
  f.report(again.matchId!, { end: 'draw' });
  const done = f.state().current!.rounds[0][0];
  assert.equal(done.end, 'lots');
  assert.ok([p.a, p.b].includes(done.winner!));
  assert.ok(Object.values(f.points()).every((n) => n === 0));
});

test('nieobecni: rywal awansuje, a gdy nikt nie wejdzie, para nie ma zwycięzcy i turniej idzie dalej', () => {
  const f = fake(4);
  f.start();
  const [p, q] = f.open();
  f.report(p.matchId!, { end: 'no_show' });
  f.report(q.matchId!, { end: 'no_show', winner: q.b });
  const { last } = f.state();
  assert.equal(last!.champion, q.b);
  assert.equal(last!.bonus, false, 'bez rozegranego meczu nie ma premii');
  assert.deepEqual(f.act('p0', 'create', 'moment').last.champion, q.b, 'wynik zostaje przy nowej poczekalni');
});

test('dwie pary kończą naraz: oba wyniki się liczą', () => {
  const f = fake(4);
  f.start();
  const [p, q] = f.open();
  f.hooks.beforeWrite = () => {
    f.hooks.beforeWrite = undefined;
    f.report(q.matchId!, { winner: q.a });
  };
  f.report(p.matchId!, { winner: p.a });
  const { current } = f.state();
  assert.equal(current!.rounds.length, 2);
  assert.deepEqual([current!.rounds[1][0].a, current!.rounds[1][0].b], [p.a, q.a]);
});

test('restart serwera przerywa turniej, ostatni wynik zostaje', () => {
  const f = fake(3);
  f.start();
  for (const id of Object.keys(f.matches)) delete f.matches[id];
  assert.equal(f.state().current, null);
  assert.equal(f.act('p1', 'create', 'frenzy').current.mode, 'frenzy');
  f.act('p1', 'leave');
  assert.equal(f.act('p1', 'create', 'combo').current.mode, 'combo');
  f.act('p0', 'join');
  f.act('p2', 'join');
  f.act('p1', 'start');
  assert.ok(Object.values(f.matches).some((m) => m.mode === 'combo'), 'mecz pary w trybie turnieju');
});

test('wyjście z grupy: znika z poczekalni, a z drabinki jego identyfikator; nie awansuje', () => {
  const f = fake(5);
  f.act('p1', 'create', 'moment');
  f.act('p2', 'join');
  f.call(rpcLeaveGroup, 'p1');
  assert.equal(f.state().current!.creator, 'p2');
  f.act('p2', 'leave');
  f.act('p0', 'create', 'moment');
  for (const id of ['p2', 'p3', 'p4']) f.act(id, 'join');
  f.act('p0', 'start');
  const p = f.open().find((x) => x.a === 'p3' || x.b === 'p3')!;
  f.call(rpcLeaveGroup, 'p3');
  assert.doesNotMatch(JSON.stringify(f.storage), /p3/);
  const rival = p.a === 'gone-3' || p.a === 'p3' ? p.b! : p.a;
  f.report(p.matchId!, { winner: 'p3', scores: { p3: 70, [rival]: 20 } });
  const pair = f.state().current!.rounds[0].find((x) => x.matchId === p.matchId)!;
  assert.match(pair.winner!, /^gone-/, 'mecz wygrał gracz, którego już nie ma');
  assert.equal(pair.score![pair.a === rival ? 0 : 1], 20);
  assert.equal(pair.score![pair.a === rival ? 1 : 0], 70);
  assert.doesNotMatch(JSON.stringify(f.storage), /p3/);
  f.report(f.open()[0].matchId!, { winner: f.open()[0].a });
  assert.match(f.state().last!.champion!, /^p\d$/, 'gracz spoza grupy nie gra dalej');
});

test('skasowanie grupy kasuje turnieje, a kończący się mecz niczego nie odtwarza', () => {
  const f = fake(3);
  f.start();
  const [p] = f.open();
  f.call(rpcDeleteGroup, 'p0');
  f.report(p.matchId!, { winner: p.a });
  assert.deepEqual(f.storage, {});
});

test('błąd bazy nie wywraca meczu, log bez danych gracza', () => {
  const f = fake(3);
  f.start();
  const [p] = f.open();
  f.hooks.beforeWrite = () => {
    throw new Error('db down');
  };
  f.report(p.matchId!, { winner: p.a });
  assert.equal(f.lines.length, 1);
  assert.doesNotMatch(f.lines[0], /p0|p1|p2/);
});
