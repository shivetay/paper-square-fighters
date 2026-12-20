// Autorytatywna pętla meczu 1v1 dla Nakamy. Szczegóły: docs/02-architektura.md
// Tryb "moment" (domyślny, v1): wzrost automatyczny + pojedyncze tapy w Momentach.
// Tryb "frenzy" (Szał, później): ciągłe tapowanie, jeden tap = jedna kratka.
import {
  Board,
  Change,
  claimMany,
  createBoard,
  grow,
  isKnockedOut,
  opponent,
  Owner,
  PLAYER_A,
  PLAYER_B,
  score,
} from './board';
import { GRADE_WINDOWS, gradeTap, MomentSpec, resolveMoment, schedule } from './moment';

export const TICK_RATE = 10;
const TICK_MS = 1000 / TICK_RATE;
const COUNTDOWN_S = 3;
const FIGHT_S = 30;
const DISCONNECT_GRACE_S = 5;

// Moment
const GROWTH_EVERY_MS = 600;
const ANNOUNCE_AHEAD_MS = 500; // zapowiedź Momentu przed startem okręgu
const TRANSPORT_MARGIN_MS = 250; // czekamy na spóźnione pakiety
const FINAL_DURATION_MS = 1200;

// Szał
const FRENZY_OVERTIME_S = 15;
const MAX_TAPS_PER_S = 15;

export const OP = {
  TAP: 1,
  STATE_DELTA: 2,
  PHASE: 3,
  RESULT: 4,
  REMATCH: 5,
  SYNC: 6,
  MOMENT: 7,
  MOMENT_RESULT: 8,
} as const;

type Mode = 'moment' | 'frenzy';
type Phase = 'lobby' | 'countdown' | 'fight' | 'final' | 'overtime' | 'end';

interface PlayerSlot {
  presence: nkruntime.Presence | null; // null = bot na serwerze
  side: Owner;
  disconnectedAtTick: number | null;
  // Moment: czas tapu (ms zegara serwera) dla bieżącego Momentu
  tapAt: { [momentId: number]: number };
  // Szał
  tapTimes: number[];
  pending: number;
}

interface State {
  mode: Mode;
  board: Board;
  phase: Phase;
  phaseStartTick: number;
  fightStartMs: number; // Date.now() na starcie walki
  lastGrowthMs: number;
  moments: MomentSpec[]; // czasy względem fightStartMs
  nextAnnounce: number; // indeks w moments
  nextResolve: number;
  final: MomentSpec | null;
  players: { [userId: string]: PlayerSlot };
  private: boolean;
  botSigmaMs: number | null; // mecz z botem: odchylenie tapu bota w ms
}

/** Identyfikator bota w state.players i w RESULT.winner. */
export const BOT_ID = 'bot';

type Ctx = nkruntime.Context;
type Log = nkruntime.Logger;
type Nk = nkruntime.Nakama;
type Disp = nkruntime.MatchDispatcher;
type Pres = nkruntime.Presence;

const send = (d: Disp, op: number, data: unknown, to?: Pres[]) =>
  d.broadcastMessage(op, JSON.stringify(data), to ?? null);

const newSlot = (presence: Pres | null, side: Owner): PlayerSlot =>
  ({ presence, side, disconnectedAtTick: null, tapAt: {}, tapTimes: [], pending: 0 });

// Nakama (JS) wymaga, by handlery były nazwanymi funkcjami najwyższego poziomu.
export function matchInit(_ctx: Ctx, _logger: Log, _nk: Nk, params: { [key: string]: string }) {
  const mode: Mode = params?.mode === 'frenzy' ? 'frenzy' : 'moment';
  const seed = Math.floor(Math.random() * 2 ** 31);
  const sigma = Number(params?.botSigmaMs);
  const state: State = {
    mode,
    board: createBoard(),
    phase: 'lobby',
    phaseStartTick: 0,
    fightStartMs: 0,
    lastGrowthMs: 0,
    moments: mode === 'moment' ? schedule(seed) : [],
    nextAnnounce: 0,
    nextResolve: 0,
    final: null,
    players: {},
    private: params?.private === 'true',
    botSigmaMs: mode === 'moment' && sigma > 0 ? sigma : null,
  };
  // Bot zajmuje górę planszy (B), człowiek dołącza jako A.
  if (state.botSigmaMs) state.players[BOT_ID] = newSlot(null, PLAYER_B);
  const kind = state.botSigmaMs ? 'bot' : state.private ? 'challenge' : 'ranked';
  return { state, tickRate: TICK_RATE, label: JSON.stringify({ mode, kind }) };
}

