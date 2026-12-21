import { test } from 'node:test';
import assert from 'node:assert/strict';
import { LOBBY_TIMEOUT_S, matchInit, matchJoin, matchLeave, matchLoop, OP, READY_S, TICK_RATE } from '../src/match';

// Atrapy Nakamy: dyspozytor zapisuje rozesłane wiadomości, nk tylko dekoduje bajty.
interface Sent {
  op: number;
  body: any;
}

const nk = { binaryToString: (b: ArrayBuffer) => Buffer.from(b).toString() } as unknown as nkruntime.Nakama;
const ctx = {} as nkruntime.Context;
const log = {} as nkruntime.Logger;

const pres = (userId: string) => ({ userId, sessionId: `s-${userId}`, username: userId, node: 'n' }) as nkruntime.Presence;
const msg = (p: nkruntime.Presence, opCode: number, body: unknown = {}) =>
  ({ sender: p, opCode, data: new TextEncoder().encode(JSON.stringify(body)).buffer }) as unknown as nkruntime.MatchMessage;

function setup(params: { [k: string]: string }) {
  const sent: Sent[] = [];
  const d = {
    broadcastMessage: (op: number, data: string) => sent.push({ op, body: JSON.parse(data) }),
  } as unknown as nkruntime.MatchDispatcher;
  let state: any = matchInit(ctx, log, nk, params).state;
  let tick = 1;
  let ended = false;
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
    join: (...ps: nkruntime.Presence[]) => (state = matchJoin(ctx, log, nk, d, tick, state, ps).state),
    leave: (...ps: nkruntime.Presence[]) => (state = matchLeave(ctx, log, nk, d, tick, state, ps).state),
    /** Jeden tick pętli meczu z podanymi wiadomościami. */
    loop: (messages: nkruntime.MatchMessage[] = []) => {
      tick++;
      const r = matchLoop(ctx, log, nk, d, tick, state, messages);
      if (r === null) ended = true;
      else state = r.state;
    },
    /** Pętla przez [seconds] sekund bez wiadomości albo do końca meczu. */
    run: function (seconds: number) {
      for (let i = 0; i < seconds * TICK_RATE && !ended; i++) this.loop();
    },
  };
}

const ranked = { private: 'false', mode: 'moment', players: JSON.stringify(['a', 'b']) };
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
