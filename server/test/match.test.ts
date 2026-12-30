import { test } from 'node:test';
import assert from 'node:assert/strict';
import { LOBBY_TIMEOUT_S, matchInit, matchJoin, matchJoinAttempt, matchLeave, matchLoop, OP, READY_S, ROOM_JOIN_S, TICK_RATE, TOURNAMENT_JOIN_S } from '../src/match';

// Atrapy Nakamy: dyspozytor zapisuje rozesłane wiadomości, nk tylko dekoduje bajty.
interface Sent {
  op: number;
  body: any;
  to: string[] | null; // null = wszyscy
}

const nk = {
  binaryToString: (b: ArrayBuffer) => Buffer.from(b).toString(),
  usersGetId: (ids: string[]) => ids.map((userId) => ({ userId })),
  storageRead: () => [],
} as unknown as nkruntime.Nakama;
const ctx = {} as nkruntime.Context;
const warnings: string[] = [];
const log = { warn: (m: string) => warnings.push(m) } as unknown as nkruntime.Logger;

const pres = (userId: string) => ({ userId, sessionId: `s-${userId}`, username: userId, node: 'n' }) as nkruntime.Presence;
const msg = (p: nkruntime.Presence, opCode: number, body: unknown = {}) =>
  ({ sender: p, opCode, data: new TextEncoder().encode(JSON.stringify(body)).buffer }) as unknown as nkruntime.MatchMessage;

function setup(params: { [k: string]: string }, nkImpl: nkruntime.Nakama = nk, logImpl: nkruntime.Logger = log, ctxImpl: nkruntime.Context = ctx) {
  const ctx = ctxImpl;
  const nk = nkImpl;
  const log = logImpl;
  const sent: Sent[] = [];
  const d = {
    broadcastMessage: (op: number, data: string, to: nkruntime.Presence[] | null) =>
      sent.push({ op, body: JSON.parse(data), to: to && to.map((p) => p.userId) }),
  } as unknown as nkruntime.MatchDispatcher;
  let state: any = matchInit(ctx, log, nk, params).state;
  let tick = 1;
  let ended = false;
  const online: { [userId: string]: nkruntime.Presence } = {};
  let answered: Sent | undefined; // PING, na który gracze już odpowiedzieli
  const phases = () => sent.filter((s) => s.op === OP.PHASE).map((s) => s.body.phase);
  return {
    sent,
    phases,
    lastPhase: () => sent.filter((s) => s.op === OP.PHASE).at(-1)!.body,
    get state() {
      return state;
    },
    get ended() {
      return ended;
    },
    join: (...ps: nkruntime.Presence[]) => {
      for (const p of ps) online[p.userId] = p;
      state = matchJoin(ctx, log, nk, d, tick, state, ps).state;
    },
    leave: (...ps: nkruntime.Presence[]) => {
      for (const p of ps) if (online[p.userId]?.sessionId === p.sessionId) delete online[p.userId];
      state = matchLeave(ctx, log, nk, d, tick, state, ps).state;
    },
    /** Jeden tick pętli meczu z podanymi wiadomościami. */
    loop: (messages: nkruntime.MatchMessage[] = []) => {
      tick++;
      const r = matchLoop(ctx, log, nk, d, tick, state, messages);
      if (r === null) ended = true;
      else state = r.state;
    },
    /** Tick z odpowiedzią na ostatni PING, jak w aplikacji. Gracze z [silent] mają połączenie, ale milczą. */
    play: function (messages: nkruntime.MatchMessage[] = [], silent: string[] = []) {
      const ping = sent.filter((s) => s.op === OP.PING).at(-1);
      const pongs = !ping || ping === answered ? [] : ping.to!
        .filter((id) => online[id] && silent.indexOf(id) < 0)
        .map((id) => msg(online[id], OP.PONG, ping.body));
      answered = ping;
      this.loop([...pongs, ...messages]);
    },
    /** Pętla przez [seconds] sekund albo do końca meczu; gracze odpowiadają na PING, poza [silent]. */
    run: function (seconds: number, silent: string[] = []) {
      for (let i = 0; i < seconds * TICK_RATE && !ended; i++) this.play([], silent);
    },
  };
}

const ranked = { private: 'false', mode: 'moment', players: JSON.stringify(['a', 'b']) };
const frenzy = { private: 'true', mode: 'frenzy' };
const A = pres('a');
const B = pres('b');

test('mecz z matchmakera zaczyna się od potwierdzenia gotowości, nie od odliczania', () => {
  const m = setup(ranked);
  m.join(A, B);
  assert.deepEqual(m.phases(), ['ready']);
  assert.equal(m.lastPhase().seconds, READY_S);
});

test('gdy obaj potwierdzą, zaczyna się pełne odliczanie', () => {
  const m = setup(ranked);
  m.join(A, B);
  m.run(2);
  m.loop([msg(A, OP.READY)]);
  assert.deepEqual(m.sent.filter((s) => s.op === OP.READY).at(-1)!.body, { ready: ['a'] });
  m.loop([msg(B, OP.READY)]);
  assert.deepEqual(m.sent.filter((s) => s.op === OP.READY).at(-1)!.body.ready.sort(), ['a', 'b']);
  assert.deepEqual(m.phases(), ['ready', 'countdown']);
  // Odliczanie liczy się od potwierdzenia, nie od wejścia do meczu.
  m.run(2.5);
  assert.deepEqual(m.phases(), ['ready', 'countdown']);
  m.run(0.6);
  assert.deepEqual(m.phases(), ['ready', 'countdown', 'fight']);
});

test('bez potwierdzenia na czas mecz przepada bez wyniku, do kolejki wraca ten, kto potwierdził', () => {
  const m = setup(ranked);
  m.join(A, B);
  m.loop([msg(A, OP.READY)]);
  m.run(READY_S);
  assert.equal(m.ended, true);
  assert.deepEqual(m.phases(), ['ready', 'dropped']);
  assert.deepEqual(m.lastPhase().requeue, ['a']);
  assert.equal(m.sent.some((s) => s.op === OP.RESULT), false, 'bez wyniku i walkowera');
});

test('nikt nie potwierdził: obaj wracają do menu', () => {
  const m = setup(ranked);
  m.join(A, B);
  m.run(READY_S);
  assert.deepEqual(m.lastPhase(), { ...m.lastPhase(), phase: 'dropped', requeue: [] });
});

test('wyjście w trakcie potwierdzania od razu kończy mecz bez wyniku, zostający wraca do kolejki', () => {
  const m = setup(ranked);
  m.join(A, B);
  m.leave(B);
  m.loop();
  assert.equal(m.ended, true);
  assert.deepEqual(m.lastPhase().requeue, ['a']);
  assert.equal(m.sent.some((s) => s.op === OP.RESULT), false);
});

test('sparowany gracz nie wszedł do meczu: po czasie mecz przepada, obecny wraca do kolejki', () => {
  const m = setup(ranked);
  m.join(A);
  m.run(LOBBY_TIMEOUT_S - 1);
  assert.equal(m.ended, false);
  m.run(1.1);
  assert.equal(m.ended, true);
  assert.deepEqual(m.lastPhase(), { ...m.lastPhase(), phase: 'dropped', requeue: ['a'] });
});