export function matchJoinAttempt(_ctx: Ctx, _logger: Log, _nk: Nk, _d: Disp, _tick: number, state: State, presence: Pres) {
  const known = state.players[presence.userId];
  const full = Object.keys(state.players).length >= 2;
  return { state, accept: !!known || !full };
}

export function matchJoin(_ctx: Ctx, _logger: Log, _nk: Nk, d: Disp, tick: number, state: State, presences: Pres[]) {
  for (const p of presences) {
    const existing = state.players[p.userId];
    if (existing) {
      existing.presence = p;
      existing.disconnectedAtTick = null;
      continue;
    }
    const taken = Object.values(state.players).map((s) => s.side);
    state.players[p.userId] = newSlot(p, taken.indexOf(PLAYER_A) < 0 ? PLAYER_A : PLAYER_B);
  }
  if (state.phase === 'lobby' && Object.keys(state.players).length === 2) {
    setPhase(d, tick, state, 'countdown');
  }
  return { state };
}

export function matchLeave(_ctx: Ctx, _logger: Log, _nk: Nk, _d: Disp, tick: number, state: State, presences: Pres[]) {
  for (const p of presences) {
    const slot = state.players[p.userId];
    if (slot) slot.disconnectedAtTick = tick;
  }
  return { state };
}

export function matchLoop(_ctx: Ctx, _logger: Log, nk: Nk, d: Disp, tick: number, state: State, messages: nkruntime.MatchMessage[]) {
  const now = Date.now();
  const elapsedS = (tick - state.phaseStartTick) / TICK_RATE;
  const slots = Object.values(state.players);

  // Walkower po zbyt długim rozłączeniu.
  for (const s of slots) {
    if (s.disconnectedAtTick !== null && (tick - s.disconnectedAtTick) / TICK_RATE > DISCONNECT_GRACE_S) {
      if (state.phase === 'lobby') return null;
      return finish(d, tick, state, opponent(s.side), 'forfeit');
    }
  }

  for (const m of messages) {
    const s = state.players[m.sender.userId];
    if (!s) continue;
    if (m.opCode === OP.SYNC) {
      // Synchronizacja zegara (NTP): odsyłamy czas klienta i czas serwera.
      const body = parse(nk, m.data);
      send(d, OP.SYNC, { c: body?.c, s: now }, [m.sender]);
    } else if (m.opCode === OP.TAP && s.disconnectedAtTick === null) {
      if (state.mode === 'moment') acceptMomentTap(state, s, parse(nk, m.data), now);
      else acceptFrenzyTap(s, tick);
    }
  }

  if (state.phase === 'countdown' && elapsedS >= COUNTDOWN_S) {
    setPhase(d, tick, state, 'fight');
    state.fightStartMs = now;
    state.lastGrowthMs = now;
  }

  if (state.mode === 'moment') return loopMoment(d, tick, state, now);
  return loopFrenzy(d, tick, state, slots, elapsedS);
}

// ---------- Tryb Moment ----------

function abs(state: State, m: MomentSpec) {
  return { startAt: state.fightStartMs + m.startAt, perfectAt: state.fightStartMs + m.perfectAt };
}

function acceptMomentTap(state: State, s: PlayerSlot, body: any, now: number) {
  const id = Number(body?.momentId);
  const at = Number(body?.at);
  if (!id || !isFinite(at) || s.tapAt[id] !== undefined) return; // jeden tap na Moment
  // Wiarygodność: tap nie z przyszłości i nie starszy niż 1 s.
  // TODO etap 2: zawęzić do zmierzonego RTT gracza (docs/02-architektura.md#moment-w-sieci).
  if (at > now + 50 || at < now - 1000) return;
  s.tapAt[id] = at;
}

