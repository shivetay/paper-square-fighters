// Autorytatywna pętla meczu 1v1 dla Nakamy. Szczegóły: docs/02-architektura.md
import {
  applyTap,
  Board,
  Change,
  createBoard,
  isKnockedOut,
  opponent,
  Owner,
  PLAYER_A,
  PLAYER_B,
  score,
} from './board';

export const TICK_RATE = 10;
const COUNTDOWN_S = 3;
const FIGHT_S = 30;
const OVERTIME_S = 15;
const MAX_TAPS_PER_S = 15;
const DISCONNECT_GRACE_S = 5;

export const OP = { TAP: 1, STATE_DELTA: 2, PHASE: 3, RESULT: 4, REMATCH: 5 } as const;

type Phase = 'lobby' | 'countdown' | 'fight' | 'overtime' | 'end';

interface PlayerSlot {
  presence: nkruntime.Presence;
  side: Owner;
  tapTimes: number[]; // ticki przyjętych tapów (okno 1 s)
  pending: number;
  disconnectedAtTick: number | null;
}

interface State {
  board: Board;
  phase: Phase;
  phaseStartTick: number;
  players: { [userId: string]: PlayerSlot };
  private: boolean;
}

const send = (d: nkruntime.MatchDispatcher, op: number, data: unknown) =>
  d.broadcastMessage(op, JSON.stringify(data));

export const matchInit: nkruntime.MatchInitFunction<State> = (_ctx, _logger, _nk, params) => ({
  state: {
    board: createBoard(),
    phase: 'lobby',
    phaseStartTick: 0,
    players: {},
    private: params?.private === 'true',
  },
  tickRate: TICK_RATE,
  label: JSON.stringify({ mode: params?.private === 'true' ? 'challenge' : 'ranked' }),
});

export const matchJoinAttempt: nkruntime.MatchJoinAttemptFunction<State> = (
  _ctx, _logger, _nk, _d, _tick, state, presence,
) => {
  const known = state.players[presence.userId];
  const full = Object.keys(state.players).length >= 2;
  return { state, accept: !!known || !full };
};

export const matchJoin: nkruntime.MatchJoinFunction<State> = (_ctx, _logger, _nk, d, tick, state, presences) => {
  for (const p of presences) {
    const existing = state.players[p.userId];
    if (existing) {
      existing.presence = p;
      existing.disconnectedAtTick = null;
      continue;
    }
    const side = Object.keys(state.players).length === 0 ? PLAYER_A : PLAYER_B;
    state.players[p.userId] = { presence: p, side, tapTimes: [], pending: 0, disconnectedAtTick: null };
  }
  if (state.phase === 'lobby' && Object.keys(state.players).length === 2) {
    setPhase(d, tick, state, 'countdown');
  }
  return { state };
};

export const matchLeave: nkruntime.MatchLeaveFunction<State> = (_ctx, _logger, _nk, _d, tick, state, presences) => {
  for (const p of presences) {
    const slot = state.players[p.userId];
    if (slot) slot.disconnectedAtTick = tick;
  }
  return { state };
};

export const matchLoop: nkruntime.MatchLoopFunction<State> = (_ctx, _logger, _nk, d, tick, state, messages) => {
  const elapsed = (tick - state.phaseStartTick) / TICK_RATE;
  const slots = Object.values(state.players);

  // Walkower po zbyt długim rozłączeniu.
  for (const s of slots) {
    if (s.disconnectedAtTick !== null && (tick - s.disconnectedAtTick) / TICK_RATE > DISCONNECT_GRACE_S) {
      if (state.phase === 'lobby') return null;
      return finish(d, tick, state, opponent(s.side), 'forfeit');
    }
  }

  // Zbieranie tapów z limitem tempa.
  const fighting = state.phase === 'fight' || state.phase === 'overtime';
  for (const m of messages) {
    if (m.opCode !== OP.TAP || !fighting) continue;
    const s = state.players[m.sender.userId];
    if (!s || s.disconnectedAtTick !== null) continue;
    s.tapTimes = s.tapTimes.filter((t) => tick - t < TICK_RATE);
    if (s.tapTimes.length < MAX_TAPS_PER_S) {
      s.tapTimes.push(tick);
      s.pending++;
    }
  }

  if (state.phase === 'countdown' && elapsed >= COUNTDOWN_S) setPhase(d, tick, state, 'fight');
  if (fighting) {
    const changes = resolveTaps(state, slots);
    if (changes.length) {
      send(d, OP.STATE_DELTA, {
        t: tick,
        changes,
        scores: [score(state.board, PLAYER_A), score(state.board, PLAYER_B)],
      });
    }
    for (const side of [PLAYER_A, PLAYER_B] as Owner[]) {
      if (isKnockedOut(state.board, side)) return finish(d, tick, state, opponent(side), 'ko');
    }
    if (state.phase === 'fight' && elapsed >= FIGHT_S) setPhase(d, tick, state, 'overtime');
    else if (state.phase === 'overtime' && elapsed >= OVERTIME_S) {
      const a = score(state.board, PLAYER_A);
      const b = score(state.board, PLAYER_B);
      return finish(d, tick, state, a === b ? 0 : a > b ? PLAYER_A : PLAYER_B, a === b ? 'draw' : 'cells');
    }
  }
  return { state };
};

/** Przeplata tapy obu graczy; zaczyna ten, kto ma ich mniej w tym ticku. */
function resolveTaps(state: State, slots: PlayerSlot[]): Change[] {
  const perTap = state.phase === 'overtime' ? 2 : 1;
  const order = [...slots].sort((a, b) => a.pending - b.pending || Math.random() - 0.5);
  const changes: Change[] = [];
  while (order.some((s) => s.pending > 0)) {
    for (const s of order) {
      if (s.pending <= 0) continue;
      s.pending--;
      for (let i = 0; i < perTap; i++) changes.push(...applyTap(state.board, s.side));
    }
  }
  return changes;
}

function setPhase(d: nkruntime.MatchDispatcher, tick: number, state: State, phase: Phase) {
  state.phase = phase;
  state.phaseStartTick = tick;
  const durations: { [k in Phase]?: number } = { countdown: COUNTDOWN_S, fight: FIGHT_S, overtime: OVERTIME_S };
  send(d, OP.PHASE, { phase, seconds: durations[phase] ?? 0 });
}

function finish(d: nkruntime.MatchDispatcher, tick: number, state: State, winner: Owner, reason: string) {
  setPhase(d, tick, state, 'end');
  const winnerId = Object.keys(state.players).find((id) => state.players[id].side === winner) ?? null;
  // TODO etap 2: aktualizacja Glicko-2 i leaderboardów (tylko gdy !state.private).
  send(d, OP.RESULT, { winner: winnerId, reason });
  return null; // kończy mecz
}

export const matchTerminate: nkruntime.MatchTerminateFunction<State> = (_c, _l, _n, _d, _t, state) => ({ state });
export const matchSignal: nkruntime.MatchSignalFunction<State> = (_c, _l, _n, _d, _t, state) => ({ state });