test('READY poza fazą potwierdzania i powtórzony jest ignorowany', () => {
  const m = setup(ranked);
  m.join(A);
  m.loop([msg(A, OP.READY)]); // jeszcze w lobby
  m.join(B);
  m.loop([msg(A, OP.READY), msg(A, OP.READY)]);
  assert.equal(m.sent.filter((s) => s.op === OP.READY).length, 1);
  assert.equal(m.state.players.b.ready, false);
  m.run(READY_S);
  assert.deepEqual(m.lastPhase().requeue, ['a'], 'READY z lobby się nie liczy, liczy się ten z fazy potwierdzania');
});

test('READY obcego gracza (spoza meczu) nie liczy się', () => {
  const m = setup(ranked);
  m.join(A, B);
  m.loop([msg(pres('intruz'), OP.READY)]);
  assert.equal(m.sent.some((s) => s.op === OP.READY), false);
});

test('mecz z botem i wyzwanie startują bez potwierdzenia gotowości', () => {
  const bot = setup({ private: 'true', mode: 'moment', botSigmaMs: '70', players: JSON.stringify(['a']) });
  bot.join(A);
  assert.deepEqual(bot.phases(), ['countdown']);
  const challenge = setup({ private: 'true', mode: 'moment' });
  challenge.join(A, B);
  assert.deepEqual(challenge.phases(), ['countdown']);
});

// ---------- Tryb Szał (ADR 0009) ----------

const COUNTDOWN_TICKS = 3 * TICK_RATE;
/** Mecz Szału bez potwierdzenia gotowości (wyzwanie), od razu po odliczaniu. */
function frenzyFight() {
  const m = setup(frenzy);
  m.join(A, B);
  for (let i = 0; i < COUNTDOWN_TICKS; i++) m.loop();
  assert.equal(m.phases().at(-1), 'fight');
  return m;
}
const scores = (m: ReturnType<typeof setup>) => m.sent.filter((s) => s.op === OP.STATE_DELTA).at(-1)?.body.scores;

test('Szał: paczka {n} w walce zamalowuje n kratek, tapy przed walką się nie liczą', () => {
  const m = setup(frenzy);
  m.join(A, B);
  m.loop([msg(A, OP.TAP, { n: 2 })]); // odliczanie
  assert.equal(m.sent.some((s) => s.op === OP.STATE_DELTA), false);
  for (let i = 0; i < COUNTDOWN_TICKS; i++) m.loop();
  m.loop([msg(A, OP.TAP, { n: 2 }), msg(B, OP.TAP, { n: 1 })]);
  assert.deepEqual(scores(m), [3, 2]);
});

test('Szał: n obcięte do 2, wartość nie będąca liczbą całkowitą odrzucona', () => {
  const m = frenzyFight();
  m.loop([msg(A, OP.TAP, { n: 50 })]);
  assert.deepEqual(scores(m), [3, 1]);
  m.loop([msg(A, OP.TAP, { n: 1.5 }), msg(A, OP.TAP, { n: '2' }), msg(A, OP.TAP, { momentId: 1, at: 0 })]);
  assert.deepEqual(scores(m), [3, 1]);
});

test('Szał: najwyżej 12 tapów/s na gracza', () => {
  const m = frenzyFight();
  for (let i = 0; i < TICK_RATE; i++) m.loop([msg(A, OP.TAP, { n: 2 })]);
  assert.deepEqual(scores(m), [1 + 12, 1], '20 tapów w sekundę, przyjęte 12');
  m.loop([msg(A, OP.TAP, { n: 2 })]);
  assert.deepEqual(scores(m), [1 + 14, 1], 'po sekundzie okno się przesuwa');
});

test('Szał: TAP ma osobny limit 12 wiadomości/s i nie zjada ogólnego limitu 8/s', () => {
  const m = frenzyFight();
  const taps = Array.from({ length: 13 }, () => msg(A, OP.TAP, { n: 0 }));
  m.loop([...taps, msg(A, OP.SYNC, { c: 1 })]);
  assert.equal(m.sent.filter((s) => s.op === OP.SYNC).length, 1, 'SYNC przeszedł mimo 13 TAP');
  const n = (k: number) => Array.from({ length: k }, () => msg(B, OP.TAP, { n: 1 }));
  m.loop(n(13));
  assert.deepEqual(scores(m), [1, 1 + 12], '13. wiadomość TAP w sekundzie odrzucona');
});

test('Szał: bez remisu mecz kończy się po 30 s na kratki, bez dogrywki', () => {
  const m = frenzyFight();
  m.loop([msg(A, OP.TAP, { n: 1 })]);
  m.run(31);
  assert.equal(m.ended, true);
  assert.deepEqual(m.phases(), ['countdown', 'fight', 'end']);
  assert.deepEqual(m.sent.find((s) => s.op === OP.RESULT)!.body, { winner: 'a', reason: 'cells' });
});

test('Szał: remis po 30 s daje dogrywkę do 15 s, a w niej tap to 2 kratki', () => {
  const m = frenzyFight();
  m.run(30);
  assert.deepEqual(m.phases(), ['countdown', 'fight', 'overtime']);
  assert.equal(m.lastPhase().seconds, 15);
  m.loop([msg(B, OP.TAP, { n: 1 })]);
  assert.deepEqual(scores(m), [1, 3]);
  m.run(16);
  assert.deepEqual(m.sent.find((s) => s.op === OP.RESULT)!.body, { winner: 'b', reason: 'cells' });
});

test('Szał: remis po dogrywce to remis', () => {
  const m = frenzyFight();
  m.run(46);
  assert.equal(m.ended, true);
  assert.deepEqual(m.sent.find((s) => s.op === OP.RESULT)!.body, { winner: null, reason: 'draw' });
});

test('Szał: nokaut kończy mecz od razu', () => {
  const m = frenzyFight();
  for (let i = 0; i < 240 && !m.ended; i++) m.play([msg(A, OP.TAP, { n: 1 })]);
  assert.equal(m.ended, true);
  assert.deepEqual(m.sent.find((s) => s.op === OP.RESULT)!.body, { winner: 'a', reason: 'ko' });
});

test('Szał: zbyt równe tapowanie daje jedną flagę w logu, bez danych gracza i bez przerywania meczu', () => {
  warnings.length = 0;
  const m = frenzyFight();
  for (let i = 0; i < 40; i++) m.loop([msg(A, OP.TAP, { n: 1 }), msg(B, OP.TAP, { n: i % 3 === 0 ? 2 : 1 })]);
  assert.equal(warnings.length, 1);
  assert.match(warnings[0], /strona 1/);
  assert.doesNotMatch(warnings[0], /\ba\b|s-a/, 'bez identyfikatora gracza');
});

test('Szał z botem: bot tapuje sam w tempie poziomu, mecz startuje bez potwierdzenia i się kończy', () => {
  const m = setup({ private: 'true', mode: 'frenzy', botTapsPerS: '9', players: JSON.stringify(['a']) });
  m.join(A);
  assert.deepEqual(m.phases(), ['countdown']);
  assert.equal(m.state.players.bot.side, 2);
  for (let i = 0; i < COUNTDOWN_TICKS + TICK_RATE; i++) m.loop();
  const [, bot] = scores(m);
  assert.ok(bot >= 1 + 6 && bot <= 1 + 11, `bot po 1 s ma ${bot} kratek`);
  m.run(60);
  assert.equal(m.ended, true);
  assert.deepEqual(m.sent.find((s) => s.op === OP.RESULT)!.body.winner, 'bot');
});