function loopMoment(d: nkruntime.MatchDispatcher, tick: number, state: State, now: number) {
  if (state.phase !== 'fight' && state.phase !== 'final') return { state };
  const changes: Change[] = [];
  const t = now - state.fightStartMs;

  if (state.phase === 'fight') {
    // Zapowiedź kolejnego Momentu z wyprzedzeniem.
    const next = state.moments[state.nextAnnounce];
    if (next && t >= next.startAt - ANNOUNCE_AHEAD_MS) {
      announce(d, state, next);
      state.nextAnnounce++;
    }
    // Wzrost automatyczny, wstrzymany w trakcie Momentu.
    const active = state.moments.some((m) => t >= m.startAt && t <= m.perfectAt + GRADE_WINDOWS.ok);
    if (active) state.lastGrowthMs = now;
    while (now - state.lastGrowthMs >= GROWTH_EVERY_MS) {
      state.lastGrowthMs += GROWTH_EVERY_MS;
      changes.push(...grow(state.board, PLAYER_A), ...grow(state.board, PLAYER_B));
    }
  }

  // Rozstrzygnięcie Momentów, których okno odbioru minęło.
  const pending = state.phase === 'final' && state.final ? [state.final] : state.moments.slice(state.nextResolve);
  for (const m of pending) {
    if (t < m.perfectAt + GRADE_WINDOWS.ok + TRANSPORT_MARGIN_MS) break;
    const winnerSide = resolveAndApply(d, state, m, changes);
    if (state.phase === 'final') {
      broadcastDelta(d, tick, state, changes);
      return finish(d, tick, state, winnerSide, winnerSide ? 'final' : 'draw');
    }
    state.nextResolve++;
  }

  broadcastDelta(d, tick, state, changes);
  for (const side of [PLAYER_A, PLAYER_B] as Owner[]) {
    if (isKnockedOut(state.board, side)) return finish(d, tick, state, opponent(side), 'ko');
  }

  if (state.phase === 'fight' && t >= FIGHT_S * 1000 && state.nextResolve >= state.moments.length) {
    const a = score(state.board, PLAYER_A);
    const b = score(state.board, PLAYER_B);
    if (a !== b) return finish(d, tick, state, a > b ? PLAYER_A : PLAYER_B, 'cells');
    // Remis w kratkach: Finał, jeden Moment rozstrzyga mecz.
    setPhase(d, tick, state, 'final');
    const startAt = t + ANNOUNCE_AHEAD_MS;
    state.final = { id: 1000, startAt, perfectAt: startAt + FINAL_DURATION_MS, multiplier: 1 };
    announce(d, state, state.final);
  }
  return { state };
}

function announce(d: nkruntime.MatchDispatcher, state: State, m: MomentSpec) {
  const a = abs(state, m);
  const bot = state.players[BOT_ID];
  if (bot && state.botSigmaMs) bot.tapAt[m.id] = a.perfectAt + Math.round(gauss() * state.botSigmaMs);
  send(d, OP.MOMENT, { id: m.id, startAt: a.startAt, perfectAt: a.perfectAt, durationMs: m.perfectAt - m.startAt, power: m.multiplier });
}

/** Ocenia tapy, stosuje wynik na planszy, rozsyła MOMENT_RESULT. Zwraca stronę zwycięzcy albo 0. */
function resolveAndApply(d: nkruntime.MatchDispatcher, state: State, m: MomentSpec, changes: Change[]): Owner {
  const spec = { ...m, ...abs(state, m) };
  const bySide = (side: Owner) => Object.values(state.players).find((s) => s.side === side)!;
  const a = gradeTap(spec, bySide(PLAYER_A)?.tapAt[m.id] ?? null);
  const b = gradeTap(spec, bySide(PLAYER_B)?.tapAt[m.id] ?? null);
  const out = resolveMoment(spec, a, b);
  const winnerSide: Owner = out.winner === null ? 0 : out.winner === 0 ? PLAYER_A : PLAYER_B;
  if (winnerSide) changes.push(...claimMany(state.board, winnerSide, out.cells));
  if (out.bonus[0]) changes.push(...claimMany(state.board, PLAYER_A, out.bonus[0]));
  if (out.bonus[1]) changes.push(...claimMany(state.board, PLAYER_B, out.bonus[1]));
  send(d, OP.MOMENT_RESULT, {
    id: m.id,
    grades: { A: a.grade, B: b.grade },
    offsets: { A: a.offset, B: b.offset },
    winner: winnerSide,
    cells: out.cells,
  });
  return winnerSide;
}