test('Szał: kolejność tapów w ticku nie zależy od Math.random', () => {
  const play = () => {
    const m = frenzyFight();
    m.state.seed = 12345;
    for (let i = 0; i < 25; i++) m.loop([msg(A, OP.TAP, { n: 1 }), msg(B, OP.TAP, { n: 1 })]);
    return [...m.state.board.cells];
  };
  const orig = Math.random;
  try {
    Math.random = () => 0.1;
    const x = play();
    Math.random = () => 0.9;
    assert.deepEqual(play(), x);
  } finally {
    Math.random = orig;
  }
});

test('Moment: paczka Szału {n} nie zamalowuje kratek ani nie liczy się jako tap Momentu', () => {
  // Pętla Momentu liczy czas z Date.now(): w teście zegar przesuwa się o jeden tick na obieg.
  const realNow = Date.now;
  let fakeNow = realNow();
  Date.now = () => fakeNow;
  try {
    const m = setup({ private: 'true', mode: 'moment' });
    m.join(A, B);
    // A przez cały mecz wysyła {n: 2} co drugi tick (5/s, pod ogólnym limitem 8/s), B nie tapuje wcale.
    for (let i = 0; !m.ended && i < 120 * TICK_RATE; i++) {
      fakeNow += 1000 / TICK_RATE;
      m.play(i % 2 ? [] : [msg(A, OP.TAP, { n: 2 })]);
    }
    assert.ok(m.ended);
    const deltas = m.sent.filter((x) => x.op === OP.STATE_DELTA);
    assert.ok(deltas.length > 0);
    for (const s of deltas) assert.equal(s.body.scores[0], s.body.scores[1]);
    // Obaj „pudłują” każdy Moment i Finał, więc wzrost jest symetryczny, a wynik to remis.
    assert.equal(m.sent.find((x) => x.op === OP.RESULT)?.body.reason, 'draw');
  } finally {
    Date.now = realNow;
  }
});

// ---------- Tryb Combo (ADR 0019) ----------

/**
 * Mecz Combo z fałszywym zegarem (pętla Momentu liczy czas z Date.now()). [offsets]: odchylenie tapu gracza
 * w kolejnych Momentach, null = brak tapu; ostatnia wartość powtarza się do końca meczu.
 */
function playCombo(offsets: { [id: string]: (number | null)[] }, params: { [k: string]: string } = { private: 'true', mode: 'combo' }) {
  const realNow = Date.now;
  let fakeNow = realNow();
  Date.now = () => fakeNow;
  try {
    const m = setup(params);
    m.join(...Object.keys(offsets).map(pres));
    const size = m.state.board.cells.length;
    for (let i = 0; !m.ended && i < 120 * TICK_RATE; i++) {
      fakeNow += 1000 / TICK_RATE;
      const moments = m.sent.filter((s) => s.op === OP.MOMENT);
      const open = moments.at(-1)?.body;
      const taps = !open ? [] : Object.entries(offsets).flatMap(([id, list]) => {
        const off = list[Math.min(moments.length, list.length) - 1];
        const at = off === null ? null : open.perfectAt + off;
        // Tap dochodzi w pierwszym ticku po swojej chwili.
        return at !== null && fakeNow >= at && fakeNow - at < 1000 / TICK_RATE ? [msg(pres(id), OP.TAP, { momentId: open.id, at })] : [];
      });
      m.play(taps);
    }
    assert.ok(m.ended);
    return { m, size, results: m.sent.filter((s) => s.op === OP.MOMENT_RESULT).map((s) => s.body) };
  } finally {
    Date.now = realNow;
  }
}

test('Combo: plansza 19×26, Moment i Szał dalej 13×18; nieznany tryb to Moment', () => {
  const size = (mode: string) => setup({ private: 'true', mode }).state.board.cells.length;
  assert.deepEqual(['combo', 'moment', 'frenzy', 'turbo'].map(size), [494, 234, 234, 234]);
  assert.equal(setup({ private: 'true', mode: 'turbo' }).state.mode, 'moment');
});

test('Combo: MOMENT_RESULT podaje mnożnik następnego PERFECTA obu stron, a pudło zeruje serię', () => {
  const { m, results } = playCombo({ a: [0, 0, null, 0, 90, 0], b: [90, 20, 90, 0, 0, 90] });
  assert.deepEqual(results.slice(0, 5).map((r) => r.combo), [
    { A: 2, B: 1 }, { A: 4, B: 2 }, { A: 1, B: 1 }, { A: 2, B: 2 }, { A: 1, B: 4 },
  ]);
  assert.ok(m.sent.filter((s) => s.op === OP.MOMENT).every((s) => s.body.power === 1), 'bez podwójnej siły');
});

test('Combo: seria PERFECTÓW bez odpowiedzi kończy się nokautem, a delty dochodzą do pełnej planszy', () => {
  const { m, results } = playCombo({ a: [0], b: [null] });
  assert.deepEqual(m.sent.find((s) => s.op === OP.RESULT)!.body, { winner: 'a', reason: 'ko' });
  assert.ok(results.length <= 4, `Momentów: ${results.length}`);
  // Klient składa planszę z samych różnic: musi wyjść ta sama plansza co na serwerze.
  const cells = new Array(494).fill(0);
  cells[25 * 19 + 9] = 1;
  cells[9] = 2;
  for (const s of m.sent.filter((x) => x.op === OP.STATE_DELTA)) {
    for (const [x, y, o] of s.body.changes) cells[y * 19 + x] = o;
  }
  assert.deepEqual(cells, m.state.board.cells);
});

test('Combo: wzrost co 300 ms, w Momencie co 600 ms', () => {
  const beforeMoment = (mode: string) => {
    const { m } = playCombo({ a: [null], b: [null] }, { private: 'true', mode });
    const until = m.sent.findIndex((s) => s.op === OP.MOMENT_RESULT);
    return m.sent.slice(0, until).filter((s) => s.op === OP.STATE_DELTA).at(-1)!.body.scores;
  };
  // Pierwszy Moment startuje 2,5 s po starcie walki: 8 kratek wzrostu w Combo, 4 w Momencie, plus baza.
  assert.deepEqual(beforeMoment('combo'), [9, 9]);
  assert.deepEqual(beforeMoment('moment'), [5, 5]);
});

test('Combo: remis w kratkach rozstrzyga Finał, a bez zwycięzcy jest remis; Moment nie ma pola combo', () => {
  const { m, results } = playCombo({ a: [null], b: [null] });
  assert.ok(m.phases().includes('final'));
  assert.equal(m.sent.find((s) => s.op === OP.RESULT)!.body.reason, 'draw');
  assert.deepEqual(results.at(-1).combo, { A: 1, B: 1 });
  const moment = playCombo({ a: [0], b: [null] }, { private: 'true', mode: 'moment' });
  assert.equal('combo' in moment.results[0], false);
});

test('Combo z botem: bot tapuje w Momentach jak w trybie Moment', () => {
  const { m, results } = playCombo({ a: [null] }, { private: 'true', mode: 'combo', botSigmaMs: '1', players: JSON.stringify(['a']) });
  assert.equal(results[0].grades.B, 'perfect');
  assert.equal(m.sent.find((s) => s.op === OP.RESULT)!.body.winner, 'bot');
});

// ---------- Ranking (ADR 0011) ----------