// ---------- Tryb Szał ----------

function acceptFrenzyTap(s: PlayerSlot, tick: number) {
  s.tapTimes = s.tapTimes.filter((t) => tick - t < TICK_RATE);
  if (s.tapTimes.length < MAX_TAPS_PER_S) {
    s.tapTimes.push(tick);
    s.pending++;
  }
}

function loopFrenzy(d: nkruntime.MatchDispatcher, tick: number, state: State, slots: PlayerSlot[], elapsedS: number) {
  const fighting = state.phase === 'fight' || state.phase === 'overtime';
  if (!fighting) {
    slots.forEach((s) => (s.pending = 0)); // tapy przed startem nie liczą się
    return { state };
  }
  const perTap = state.phase === 'overtime' ? 2 : 1;
  // Przeplatanie tapów: zaczyna ten, kto ma ich mniej w tym ticku.
  const order = [...slots].sort((a, b) => a.pending - b.pending || Math.random() - 0.5);
  const changes: Change[] = [];
  while (order.some((s) => s.pending > 0)) {
    for (const s of order) {
      if (s.pending <= 0) continue;
      s.pending--;
      changes.push(...claimMany(state.board, s.side, perTap));
    }
  }
  broadcastDelta(d, tick, state, changes);
  for (const side of [PLAYER_A, PLAYER_B] as Owner[]) {
    if (isKnockedOut(state.board, side)) return finish(d, tick, state, opponent(side), 'ko');
  }
  if (state.phase === 'fight' && elapsedS >= FIGHT_S) setPhase(d, tick, state, 'overtime');
  else if (state.phase === 'overtime' && elapsedS >= FRENZY_OVERTIME_S) {
    const a = score(state.board, PLAYER_A);
    const b = score(state.board, PLAYER_B);
    return finish(d, tick, state, a === b ? 0 : a > b ? PLAYER_A : PLAYER_B, a === b ? 'draw' : 'cells');
  }
  return { state };
}

// ---------- Wspólne ----------

function parse(nk: nkruntime.Nakama, data: ArrayBuffer): any {
  try {
    return JSON.parse(nk.binaryToString(data));
  } catch (e) {
    return null;
  }
}

function broadcastDelta(d: nkruntime.MatchDispatcher, tick: number, state: State, changes: Change[]) {
  if (!changes.length) return;
  send(d, OP.STATE_DELTA, {
    t: tick * TICK_MS,
    changes,
    scores: [score(state.board, PLAYER_A), score(state.board, PLAYER_B)],
  });
}

function setPhase(d: nkruntime.MatchDispatcher, tick: number, state: State, phase: Phase) {
  state.phase = phase;
  state.phaseStartTick = tick;
  const durations: { [k in Phase]?: number } = { countdown: COUNTDOWN_S, fight: FIGHT_S, overtime: FRENZY_OVERTIME_S };
  // sides: kto gra którą stroną (1 = A, baza na dole; 2 = B), żeby klient obrócił planszę.
  const sides: { [userId: string]: Owner } = {};
  for (const id of Object.keys(state.players)) sides[id] = state.players[id].side;
  send(d, OP.PHASE, { phase, seconds: durations[phase] ?? 0, sides, now: Date.now() });
}

/** Rozkład normalny (Box-Muller) dla precyzji bota. */
function gauss() {
  return Math.sqrt(-2 * Math.log(1 - Math.random())) * Math.cos(2 * Math.PI * Math.random());
}

function finish(d: nkruntime.MatchDispatcher, tick: number, state: State, winner: Owner, reason: string) {
  setPhase(d, tick, state, 'end');
  const winnerId = Object.keys(state.players).find((id) => state.players[id].side === winner) ?? null;
  // TODO etap 2: aktualizacja Glicko-2 i leaderboardów (tylko gdy !state.private), osobno dla trybu.
  send(d, OP.RESULT, { winner: winnerId, reason });
  return null; // kończy mecz
}

export function matchTerminate(_c: Ctx, _l: Log, _n: Nk, _d: Disp, _t: number, state: State, _grace: number) {
  return { state };
}
export function matchSignal(_c: Ctx, _l: Log, _n: Nk, _d: Disp, _t: number, state: State, _data: string) {
  return { state };
}