/** Atrapa Nakamy z leaderboardem i storage w pamięci; liczy zapisy rekordów. */
function rankingNk() {
  const writes: string[] = [];
  const scores: { [k: string]: number } = {};
  const store: { [k: string]: any } = {};
  const fake = {
    binaryToString: (b: ArrayBuffer) => Buffer.from(b).toString(),
    usersGetId: (ids: string[]) => ids.map((userId) => ({ userId })),
    leaderboardRecordWrite: (id: string, owner: string, _u: string, score: number) => {
      writes.push(`${id}:${owner}:${score}`);
      scores[`${id}:${owner}`] = (scores[`${id}:${owner}`] ?? 0) + score;
      return { score: scores[`${id}:${owner}`] };
    },
    leaderboardRecordsList: (id: string, owners: string[]) => ({
      ownerRecords: owners.filter((o) => scores[`${id}:${o}`] !== undefined).map((o) => ({ ownerId: o, score: scores[`${id}:${o}`] })),
    }),
    storageRead: (keys: { key: string }[]) => keys.filter((k) => store[k.key]).map((k) => store[k.key]),
    storageWrite: (reqs: { key: string; value: any }[]) => {
      for (const r of reqs) store[r.key] = { value: r.value, version: 'v' };
      return [];
    },
  } as unknown as nkruntime.Nakama;
  return { fake, writes };
}

/** Mecz rankingowy: obaj potwierdzają, potem B wychodzi w walce i przegrywa walkowerem. */
function rankedForfeit(params: { [k: string]: string }, nkImpl: nkruntime.Nakama) {
  const m = setup(params, nkImpl);
  m.join(A, B);
  m.loop([msg(A, OP.READY), msg(B, OP.READY)]);
  m.run(3.1);
  m.leave(B);
  m.run(11);
  assert.equal(m.ended, true);
  return m.sent.find((s) => s.op === OP.RESULT)!.body;
}

test('ranking: walkower w meczu z matchmakera daje 3 punkty zwycięzcy, przegrany 0, zapis raz', () => {
  const r = rankingNk();
  const body = rankedForfeit(ranked, r.fake);
  assert.equal(body.winner, 'a');
  assert.equal(body.reason, 'forfeit');
  assert.deepEqual(body.points, { a: { gained: 3, total: 3 }, b: { gained: 0, total: 0 } });
  assert.deepEqual(r.writes, ['moment_points:a:3']);
});

test('ranking: Szał z matchmakera pisze do tablicy Szału', () => {
  const r = rankingNk();
  rankedForfeit({ ...ranked, mode: 'frenzy' }, r.fake);
  assert.deepEqual(r.writes, ['frenzy_points:a:3']);
});

test('ranking: Combo z matchmakera pisze do tablicy Combo', () => {
  const r = rankingNk();
  rankedForfeit({ ...ranked, mode: 'combo' }, r.fake);
  assert.deepEqual(r.writes, ['combo_points:a:3']);
});

test('ranking: wyzwanie i mecz z botem nie mają punktów ani zapisu', () => {
  const r = rankingNk();
  const ch = setup({ private: 'true', mode: 'frenzy' }, r.fake);
  ch.join(A, B);
  ch.run(3 + 46);
  assert.equal(ch.sent.find((s) => s.op === OP.RESULT)!.body.points, undefined);
  const bot = setup({ private: 'true', mode: 'frenzy', botTapsPerS: '9', players: JSON.stringify(['a']) }, r.fake);
  bot.join(A);
  bot.run(60);
  assert.equal(bot.sent.find((s) => s.op === OP.RESULT)!.body.points, undefined);
  assert.deepEqual(r.writes, []);
});

test('mecz w grupie: bez potwierdzenia gotowości, punkty tylko do tabeli grupy (ADR 0014)', () => {
  const r = rankingNk();
  Object.assign(r.fake, {
    groupsGetId: (ids: string[]) => ids.map((id) => ({ id })),
    groupUsersList: () => ({ groupUsers: ['a', 'b'].map((userId) => ({ user: { userId }, state: 2 })) }),
  });
  const m = setup({ private: 'true', mode: 'moment', group: 'g-1', players: JSON.stringify(['a', 'b']) }, r.fake);
  m.join(A, B);
  m.run(3.1);
  m.leave(B);
  m.run(11);
  assert.deepEqual(m.sent.find((s) => s.op === OP.RESULT)!.body.points, { a: { gained: 3, total: 3 }, b: { gained: 0, total: 0 } });
  assert.ok(!m.sent.some((s) => s.op === OP.PHASE && s.body.phase === 'ready'));
  assert.deepEqual(r.writes, [], 'ranking globalny bez zmian');
});

/** Mecz pary turnieju: storage z jedną parą a–b, której mecz to 'm-1'. */
function tournamentMatch(mode = 'moment') {
  const r = rankingNk();
  const pair = { a: 'a', b: 'b', winner: null, end: null, score: null, matchId: 'm-1', draws: 0, gained: 0 };
  let saved: any = {
    current: { id: 't', mode, creator: 'a', createdAt: 0, seed: 1, players: ['a', 'b', 'c'], rounds: [[pair]], champion: null, bonus: false },
    last: null,
  };
  const inner = r.fake as any;
  const nk = {
    ...inner,
    groupsGetId: (ids: string[]) => ids.map((id) => ({ id })),
    groupUsersList: () => ({ groupUsers: ['a', 'b', 'c'].map((userId) => ({ user: { userId }, state: 2 })) }),
    matchCreate: () => 'm-2',
    storageRead: (keys: any[]) => (keys[0].collection === 'group_tournaments' ? [{ value: saved, version: 'v' }] : inner.storageRead(keys)),
    storageWrite: (reqs: any[]) => (reqs[0].collection === 'group_tournaments' ? (saved = reqs[0].value) : inner.storageWrite(reqs)),
  };
  (ctx as any).matchId = 'm-1';
  const m = setup({ private: 'true', mode, group: 'g-1', tournament: 'true', players: JSON.stringify(['a', 'b']) }, nk);
  return { m, saved: () => saved };
}

test('turniej: rywal nie wszedł w 15 s, więc obecny awansuje bez punktów', () => {
  const { m, saved } = tournamentMatch();
  m.join(A);
  m.run(TOURNAMENT_JOIN_S - 1);
  assert.equal(m.ended, false);
  m.run(2);
  assert.equal(m.ended, true);
  assert.deepEqual(m.lastPhase().requeue, []);
  assert.equal(saved().last.champion, 'a');
  assert.equal(saved().last.rounds[0][0].end, 'no_show');
});

test('turniej: czekający na rywala synchronizuje zegar i ma mierzony RTT, a tapy przed startem nic nie dają', () => {
  const { m } = tournamentMatch();
  m.join(A);
  m.run(2, ['a']);
  m.loop([msg(A, OP.SYNC, { c: 123 }), msg(A, OP.TAP, { momentId: 0, at: Date.now() }), msg(A, OP.READY)]);
  assert.equal(m.sent.filter((s) => s.op === OP.SYNC).at(-1)?.body.c, 123);
  const ping = m.sent.filter((s) => s.op === OP.PING).at(-1);
  assert.ok(ping, 'serwer pinguje w poczekalni');
  m.loop([msg(A, OP.PONG, { s: ping.body.s })]);
  assert.equal(m.state.players.a.rttSamples.length, 1);
  assert.deepEqual(m.state.players.a.tapAt, {});
  assert.deepEqual(m.phases(), [], 'walka czeka na obu');
  m.loop(Array.from({ length: 20 }, () => msg(A, OP.SYNC, { c: 1 })));
  assert.ok(m.sent.filter((s) => s.op === OP.SYNC).length <= 8, 'limit wiadomości działa też w poczekalni');
});

test('turniej: wyjście i powrót przed startem nie przerywa czekania; bez nikogo para nie ma zwycięzcy', () => {
  const { m, saved } = tournamentMatch();
  m.join(A);
  m.leave(A);
  m.run(8);
  assert.equal(m.ended, false, 'czeka do 15 s mimo rozłączenia');
  m.run(8);
  assert.equal(m.ended, true);
  assert.equal(saved().last.champion, null);
});

test('turniej: walkower w trakcie daje punkty i wynik trafia do drabinki', () => {
  const { m, saved } = tournamentMatch();
  m.join(A, B);
  m.run(3.1);
  m.leave(B);
  m.run(11);
  assert.equal(m.sent.find((s) => s.op === OP.RESULT)!.body.points.a.gained, 3);
  const p = saved().last.rounds[0][0];
  assert.equal(p.winner, 'a');
  assert.equal(p.gained, 3);
  assert.equal(p.score.length, 2);
});

test('turniej: remis nie daje punktów i tworzy powtórkę', () => {
  const { m, saved } = tournamentMatch('frenzy');
  m.join(A, B);
  m.run(60);
  assert.equal(m.sent.find((s) => s.op === OP.RESULT)!.body.points, undefined);
  assert.equal(saved().current.rounds[0][0].matchId, 'm-2');
});

test('ranking: matchmaker z botem w parametrach (publiczny) to nadal mecz z botem, bez punktów', () => {
  const r = rankingNk();
  const bot = setup({ private: 'false', mode: 'frenzy', botTapsPerS: '9', players: JSON.stringify(['a']) }, r.fake);
  assert.equal(JSON.parse(matchInit(ctx, log, r.fake, { private: 'false', mode: 'frenzy', botTapsPerS: '9' }).label).kind, 'bot');
  bot.join(A);
  bot.run(60);
  assert.deepEqual(r.writes, []);
});

test('ranking: mecz przepadły na potwierdzeniu gotowości nie zapisuje punktów', () => {
  const r = rankingNk();
  const m = setup(ranked, r.fake);
  m.join(A, B);
  m.run(READY_S);
  assert.equal(m.ended, true);
  assert.deepEqual(r.writes, []);
});

test('ranking: błąd zapisu nie wywala meczu, RESULT idzie bez punktów, błąd w logu bez danych gracza', () => {
  const broken = {
    binaryToString: (b: ArrayBuffer) => Buffer.from(b).toString(),
    usersGetId: (ids: string[]) => ids.map((userId) => ({ userId })),
    storageRead: () => {
      throw new Error('db down');
    },
  } as unknown as nkruntime.Nakama;
  const errors: string[] = [];
  const logger = { warn: () => {}, error: (m: string) => errors.push(m) } as unknown as nkruntime.Logger;
  const m = setup(ranked, broken, logger);
  m.join(A, B);
  m.loop([msg(A, OP.READY), msg(B, OP.READY)]);
  m.run(3.1);
  m.leave(B);
  m.run(11);
  assert.equal(m.ended, true);
  assert.deepEqual(m.sent.find((s) => s.op === OP.RESULT)!.body, { winner: 'a', reason: 'forfeit' });
  assert.equal(errors.length, 1);
  assert.doesNotMatch(errors[0], /\ba\b|\bb\b/);
});

/** Storage energii: [energy] na start, zapis podmienia wartość. */
function energyNk(energy: { [userId: string]: number }) {
  const at = Date.now();
  const fake = {
    binaryToString: (b: ArrayBuffer) => Buffer.from(b).toString(),
    storageRead: (keys: any[]) => keys.map((k) => ({ userId: k.userId, version: '1', value: { value: energy[k.userId], at } })),
    storageWrite: (rows: any[]) => rows.forEach((r) => (energy[r.userId] = r.value.value)),
  } as unknown as nkruntime.Nakama;
  return { fake, energy };
}
const energyCtx = { env: { ENERGY: 'on' } } as unknown as nkruntime.Context;

test('energia znika obu graczom dopiero na starcie odliczania', () => {
  const { fake, energy } = energyNk({ a: 5, b: 1 });
  const m = setup(ranked, fake, log, energyCtx);
  m.join(A, B);
  m.loop([msg(A, OP.READY)]);
  assert.deepEqual(energy, { a: 5, b: 1 }, 'samo szukanie i gotowość jednego gracza nic nie kosztują');
  m.loop([msg(B, OP.READY)]);
  assert.deepEqual(m.phases(), ['ready', 'countdown']);
  assert.deepEqual(energy, { a: 4, b: 0 });
  m.run(1);
  assert.deepEqual(energy, { a: 4, b: 0 }, 'opłata raz na mecz');
});

test('mecz, który przepadł przed startem, nie kosztuje energii', () => {
  const { fake, energy } = energyNk({ a: 5, b: 5 });
  const m = setup(ranked, fake, log, energyCtx);
  m.join(A, B);
  m.loop([msg(A, OP.READY)]);
  m.run(READY_S);
  assert.deepEqual(m.phases(), ['ready', 'dropped']);
  assert.deepEqual(energy, { a: 5, b: 5 });
});

test('gracz wydał ostatnią energię w innym meczu: ten przepada, rywal wraca do kolejki i nie płaci', () => {
  const { fake, energy } = energyNk({ a: 0, b: 5 });
  const m = setup(ranked, fake, log, energyCtx);
  m.join(A, B);
  m.loop([msg(A, OP.READY), msg(B, OP.READY)]);
  assert.equal(m.ended, true);
  assert.deepEqual(m.phases(), ['ready', 'dropped']);
  assert.deepEqual(m.lastPhase().requeue, ['b']);
  assert.deepEqual(energy, { a: 0, b: 5 });
});

test('bot, wyzwanie, grupa i turniej nie kosztują energii', () => {
  const free = [
    [{ private: 'true', mode: 'moment', botSigmaMs: '70' }, [A]],
    [{ private: 'true', mode: 'moment' }, [A, B]],
    [{ private: 'true', mode: 'moment', group: 'g' }, [A, B]],
    [{ private: 'true', mode: 'moment', group: 'g', tournament: 'true' }, [A, B]],
  ] as [{ [k: string]: string }, nkruntime.Presence[]][];
  for (const [params, players] of free) {
    const { fake, energy } = energyNk({ a: 0, b: 0 });
    const m = setup(params, fake, log, energyCtx);
    m.join(...players);
    m.run(1);
    assert.deepEqual(m.phases(), ['countdown'], JSON.stringify(params));
    assert.deepEqual(energy, { a: 0, b: 0 });
  }
});

test('przy wyłączonym limicie mecz startuje bez energii', () => {
  const { fake, energy } = energyNk({ a: 0, b: 0 });
  const m = setup(ranked, fake);
  m.join(A, B);
  m.loop([msg(A, OP.READY), msg(B, OP.READY)]);
  assert.deepEqual(m.phases(), ['ready', 'countdown']);
  assert.deepEqual(energy, { a: 0, b: 0 });
});

// ---------- Awatar i emotki rywala (ADR 0022) ----------

/** Konta z awatarami i posiadanymi rzeczami. */
const looksNk = (looks: { [userId: string]: { avatar?: number; owned?: string[]; pen?: string } }) => ({
  binaryToString: (b: ArrayBuffer) => Buffer.from(b).toString(),
  usersGetId: (ids: string[]) => ids.map((userId) => ({ userId, avatarUrl: looks[userId]?.avatar === undefined ? '' : `avatar:${looks[userId].avatar}` })),
  storageRead: (keys: any[]) => keys.filter((k) => k.collection === 'cosmetics' && looks[k.userId]).map((k) => ({
    ...k, value: k.key === 'owned' ? { items: looks[k.userId].owned ?? [] } : { pen: looks[k.userId].pen }, version: '1',
  })),
}) as unknown as nkruntime.Nakama;

const challenge = { private: 'true', mode: 'moment' };
const emotes = (m: ReturnType<typeof setup>) => m.sent.filter((s) => s.op === OP.EMOTE);

test('PHASE podaje awatary obu graczy, bez wyboru pierwszy, bez bota', () => {
  const m = setup(challenge, looksNk({ a: { avatar: 3 } }));
  m.join(A, B);
  assert.deepEqual(m.lastPhase().avatars, { a: 3, b: 0 });
  const bot = setup({ ...challenge, botSigmaMs: '70' }, looksNk({ a: { avatar: 2 } }));
  bot.join(A);
  assert.deepEqual(bot.lastPhase().avatars, { a: 2 });
});

test('PHASE podaje style rysowania obu graczy; nieposiadany i nieznany to kreskowanie, bez bota', () => {
  const m = setup(challenge, looksNk({ a: { pen: 'splat', owned: ['pen:splat'] }, b: { pen: 'splat' } }));
  m.join(A, B);
  assert.deepEqual(m.lastPhase().pens, { a: 'splat', b: 'hatch' });
  const bot = setup({ ...challenge, botSigmaMs: '70' }, looksNk({ a: { pen: 'nope' } }));
  bot.join(A);
  assert.deepEqual(bot.lastPhase().pens, { a: 'hatch' });
});

test('emotka trafia tylko do rywala', () => {
  const m = setup(challenge, looksNk({}));
  m.join(A, B);
  m.loop([msg(A, OP.EMOTE, { emote: 'gg', winner: 'a' })]);
  assert.deepEqual(emotes(m), [{ op: OP.EMOTE, body: { emote: 'gg' }, to: ['b'] }]);
});

test('płatna emotka przechodzi tylko od gracza, który ją ma; zła treść jest odrzucana', () => {
  const m = setup(challenge, looksNk({ a: { owned: ['emote:wave'] } }));
  m.join(A, B);
  m.loop([msg(A, OP.EMOTE, { emote: 'wave' }), msg(B, OP.EMOTE, { emote: 'wave' })]);
  assert.deepEqual(emotes(m).map((s) => s.to), [['b']]);
  m.loop([null, 'gg', { emote: 1 }, { emote: 'constructor' }, { emote: '<b>' }].map((b) => msg(B, OP.EMOTE, b)));
  assert.equal(emotes(m).length, 1);
});

test('limit emotek: trzy na okno, osobno dla gracza, także po ponownym wejściu', (t) => {
  t.mock.timers.enable({ apis: ['Date'], now: 1_000_000 });
  const m = setup(challenge, looksNk({}));
  m.join(A, B);
  for (let i = 0; i < 5; i++) m.loop([msg(A, OP.EMOTE, { emote: 'gg' })]);
  assert.equal(emotes(m).length, 3);
  m.leave(A);
  m.join(A);
  m.loop([msg(A, OP.EMOTE, { emote: 'gg' }), msg(B, OP.EMOTE, { emote: 'gg' })]);
  assert.deepEqual(emotes(m).slice(3).map((s) => s.to), [['a']]);
  t.mock.timers.tick(10_000);
  m.loop([msg(A, OP.EMOTE, { emote: 'gg' })]);
  assert.equal(emotes(m).length, 5);
});

test('emotka przed odliczaniem i od obcego gracza przepada', () => {
  const m = setup(ranked, looksNk({}));
  m.join(A, B);
  m.loop([msg(A, OP.EMOTE, { emote: 'gg' }), msg(pres('obcy'), OP.EMOTE, { emote: 'gg' })]);
  assert.equal(emotes(m).length, 0);
});

test('błąd odczytu kosmetyków nie zatrzymuje meczu', () => {
  const down = { ...nk, storageRead: () => { throw new Error('db down'); } } as unknown as nkruntime.Nakama;
  const m = setup(challenge, down);
  m.join(A, B);
  assert.deepEqual(m.lastPhase().avatars, { a: 0, b: 0 });
  assert.deepEqual(m.lastPhase().pens, { a: 'hatch', b: 'hatch' });
  m.loop([msg(A, OP.EMOTE, { emote: 'gg' })]);
  assert.equal(emotes(m).length, 1);
});

// ---------- Powrót do meczu (ADR 0031) ----------

/** Ten sam gracz po ponownym połączeniu: nowa sesja Nakamy. */
const again = (p: nkruntime.Presence) => ({ ...p, sessionId: `${p.sessionId}-2` }) as nkruntime.Presence;
// Nakama 3.43 podaje `reason` jako obiekt opakowujący liczbę, nie jako liczbę.
const left = (p: nkruntime.Presence) => ({ ...p, reason: Object(3) }) as nkruntime.Presence; // LeaveMatch
const cut = (p: nkruntime.Presence) => ({ ...p, reason: Object(4) }) as nkruntime.Presence; // zerwane gniazdo
const only = (m: ReturnType<typeof setup>, op: number) => m.sent.filter((s) => s.op === op);
const result = (m: ReturnType<typeof setup>) => only(m, OP.RESULT)[0]?.body;

/** Wyzwanie w trybie [mode] na starcie walki. Zegar Date stoi: czas Momentów przesuwa test. */
function fight(mode = 'moment', params: { [k: string]: string } = {}, players = [A, B]) {
  const m = setup({ private: 'true', mode, ...params });
  m.join(...players);
  m.run(3);
  assert.equal(m.phases().at(-1), 'fight');
  return m;
}

const room = { private: 'true', mode: 'moment', room: 'true', players: JSON.stringify(['a', 'b']) };

test('do meczu wejdą tylko wskazani gracze; bez listy nikt', () => {
  const accepts = (params: { [k: string]: string }, p: nkruntime.Presence) =>
    matchJoinAttempt(ctx, log, nk, {} as nkruntime.MatchDispatcher, 1, matchInit(ctx, log, nk, params).state, p).accept;
  assert.deepEqual([A, B, pres('c')].map((p) => accepts(room, p)), [true, true, false]);
  for (const players of [undefined, '[]', '{', '5']) {
    assert.equal(accepts({ private: 'true', mode: 'moment', ...(players ? { players } : {}) }, A), false, String(players));
  }
});

test('mecz z pokoju: startuje od odliczania i nie daje punktów ani nie kosztuje energii', () => {
  const m = setup(room);
  m.join(A);
  assert.deepEqual(m.phases(), []);
  m.join(B);
  assert.deepEqual(m.phases(), ['countdown']);
  assert.equal(JSON.parse(matchInit(ctx, log, nk, room).label).kind, m.state.kind);
  assert.notEqual(m.state.kind, 'ranked');
  assert.notEqual(m.state.kind, 'group');
});

test('mecz z pokoju: drugi gracz nie wszedł na czas albo nie wszedł nikt, więc mecz znika', () => {
  for (const players of [[A], []]) {
    const m = setup(room);
    if (players.length) m.join(...players);
    m.run(ROOM_JOIN_S - 1);
    assert.equal(m.ended, false);
    m.run(1);
    assert.equal(m.ended, true);
    assert.deepEqual(m.phases(), ['dropped']);
    assert.deepEqual(m.lastPhase().requeue, []);
    assert.equal(m.sent.some((s) => s.op === OP.RESULT), false);
  }
});

test('mecz z pokoju: celowe wyjście z poczekalni kasuje go od razu, zerwane połączenie nie', () => {
  const m = setup(room);
  m.join(A);
  m.leave(A);
  m.run(3);
  assert.equal(m.ended, false);
  m.join(A);
  m.leave({ ...A, reason: 3 } as unknown as nkruntime.Presence);
  m.loop();
  assert.equal(m.ended, true);
});

test('powrót: 10 s ciszy bez matchLeave to walkower, krótsza cisza nie', () => {
  const m = fight();
  m.run(9, ['b']);
  assert.equal(m.ended, false);
  m.run(2, ['b']);
  assert.deepEqual(result(m), { winner: 'a', reason: 'forfeit' });
});

test('powrót: ciszę kasuje każda wiadomość z bieżącej sesji, nie tylko PONG', () => {
  const m = fight();
  m.run(9, ['b']);
  m.loop([msg(B, OP.TAP, { momentId: 99, at: 0 })]);
  m.run(9, ['b']);
  assert.equal(m.ended, false);
});

test('powrót: zerwane połączenie liczy się od ostatniej odpowiedzi, nie od matchLeave', () => {
  const m = fight();
  m.run(6, ['b']);
  m.leave(cut(B));
  m.run(3);
  assert.equal(m.ended, false);
  m.run(2);
  assert.deepEqual(result(m), { winner: 'a', reason: 'forfeit' });
});

test('powrót: wejście nową sesją kasuje licznik, a spóźnione matchLeave i wiadomości starej sesji się nie liczą', () => {
  const m = fight('frenzy');
  m.run(9, ['b']);
  m.join(again(B));
  m.leave(cut(B)); // Nakama zamyka stare gniazdo dopiero po swoim limicie
  assert.equal(m.state.players.b.disconnectedAtTick, null);
  m.loop([msg(B, OP.TAP, { n: 2 })]);
  assert.equal(only(m, OP.STATE_DELTA).length, 0, 'tap ze starej sesji');
  m.loop([msg(again(B), OP.TAP, { n: 2 })]);
  assert.deepEqual(scores(m), [1, 3]);
  m.run(9);
  assert.equal(m.ended, false);
  // Stara sesja nie podtrzymuje obecności nowej.
  for (let i = 0; i < 110 && !m.ended; i++) m.play([msg(B, OP.PONG, {})], ['b']);
  assert.equal(result(m).reason, 'forfeit');
});

test('powrót: celowe wyjście od startu odliczania to walkower od razu, z punktami rywala', () => {
  const r = rankingNk();
  const m = setup(ranked, r.fake);
  m.join(A, B);
  m.loop([msg(A, OP.READY), msg(B, OP.READY)]);
  m.leave(left(B));
  m.loop();
  assert.equal(result(m).reason, 'forfeit');
  assert.deepEqual(result(m).points, { a: { gained: 3, total: 3 }, b: { gained: 0, total: 0 } });
});

test('powrót: obaj zamilkli w tej samej chwili, więc nikt nie wygrywa', () => {
  const m = fight();
  m.run(11, ['a', 'b']);
  assert.deepEqual(result(m), { winner: null, reason: 'draw' });
});

test('powrót: gdy milczą obaj, przegrywa ten, kto zamilkł wcześniej', () => {
  const m = fight();
  m.run(2, ['a']);
  m.run(11, ['a', 'b']);
  assert.equal(result(m).winner, 'b');
});

/** Walka, w której A odzywa się ostatni raz, a B [gap] ticków po nim. */
function silentApart(gap: number) {
  const m = fight();
  m.loop([msg(A, OP.PONG)]);
  for (let i = 1; i < gap; i++) m.loop();
  m.loop([msg(B, OP.PONG)]);
  assert.equal(m.state.players.b.lastSeenTick - m.state.players.a.lastSeenTick, gap);
  return m;
}
const quiet = (m: ReturnType<typeof setup>, ticks: number) => {
  for (let i = 0; i < ticks && !m.ended; i++) m.loop();
};
const RETURN_TICKS = 10 * TICK_RATE;

test('powrót: obaj zamilkli w odstępie poniżej 1 s, więc po 10 s ciszy drugiego jest remis', () => {
  for (const gap of [1, 9]) {
    const m = silentApart(gap);
    quiet(m, RETURN_TICKS);
    assert.equal(m.ended, false, 'pierwszy przekroczył 10 s, drugi jeszcze nie');
    m.loop();
    assert.deepEqual(result(m), { winner: null, reason: 'draw' });
  }
});

test('powrót: przy odstępie równym 1 s pierwszy przegrywa od razu po swoich 10 s', () => {
  const m = silentApart(10);
  quiet(m, RETURN_TICKS - 10);
  assert.equal(m.ended, false);
  m.loop();
  assert.deepEqual(result(m), { winner: 'b', reason: 'forfeit' });
});

test('powrót w trakcie czekania na drugiego: rywal wraca albo się odzywa, więc pierwszy przegrywa', () => {
  for (const back of [(m: ReturnType<typeof setup>) => m.join(again(B)), (m: ReturnType<typeof setup>) => m.loop([msg(B, OP.PONG)])]) {
    const m = silentApart(5);
    quiet(m, RETURN_TICKS - 2);
    assert.equal(m.ended, false);
    back(m);
    m.loop();
    assert.deepEqual(result(m), { winner: 'b', reason: 'forfeit' });
  }
});

test('powrót w trakcie czekania na drugiego: pierwszy wraca, więc mecz trwa, a drugi ma swoje 10 s', () => {
  const m = silentApart(5);
  quiet(m, RETURN_TICKS - 2);
  m.join(again(A));
  quiet(m, 2);
  assert.equal(m.ended, false);
  m.loop();
  assert.deepEqual(result(m), { winner: 'a', reason: 'forfeit' });
});

test('powrót: celowe wyjście rozstrzyga od razu, także gdy rywal milczy', () => {
  // Rywal dłużej milczy, ale jeszcze może wrócić; potem to samo w trakcie czekania na drugiego.
  for (const ticks of [50, RETURN_TICKS - 2]) {
    const m = silentApart(5);
    quiet(m, ticks);
    m.leave(left(B));
    m.loop();
    assert.deepEqual(result(m), { winner: 'a', reason: 'forfeit' });
  }
});

test('powrót: cisza sprzed odliczania się nie liczy, gracz z poczekalni turnieju ma pełne 10 s', () => {
  for (const away of [false, true]) {
    const { m } = tournamentMatch();
    m.join(A);
    if (away) m.leave(cut(A));
    m.run(12, ['a']);
    m.join(B);
    m.run(10, ['a']);
    assert.equal(m.ended, false);
    m.join(again(A));
    m.run(5);
    assert.equal(m.ended, false);
    const late = tournamentMatch().m;
    late.join(A);
    late.run(12, ['a']);
    late.join(B);
    late.run(10.1, ['a']);
    assert.equal(result(late).winner, 'b');
  }
});

test('powrót: odliczanie po READY też zeruje ciszę', () => {
  const m = setup(ranked);
  m.join(A, B);
  m.loop([msg(A, OP.READY)]);
  m.run(3, ['a']);
  m.loop([msg(B, OP.READY)]);
  assert.equal(m.state.players.a.lastSeenTick, m.state.phaseStartTick);
});

test('SNAPSHOT dostaje tylko wracający, z planszą, wynikiem i czasem; nowy gracz go nie dostaje', () => {
  const m = fight('frenzy');
  assert.equal(only(m, OP.SNAPSHOT).length, 0);
  for (let i = 0; i < 50; i++) m.play([msg(A, OP.TAP, { n: 1 })], ['b']);
  m.join(again(B));
  const [snap, ...rest] = only(m, OP.SNAPSHOT);
  assert.equal(rest.length, 0);
  assert.deepEqual(snap.to, ['b']);
  assert.equal(snap.body.phase, 'fight');
  assert.equal(snap.body.seconds, 30);
  assert.equal(snap.body.leftMs, 25_000);
  assert.equal(snap.body.cells, m.state.board.cells.join(''));
  assert.deepEqual(snap.body.scores, [51, 1]);
  assert.deepEqual(snap.body.sides, { a: 1, b: 2 });
  assert.deepEqual(snap.body.pens, { a: 'hatch', b: 'hatch' });
  assert.equal(snap.body.moment, null);
  assert.equal(snap.body.rivalAway, false);
  assert.equal('combo' in snap.body, false);
});

test('SNAPSHOT w odliczaniu i w dogrywce Szału ma czas bieżącej fazy', () => {
  const m = setup(frenzy);
  m.join(A, B);
  m.run(1);
  m.join(again(B));
  assert.deepEqual([only(m, OP.SNAPSHOT)[0].body.phase, only(m, OP.SNAPSHOT)[0].body.leftMs], ['countdown', 2000]);
  const o = fight('frenzy');
  o.run(31);
  o.join(again(A));
  const { phase, leftMs } = only(o, OP.SNAPSHOT)[0].body;
  assert.equal(phase, 'overtime');
  assert.ok(leftMs > 13_000 && leftMs < 15_000);
});

for (const mode of ['moment', 'combo']) {
  test(`SNAPSHOT (${mode}): otwarty Moment z informacją o własnym tapie, bez przyszłych Momentów, ziarna i tapu rywala`, (t) => {
    t.mock.timers.enable({ apis: ['Date'], now: 1_000_000 });
    const m = fight(mode);
    const step = (messages: nkruntime.MatchMessage[] = []) => {
      t.mock.timers.tick(100);
      m.play(messages);
    };
    while (!only(m, OP.MOMENT).length) step();
    const open = only(m, OP.MOMENT)[0].body;
    m.join(again(A));
    assert.deepEqual(only(m, OP.SNAPSHOT)[0].body.moment, { ...open, tapped: false });
    while (Date.now() < open.perfectAt) step();
    step([msg(again(A), OP.TAP, { momentId: open.id, at: open.perfectAt })]);
    m.join({ ...A, sessionId: 'a-3' } as nkruntime.Presence);
    m.join(again(B));
    const [, mine, theirs] = only(m, OP.SNAPSHOT).map((s) => s.body);
    assert.equal(mine.moment.tapped, true);
    assert.equal(theirs.moment.tapped, false);
    assert.equal(mine.cells, m.state.board.cells.join(''));
    const secret = ['moments', 'seed', 'tapAt', 'final', 'streaks'];
    assert.ok(!secret.some((k) => k in mine || k in theirs));
    assert.deepEqual(Object.keys(theirs.moment).sort(), ['durationMs', 'id', 'perfectAt', 'power', 'startAt', 'tapped']);
    // Drugi tap po powrocie nic nie zmienia.
    m.loop([msg({ ...A, sessionId: 'a-3' } as nkruntime.Presence, OP.TAP, { momentId: open.id, at: Date.now() })]);
    assert.equal(m.state.players.a.tapAt[open.id], open.perfectAt);
    while (!only(m, OP.MOMENT_RESULT).length) step();
    m.join(again(B));
    const after = only(m, OP.SNAPSHOT).at(-1)!.body;
    assert.equal(after.moment, null, 'rozstrzygnięty Moment nie wraca');
    if (mode === 'combo') assert.deepEqual(after.combo, { A: 2, B: 1 });
    else assert.equal('combo' in after, false);
  });
}

test('SNAPSHOT w Finale podaje Moment Finału', (t) => {
  t.mock.timers.enable({ apis: ['Date'], now: 1_000_000 });
  const m = fight();
  while (m.phases().at(-1) !== 'final') {
    t.mock.timers.tick(100);
    m.play();
  }
  m.join(again(A));
  const { phase, moment } = only(m, OP.SNAPSHOT)[0].body;
  assert.deepEqual([phase, moment.id], ['final', 1000]);
});

test('RIVAL: raz po 3 s ciszy i raz po powrocie, tylko do rywala', () => {
  const m = fight();
  m.run(8, ['b']);
  assert.deepEqual(only(m, OP.RIVAL), [{ op: OP.RIVAL, body: { away: true }, to: ['a'] }]);
  m.join(again(B));
  m.run(3);
  assert.deepEqual(only(m, OP.RIVAL).map((s) => [s.body.away, s.to]), [[true, ['a']], [false, ['a']]]);
});

test('RIVAL: zerwane połączenie od razu, a wracający wie z SNAPSHOT, że rywala nie ma', () => {
  const m = fight();
  m.leave(cut(B));
  m.loop();
  assert.deepEqual(only(m, OP.RIVAL).map((s) => s.body), [{ away: true }]);
  m.join(again(A));
  assert.equal(only(m, OP.SNAPSHOT)[0].body.rivalAway, true);
});

test('powrót nie zostawia starego PING: spóźniona odpowiedź nie daje próbki RTT', () => {
  const m = fight();
  while (only(m, OP.PING).at(-1) !== m.sent.at(-1)) m.loop();
  const ping = m.sent.at(-1)!.body;
  const before = m.state.players.b.rttSamples.length;
  m.join(again(B));
  m.loop([msg(again(B), OP.PONG, ping)]);
  assert.equal(m.state.players.b.rttSamples.length, before);
});

test('faza ready bez zmian: bez RIVAL, SNAPSHOT i walkowera, rozłączenie i wyjście unieważniają mecz', () => {
  for (const gone of [cut(B), left(B)]) {
    const m = setup(ranked);
    m.join(A, B);
    m.run(4, ['b']);
    assert.equal(only(m, OP.RIVAL).length, 0);
    m.leave(gone);
    m.loop();
    assert.deepEqual(m.phases(), ['ready', 'dropped']);
    assert.equal(only(m, OP.SNAPSHOT).length + only(m, OP.RESULT).length, 0);
  }
});

test('poczekalnia turnieju bez zmian: celowe wyjście i powrót nie są walkowerem', () => {
  const { m } = tournamentMatch();
  m.join(A);
  m.leave(left(A));
  m.run(5);
  m.join(again(A));
  assert.equal(only(m, OP.SNAPSHOT).length, 0);
  m.join(B);
  m.run(5);
  assert.equal(m.ended, false);
  assert.deepEqual(m.phases(), ['countdown', 'fight']);
});

test('mecz z botem: gracz wraca, bot nigdy nie jest nieobecny, a cisza gracza to wygrana bota', () => {
  for (const [mode, bot] of [['moment', { botSigmaMs: '70' }], ['frenzy', { botTapsPerS: '1' }]] as const) {
    const m = fight(mode, { ...bot, players: JSON.stringify(['a']) }, [A]);
    m.run(5, ['a']);
    m.join(again(A));
    assert.equal(only(m, OP.SNAPSHOT)[0].body.rivalAway, false);
    m.run(2);
    assert.equal(m.ended, false);
    m.run(11, ['a']);
    assert.equal(only(m, OP.RIVAL).length, 0);
    assert.deepEqual(result(m), { winner: 'bot', reason: 'forfeit' });
  }
});
