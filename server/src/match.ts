// Autorytatywna pętla meczu 1v1 dla Nakamy. Szczegóły: docs/02-architektura.md
// Tryb "moment" (domyślny, v1): wzrost automatyczny + pojedyncze tapy w Momentach.
// Tryb "combo" (ADR 0019): Moment z mnożnikiem za serię PERFECTÓW na większej planszy.
// Tryb "frenzy" (Szał, ADR 0009 i 0020): ciągłe tapowanie, jeden tap = jedna kratka.
import { awardGroupPoints } from './group_ranking';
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
import { COMBO_GROWTH_EVERY_MS, comboBoard, comboNext, comboSchedule, resolveCombo } from './combo';
import { DEFAULT_LOOK, MatchLook, readMatchLook } from './cosmetics';
import { chargeMatch, energyEnabled } from './energy';
import { Clash, FRENZY_OVERTIME_MS, frenzyBotTaps, frenzyFirst, frenzyTick, frenzyVerdict } from './frenzy';
import { GRADE_WINDOWS, gradeTap, MomentSpec, resolveMoment, schedule } from './moment';
import { awardRankedPoints, MatchKind, matchKind, Mode, parseMode, PointsResult } from './ranking';
import {
  allowEmote,
  allowFrenzyTaps,
  allowMessage,
  evenPacing,
  FRENZY_MAX_MESSAGES_PER_S,
  frenzyTapCount,
  PACING_WINDOW,
  rttEstimate,
  validTap,
} from './tap';
import { reportPair } from './tournament';

export const TICK_RATE = 10;
const TICK_MS = 1000 / TICK_RATE;
const COUNTDOWN_S = 3;
export const READY_S = 5; // mecz z matchmakera: tyle czasu na „Gotowy!”
export const LOBBY_TIMEOUT_S = 10; // sparowany gracz nie wszedł do meczu
export const TOURNAMENT_JOIN_S = 15; // turniej: tyle czasu na wejście do meczu, potem awansuje ten, kto jest
export const ROOM_JOIN_S = 15; // pokój wyzwania: potem mecz znika, a kto wszedł, wraca do pokoju (ADR 0029)
const FIGHT_S = 30;
const RETURN_S = 10; // tyle ciszy gracza kończy mecz walkowerem (ADR 0031)
const AWAY_AFTER_S = 3; // po takiej ciszy rywal widzi, że gracz stracił połączenie
/** PresenceReasonLeave: gracz sam wyszedł z meczu. Stała z typów Nakamy nie istnieje w działającym module. */
const REASON_LEAVE = 3;

// Moment
const GROWTH_EVERY_MS = 600;
const ANNOUNCE_AHEAD_MS = 500; // zapowiedź Momentu przed startem okręgu
const TRANSPORT_MARGIN_MS = 250; // czekamy na spóźnione pakiety
const FINAL_DURATION_MS = 1200;

export const OP = {
  TAP: 1,
  STATE_DELTA: 2,
  PHASE: 3,
  RESULT: 4,
  REMATCH: 5,
  SYNC: 6,
  MOMENT: 7,
  MOMENT_RESULT: 8,
  PING: 9, // serwer → klient {s}: pomiar RTT po stronie serwera
  PONG: 10, // klient → serwer {s}: odpowiedź od razu po PING
  READY: 11, // klient → serwer bez treści: „Gotowy!”; serwer → klienci {ready: userId[]}
  EMOTE: 12, // klient → serwer {emote}; serwer → tylko rywal {emote}
  SNAPSHOT: 13, // serwer → tylko wracający gracz: pełny stan meczu (ADR 0031)
  RIVAL: 14, // serwer → tylko rywal {away}: gracz stracił połączenie albo wrócił
} as const;

type Phase = 'lobby' | 'ready' | 'countdown' | 'fight' | 'final' | 'overtime' | 'end' | 'dropped';

interface PlayerSlot {
  presence: nkruntime.Presence | null; // null = bot na serwerze
  side: Owner;
  disconnectedAtTick: number | null;
  lastSeenTick: number; // ostatnia wiadomość z bieżącej sesji, nie wcześniej niż start odliczania
  left: boolean; // sam wyszedł z rozpoczętego meczu albo z poczekalni pokoju
  away: boolean; // stan podany rywalowi w RIVAL
  ready: boolean; // potwierdził gotowość (tylko mecz z matchmakera)
  // Moment: czas tapu (ms zegara serwera) dla bieżącego Momentu
  tapAt: { [momentId: number]: number };
  // Szał (czasy w ms zegara ticków: tick * TICK_MS)
  tapTimes: number[]; // przyjęte tapy w oknie 1 s
  tapMsgTimes: number[]; // wiadomości TAP: osobny limit
  pending: number; // tapy do rozliczenia w tym ticku
  paceAt: number[]; // ostatnie niepuste paczki: czas i liczba tapów (flaga zbyt równego tapowania)
  paceN: number[];
  flagged: boolean;
  botCarry: number; // bot: ułamek tapu z poprzednich ticków
  // Limit wiadomości i pomiar RTT (server/src/tap.ts)
  msgTimes: number[];
  rttSamples: number[];
  pingSentAt: number | null;
  // Kosmetyki (ADR 0022): odczytane raz przy wejściu do meczu
  look: MatchLook;
  emoteTimes: number[];
}

interface State {
  mode: Mode;
  seed: number; // ziarno meczu: harmonogram Momentów, kolejność tapów w Szale
  board: Board;
  clash: Clash; // Szał: czy kartka była już pełna i idą szpice
  phase: Phase;
  phaseStartTick: number;
  fightStartTick: number;
  fightStartMs: number; // Date.now() na starcie walki
  lastGrowthMs: number;
  moments: MomentSpec[]; // czasy względem fightStartMs
  nextAnnounce: number; // indeks w moments
  nextResolve: number;
  final: MomentSpec | null;
  streaks: [number, number]; // Combo: serie PERFECTÓW stron A i B
  players: { [userId: string]: PlayerSlot };
  private: boolean;
  kind: MatchKind; // 'ranked' (matchmaker) daje punkty globalne, 'group' punkty grupy, reszta żadnych
  tournament: boolean; // mecz pary z drabinki turnieju: wynik wraca do turnieju grupy [groupId]
  room: boolean; // mecz z pokoju wyzwania: poczekalnia ma limit czasu
  groupId: string; // grupa, w której toczy się mecz; pusta = żadna
  botSigmaMs: number | null; // mecz z botem w Momencie i Combo: odchylenie tapu bota w ms
  botTapsPerS: number | null; // mecz z botem w Szale: tempo bota
  openMomentId: number | null; // ogłoszony, jeszcze nierozstrzygnięty Moment: tylko dla niego tap się liczy
  allowed: string[]; // userId, które mogą dołączyć; pusta = nikt
  readyCheck: boolean; // mecz z matchmakera: przed odliczaniem obaj potwierdzają gotowość
}

/** Identyfikator bota w state.players i w RESULT.winner. */
export const BOT_ID = 'bot';

type Ctx = nkruntime.Context;
type Log = nkruntime.Logger;
type Nk = nkruntime.Nakama;
type Disp = nkruntime.MatchDispatcher;
type Pres = nkruntime.Presence;
/** Kontekst Nakamy potrzebny w `finish` do zapisu rankingu. */
interface Env {
  ctx: Ctx;
  logger: Log;
  nk: Nk;
}

const send = (d: Disp, op: number, data: unknown, to?: Pres[]) =>
  d.broadcastMessage(op, JSON.stringify(data), to ?? null);

const newSlot = (presence: Pres | null, side: Owner, tick = 0, look: MatchLook = DEFAULT_LOOK): PlayerSlot =>
  ({
    presence, side, disconnectedAtTick: null, lastSeenTick: tick, left: false, away: false, ready: false, tapAt: {},
    tapTimes: [], tapMsgTimes: [], pending: 0, paceAt: [], paceN: [], flagged: false, botCarry: 0,
    msgTimes: [], rttSamples: [], pingSentAt: null, look, emoteTimes: [],
  });

/** Kosmetyki nie mogą zatrzymać meczu: przy błędzie odczytu gracz ma darmowe. */
function lookOf(nk: Nk, logger: Log, userId: string): MatchLook {
  try {
    return readMatchLook(nk, userId);
  } catch (e) {
    logger.warn('Kosmetyki: błąd odczytu, w meczu darmowe');
    return DEFAULT_LOOK;
  }
}

// Nakama (JS) wymaga, by handlery były nazwanymi funkcjami najwyższego poziomu.
export function matchInit(_ctx: Ctx, _logger: Log, _nk: Nk, params: { [key: string]: string }) {
  const mode = parseMode(params?.mode);
  const seed = Math.floor(Math.random() * 2 ** 31);
  const sigma = Number(params?.botSigmaMs);
  const rate = Number(params?.botTapsPerS);
  const state: State = {
    mode,
    seed,
    board: mode === 'combo' ? comboBoard() : createBoard(),
    clash: { on: false },
    phase: 'lobby',
    phaseStartTick: 0,
    fightStartTick: 0,
    fightStartMs: 0,
    lastGrowthMs: 0,
    moments: mode === 'frenzy' ? [] : mode === 'combo' ? comboSchedule(seed) : schedule(seed),
    nextAnnounce: 0,
    nextResolve: 0,
    final: null,
    streaks: [0, 0],
    players: {},
    private: params?.private === 'true',
    kind: 'ranked',
    tournament: params?.tournament === 'true',
    room: params?.room === 'true',
    groupId: params?.group ?? '',
    botSigmaMs: mode !== 'frenzy' && sigma > 0 ? sigma : null,
    botTapsPerS: mode === 'frenzy' && rate > 0 ? rate : null,
    openMomentId: null,
    allowed: parseAllowed(params?.players),
    readyCheck: false,
  };
  const vsBot = state.botSigmaMs !== null || state.botTapsPerS !== null;
  // Potwierdzenie gotowości tylko w meczu z matchmakera (dwóch ludzi), nie z botem, nie w wyzwaniu i nie w grupie.
  state.readyCheck = !state.private && !vsBot && !state.groupId;
  // Bot zajmuje górę planszy (B), człowiek dołącza jako A.
  if (vsBot) state.players[BOT_ID] = newSlot(null, PLAYER_B);
  state.kind = matchKind(state.private, vsBot, state.groupId !== '');
  return { state, tickRate: TICK_RATE, label: JSON.stringify({ mode, kind: state.kind }) };
}

function parseAllowed(players: string | undefined): string[] {
  try {
    const ids = JSON.parse(players || '[]');
    return Array.isArray(ids) ? ids.filter((id): id is string => typeof id === 'string') : [];
  } catch (e) {
    return [];
  }
}

export function matchJoinAttempt(_ctx: Ctx, _logger: Log, _nk: Nk, _d: Disp, _tick: number, state: State, presence: Pres) {
  const known = state.players[presence.userId];
  if (known) return { state, accept: true }; // powrót po rozłączeniu
  if (state.allowed.indexOf(presence.userId) < 0) {
    return { state, accept: false, rejectMessage: 'mecz dla innych graczy' };
  }
  const full = Object.keys(state.players).length >= 2;
  return { state, accept: !full };
}

export function matchJoin(_ctx: Ctx, logger: Log, nk: Nk, d: Disp, tick: number, state: State, presences: Pres[]) {
  for (const p of presences) {
    const existing = state.players[p.userId];
    if (existing) {
      existing.presence = p;
      existing.disconnectedAtTick = null;
      existing.lastSeenTick = tick;
      existing.pingSentAt = null; // odpowiedź na PING sprzed przerwy dałaby fałszywe RTT
      if (started(state)) sendSnapshot(d, tick, state, existing, p);
      continue;
    }
    const taken = Object.values(state.players).map((s) => s.side);
    state.players[p.userId] = newSlot(p, taken.indexOf(PLAYER_A) < 0 ? PLAYER_A : PLAYER_B, tick, lookOf(nk, logger, p.userId));
  }
  if (state.phase === 'lobby' && Object.keys(state.players).length === 2) {
    setPhase(d, tick, state, state.readyCheck ? 'ready' : 'countdown');
  }
  return { state };
}

/** Mecz trwa: od startu odliczania do wyniku. Przed odliczaniem rozłączenie unieważnia mecz (ADR 0006, 0015). */
const started = (state: State) => ['countdown', 'fight', 'final', 'overtime'].indexOf(state.phase) >= 0;

const roomLobby = (state: State) => state.room && state.phase === 'lobby';

/** Slot gracza, o ile [p] to jego bieżąca sesja. */
function currentSlot(state: State, p: Pres): PlayerSlot | null {
  const s = state.players[p.userId];
  return s?.presence?.sessionId === p.sessionId ? s : null;
}

export function matchLeave(_ctx: Ctx, _logger: Log, _nk: Nk, _d: Disp, tick: number, state: State, presences: Pres[]) {
  for (const p of presences) {
    // Nakama zamyka martwe gniazdo z opóźnieniem: gracz mógł już wrócić nową sesją.
    const slot = currentSlot(state, p);
    if (!slot) continue;
    slot.disconnectedAtTick = tick;
    // Number: Nakama podaje `reason` jako obiekt opakowujący liczbę, więc samo === nigdy nie pasuje.
    if (Number(p.reason) === REASON_LEAVE && (started(state) || roomLobby(state))) slot.left = true;
  }
  return { state };
}

export function matchLoop(ctx: Ctx, logger: Log, nk: Nk, d: Disp, tick: number, state: State, messages: nkruntime.MatchMessage[]) {
  const now = Date.now();
  const env: Env = { ctx, logger, nk };
  const elapsed = () => (tick - state.phaseStartTick) / TICK_RATE;
  const slots = Object.values(state.players);

  // Mecz z matchmakera przepada bez wyniku, gdy sparowany gracz nie wszedł albo wyszedł przed startem.
  // Do kolejki wraca ten, kto został.
  if (state.readyCheck && (state.phase === 'lobby' || state.phase === 'ready')) {
    const gone = slots.some((s) => s.disconnectedAtTick !== null);
    if (gone || (state.phase === 'lobby' && elapsed() >= LOBBY_TIMEOUT_S)) {
      return drop(d, tick, state, (s) => s.disconnectedAtTick === null);
    }
  }

  // Turniej: kto nie wszedł na czas, odpada, a rywal awansuje bez punktów, bo mecz się nie odbył.
  // Do tego czasu pętla działa zwykłym torem, żeby czekający zsynchronizował zegar i miał zmierzony RTT.
  const waiting = state.tournament && state.phase === 'lobby';
  if (waiting && elapsed() >= TOURNAMENT_JOIN_S) {
    const present = Object.keys(state.players).filter((id) => state.players[id].disconnectedAtTick === null);
    const winner = present.length === 1 ? present[0] : null;
    reportPair(nk, logger, state.groupId, ctx.matchId ?? '', { winner, end: 'no_show', scores: null, gained: 0 }, now);
    return drop(d, tick, state, () => false);
  }

  // Pokój: rywal nie wszedł na czas (albo nikt nie wszedł) lub zrezygnował. Kto czekał, wraca do pokoju.
  if (roomLobby(state) && (elapsed() >= ROOM_JOIN_S || slots.some((s) => s.left))) return drop(d, tick, state, () => false);

  // Mecz bez rywala znika po rozłączeniu gracza; w poczekalni turnieju można jeszcze wrócić.
  if (state.phase === 'lobby' && !waiting
    && slots.some((s) => s.disconnectedAtTick !== null && tick - s.disconnectedAtTick > RETURN_S * TICK_RATE)) return null;

  for (const m of messages) {
    const s = currentSlot(state, m.sender);
    if (!s || s.disconnectedAtTick !== null) continue;
    s.lastSeenTick = tick;
    // TAP w Szale ma osobny limit 12/s (paczka co 100 ms) i nie zjada ogólnego limitu 8/s (ADR 0009).
    if (m.opCode === OP.TAP && state.mode === 'frenzy') {
      const limit = allowMessage(s.tapMsgTimes, tick * TICK_MS, m.data.byteLength, FRENZY_MAX_MESSAGES_PER_S);
      s.tapMsgTimes = limit.times;
      if (limit.ok) acceptFrenzyTap(ctx, logger, state, s, parse(nk, m.data), tick * TICK_MS);
      continue;
    }
    // Limit liczby i rozmiaru wiadomości od gracza; nadmiar jest po cichu odrzucany.
    const limit = allowMessage(s.msgTimes, now, m.data.byteLength);
    s.msgTimes = limit.times;
    if (!limit.ok) continue;
    if (m.opCode === OP.SYNC) {
      // Synchronizacja zegara (NTP): odsyłamy czas klienta i czas serwera.
      const c = parse(nk, m.data)?.c;
      if (typeof c === 'number' && isFinite(c)) send(d, OP.SYNC, { c, s: now }, [m.sender]);
    } else if (m.opCode === OP.PONG) {
      // RTT mierzy serwer: liczy się tylko odpowiedź na ostatni PING.
      if (s.pingSentAt !== null && parse(nk, m.data)?.s === s.pingSentAt) {
        s.rttSamples = s.rttSamples.concat(now - s.pingSentAt).slice(-10);
        s.pingSentAt = null;
      }
    } else if (m.opCode === OP.READY) {
      // Gotowość liczy się raz i tylko w fazie potwierdzania; treść wiadomości jest ignorowana.
      if (state.phase === 'ready' && !s.ready) {
        s.ready = true;
        send(d, OP.READY, { ready: readyIds(state) });
        if (slots.every((p) => p.ready)) {
          // Opłata na starcie odliczania (ADR 0017). Energii może zabraknąć, gdy gracz wydał ją w innym meczu.
          const broke = energyEnabled(ctx) ? chargeMatch(nk, logger, Object.keys(state.players), now) : [];
          if (broke.length) {
            const paying = Object.keys(state.players).filter((id) => broke.indexOf(id) < 0);
            return dropIds(d, tick, state, paying);
          }
          setPhase(d, tick, state, 'countdown');
        }
      }
    } else if (m.opCode === OP.EMOTE) {
      acceptEmote(d, state, m.sender.userId, parse(nk, m.data), now);
    } else if (m.opCode === OP.TAP) {
      acceptMomentTap(state, s, parse(nk, m.data), now);
    }
  }

  if (started(state)) {
    const humans = slots.filter((s) => s.presence);
    // Celowe wyjście rozstrzyga od razu, niezależnie od ciszy rywala.
    const left = humans.filter((s) => s.left);
    if (left.length === 2) return finish(env, d, tick, state, 0, 'draw');
    if (left.length) return finish(env, d, tick, state, opponent(left[0].side), 'forfeit');
    // Walkower po zbyt długiej ciszy. PONG przychodzi raz na sekundę, więc po wspólnej awarii sieci gracze milkną
    // w odstępie poniżej 1 s: wtedy czekamy, czy drugi też przekroczy limit (remis), czy się odezwie (walkower).
    const silent = (s: PlayerSlot) => tick - s.lastSeenTick > RETURN_S * TICK_RATE;
    const [first, second] = humans.sort((a, b) => a.lastSeenTick - b.lastSeenTick);
    if (silent(first)) {
      const together = second && second.lastSeenTick - first.lastSeenTick < TICK_RATE;
      if (!together) return finish(env, d, tick, state, opponent(first.side), 'forfeit');
      if (silent(second)) return finish(env, d, tick, state, 0, 'draw');
    }
    sendAway(d, tick, state);
  }

  // Ping co sekundę do pomiaru RTT, od którego zależy okno przyjęcia tapu.
  if (state.phase !== 'end' && tick % TICK_RATE === 0) sendPing(d, state, now);

  // Brak potwierdzenia na czas: mecz przepada bez wyniku, do kolejki wraca ten, kto potwierdził.
  if (state.phase === 'ready' && elapsed() >= READY_S) {
    return drop(d, tick, state, (s) => s.ready);
  }

  if (state.phase === 'countdown' && elapsed() >= COUNTDOWN_S) {
    setPhase(d, tick, state, 'fight');
    state.fightStartTick = tick;
    state.fightStartMs = now;
    state.lastGrowthMs = now;
  }

  if (state.mode === 'frenzy') return loopFrenzy(env, d, tick, state, elapsed() * 1000);
  return loopMoment(env, d, tick, state, now);
}

// ---------- Tryb Moment i Combo ----------

function abs(state: State, m: MomentSpec) {
  return { startAt: state.fightStartMs + m.startAt, perfectAt: state.fightStartMs + m.perfectAt };
}

function acceptMomentTap(state: State, s: PlayerSlot, body: unknown, now: number) {
  const id = state.openMomentId;
  const at = validTap(body, id, id !== null && s.tapAt[id] !== undefined, now, rttEstimate(s.rttSamples));
  if (id !== null && at !== null) s.tapAt[id] = at;
}

function sendPing(d: Disp, state: State, now: number) {
  const to: Pres[] = [];
  for (const s of Object.values(state.players)) {
    if (!s.presence || s.disconnectedAtTick !== null) continue;
    s.pingSentAt = now;
    to.push(s.presence);
  }
  if (to.length) send(d, OP.PING, { s: now }, to);
}

/** Mówi rywalowi, że gracz stracił połączenie albo wrócił; tylko przy zmianie. */
function sendAway(d: Disp, tick: number, state: State) {
  for (const s of Object.values(state.players)) {
    const away = s.presence !== null && (s.disconnectedAtTick !== null || tick - s.lastSeenTick > AWAY_AFTER_S * TICK_RATE);
    if (away === s.away) continue;
    s.away = away;
    const rival = rivalOf(state, s);
    if (rival?.presence && rival.disconnectedAtTick === null) send(d, OP.RIVAL, { away }, [rival.presence]);
  }
}

const rivalOf = (state: State, s: PlayerSlot) => Object.values(state.players).find((o) => o.side !== s.side);

/** Pełny stan dla wracającego gracza. Tylko to, co i tak by dostał: bez ziarna, przyszłych Momentów i tapu rywala. */
function sendSnapshot(d: Disp, tick: number, state: State, s: PlayerSlot, to: Pres) {
  const phase = phaseBody(state);
  const open = state.final ? [state.final] : state.moments;
  const m = open.filter((o) => o.id === state.openMomentId)[0];
  send(d, OP.SNAPSHOT, {
    ...phase,
    leftMs: Math.max(0, phase.seconds * 1000 - (tick - state.phaseStartTick) * TICK_MS),
    cells: state.board.cells.join(''), // cyfra na kratkę: 0 pusta, 1 = A, 2 = B, rzędami od góry
    scores: scores(state),
    moment: m ? { ...momentBody(state, m), tapped: s.tapAt[m.id] !== undefined } : null,
    rivalAway: rivalOf(state, s)?.away ?? false,
    ...(state.mode === 'combo' ? { combo: comboBody(state) } : {}),
  }, [to]);
}

function loopMoment(env: Env, d: nkruntime.MatchDispatcher, tick: number, state: State, now: number) {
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
    const every = state.mode === 'combo' ? COMBO_GROWTH_EVERY_MS : GROWTH_EVERY_MS;
    while (now - state.lastGrowthMs >= every) {
      state.lastGrowthMs += every;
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
      return finish(env, d, tick, state, winnerSide, winnerSide ? 'final' : 'draw');
    }
    state.nextResolve++;
  }

  broadcastDelta(d, tick, state, changes);
  for (const side of [PLAYER_A, PLAYER_B] as Owner[]) {
    if (isKnockedOut(state.board, side)) return finish(env, d, tick, state, opponent(side), 'ko');
  }

  if (state.phase === 'fight' && t >= FIGHT_S * 1000 && state.nextResolve >= state.moments.length) {
    const a = score(state.board, PLAYER_A);
    const b = score(state.board, PLAYER_B);
    if (a !== b) return finish(env, d, tick, state, a > b ? PLAYER_A : PLAYER_B, 'cells');
    // Remis w kratkach: Finał, jeden Moment rozstrzyga mecz.
    setPhase(d, tick, state, 'final');
    const startAt = t + ANNOUNCE_AHEAD_MS;
    state.final = { id: 1000, startAt, perfectAt: startAt + FINAL_DURATION_MS, multiplier: 1 };
    announce(d, state, state.final);
  }
  return { state };
}

function announce(d: nkruntime.MatchDispatcher, state: State, m: MomentSpec) {
  const bot = state.players[BOT_ID];
  if (bot && state.botSigmaMs) bot.tapAt[m.id] = abs(state, m).perfectAt + Math.round(gauss() * state.botSigmaMs);
  state.openMomentId = m.id;
  send(d, OP.MOMENT, momentBody(state, m));
}

const momentBody = (state: State, m: MomentSpec) =>
  ({ id: m.id, ...abs(state, m), durationMs: m.perfectAt - m.startAt, power: m.multiplier });

/** Mnożnik, który dostanie następny PERFECT każdej strony. */
const comboBody = (state: State) => ({ A: comboNext(state.streaks[0]), B: comboNext(state.streaks[1]) });

/** Ocenia tapy, stosuje wynik na planszy, rozsyła MOMENT_RESULT. Zwraca stronę zwycięzcy albo 0. */
function resolveAndApply(d: nkruntime.MatchDispatcher, state: State, m: MomentSpec, changes: Change[]): Owner {
  const spec = { ...m, ...abs(state, m) };
  state.openMomentId = null; // od teraz tapy do tego Momentu są odrzucane
  const bySide = (side: Owner) => Object.values(state.players).find((s) => s.side === side)!;
  const a = gradeTap(spec, bySide(PLAYER_A)?.tapAt[m.id] ?? null);
  const b = gradeTap(spec, bySide(PLAYER_B)?.tapAt[m.id] ?? null);
  const combo = state.mode === 'combo' ? resolveCombo(spec, a, b, state.streaks) : null;
  if (combo) state.streaks = combo.streaks;
  const out = combo ? combo.outcome : resolveMoment(spec, a, b);
  const winnerSide: Owner = out.winner === null ? 0 : out.winner === 0 ? PLAYER_A : PLAYER_B;
  // cells w wyniku: ile kratek zwycięzca faktycznie zamalował (czubek i piramida), nie siła oceny.
  const won = winnerSide ? claimMany(state.board, winnerSide, out.cells) : [];
  changes.push(...won);
  if (out.bonus[0]) changes.push(...claimMany(state.board, PLAYER_A, out.bonus[0]));
  if (out.bonus[1]) changes.push(...claimMany(state.board, PLAYER_B, out.bonus[1]));
  send(d, OP.MOMENT_RESULT, {
    id: m.id,
    grades: { A: a.grade, B: b.grade },
    offsets: { A: a.offset, B: b.offset },
    winner: winnerSide,
    cells: won.filter(([, , o]) => o === winnerSide).length,
    ...(combo ? { combo: comboBody(state) } : {}),
  });
  return winnerSide;
}

// ---------- Tryb Szał ----------

const fighting = (state: State) => state.phase === 'fight' || state.phase === 'overtime';

/** Paczka `{n}` od gracza. [at]: czas w zegarze ticków. Liczy się tylko w walce i dogrywce. */
function acceptFrenzyTap(ctx: Ctx, logger: Log, state: State, s: PlayerSlot, body: unknown, at: number) {
  const n = frenzyTapCount(body);
  if (n === null || n === 0 || !fighting(state)) return;
  const ok = allowFrenzyTaps(s.tapTimes, at, n);
  s.tapTimes = ok.times;
  s.pending += ok.accepted;
  s.paceAt = s.paceAt.concat(at).slice(-PACING_WINDOW);
  s.paceN = s.paceN.concat(n).slice(-PACING_WINDOW);
  if (!s.flagged && evenPacing(s.paceAt, s.paceN)) {
    // Flaga do przeglądu, bez bana. W logu tylko id meczu i strona, bez danych gracza.
    s.flagged = true;
    logger.warn(`Szał: zbyt równe tapowanie do przeglądu (mecz ${ctx.matchId}, strona ${s.side})`);
  }
}

function loopFrenzy(env: Env, d: nkruntime.MatchDispatcher, tick: number, state: State, elapsedMs: number) {
  if (!fighting(state)) return { state };
  const overtime = state.phase === 'overtime';
  const bot = state.players[BOT_ID];
  if (bot && state.botTapsPerS) {
    const out = frenzyBotTaps(bot.botCarry, state.botTapsPerS, TICK_MS, Math.random);
    bot.botCarry = out.carry;
    bot.pending += out.taps;
  }
  const bySide = (side: Owner) => Object.values(state.players).find((s) => s.side === side);
  const a = bySide(PLAYER_A);
  const b = bySide(PLAYER_B);
  const taps: [number, number] = [a?.pending ?? 0, b?.pending ?? 0];
  if (a) a.pending = 0;
  if (b) b.pending = 0;
  const first = frenzyFirst(state.seed, tick - state.fightStartTick, taps[0], taps[1]);
  broadcastDelta(d, tick, state, frenzyTick(state.board, taps, first, overtime, state.clash));
  const verdict = frenzyVerdict(state.board, overtime, elapsedMs);
  if (verdict === 'overtime') setPhase(d, tick, state, 'overtime');
  else if (verdict) return finish(env, d, tick, state, verdict.winner, verdict.reason);
  return { state };
}

// ---------- Wspólne ----------

/** Emotka trafia tylko do rywala i tylko od startu odliczania. Nadmiar i nieposiadane są po cichu odrzucane. */
function acceptEmote(d: Disp, state: State, userId: string, body: unknown, now: number) {
  if (state.phase === 'lobby' || state.phase === 'ready') return;
  const s = state.players[userId];
  const { emote, times } = allowEmote(body, s.look.emotes, s.emoteTimes, now);
  s.emoteTimes = times;
  if (!emote) return;
  const to: Pres[] = [];
  for (const id of Object.keys(state.players)) {
    const p = state.players[id];
    if (id !== userId && p.presence && p.disconnectedAtTick === null) to.push(p.presence);
  }
  if (to.length) send(d, OP.EMOTE, { emote }, to);
}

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
    scores: scores(state),
  });
}

const scores = (state: State) => [score(state.board, PLAYER_A), score(state.board, PLAYER_B)];

function setPhase(d: nkruntime.MatchDispatcher, tick: number, state: State, phase: Phase, extra: object = {}) {
  state.phase = phase;
  state.phaseStartTick = tick;
  // Cisza sprzed meczu się nie liczy: każdy ma pełny czas na powrót od startu odliczania.
  if (phase === 'countdown') for (const s of Object.values(state.players)) s.lastSeenTick = tick;
  send(d, OP.PHASE, { ...phaseBody(state), ...extra });
}

function phaseBody(state: State) {
  const durations: { [k in Phase]?: number } = { ready: READY_S, countdown: COUNTDOWN_S, fight: FIGHT_S, overtime: FRENZY_OVERTIME_MS / 1000 };
  // sides: kto gra którą stroną (1 = A, baza na dole; 2 = B), żeby klient obrócił planszę.
  const sides: { [userId: string]: Owner } = {};
  const avatars: { [userId: string]: number } = {};
  const pens: { [userId: string]: string } = {};
  for (const id of Object.keys(state.players)) {
    sides[id] = state.players[id].side;
    if (id !== BOT_ID) {
      avatars[id] = state.players[id].look.avatar;
      pens[id] = state.players[id].look.pen;
    }
  }
  return { phase: state.phase, seconds: durations[state.phase] ?? 0, sides, avatars, pens, now: Date.now() };
}

function readyIds(state: State): string[] {
  return Object.keys(state.players).filter((id) => state.players[id].ready);
}

/** Mecz przepada bez wyniku i bez walkowera. [requeue]: kto wraca do kolejki, reszta do menu. */
// Wybór po userId, nie po tożsamości obiektu: runtime JS Nakamy nie zachowuje tożsamości obiektów stanu.
function drop(d: nkruntime.MatchDispatcher, tick: number, state: State, requeue: (s: PlayerSlot) => boolean) {
  return dropIds(d, tick, state, Object.keys(state.players).filter((id) => requeue(state.players[id])));
}

function dropIds(d: nkruntime.MatchDispatcher, tick: number, state: State, ids: string[]) {
  setPhase(d, tick, state, 'dropped', { requeue: ids });
  return null; // kończy mecz
}

/** Rozkład normalny (Box-Muller) dla precyzji bota. */
function gauss() {
  return Math.sqrt(-2 * Math.log(1 - Math.random())) * Math.cos(2 * Math.PI * Math.random());
}

function finish(env: Env, d: nkruntime.MatchDispatcher, tick: number, state: State, winner: Owner, reason: string) {
  setPhase(d, tick, state, 'end');
  const ids = Object.keys(state.players);
  const winnerId = ids.find((id) => state.players[id].side === winner) ?? null;
  const result: { winner: string | null; reason: string; points?: PointsResult } = { winner: winnerId, reason };
  // Ranking globalny (ADR 0011) tylko z matchmakera, ranking grupy (ADR 0014) tylko z meczu w grupie; finish kończy mecz, więc zapis jest raz na mecz.
  // Remis w turnieju to powtórka albo los, więc nie daje punktów.
  const replay = state.tournament && winnerId === null;
  if ((state.kind === 'ranked' || state.kind === 'group') && ids.length === 2 && !replay) {
    const players = ids.map((id) => ({
      userId: id,
      username: state.players[id].presence?.username ?? '',
      flagged: state.players[id].flagged,
    }));
    const matchId = env.ctx.matchId ?? '';
    const points = state.kind === 'group'
      ? awardGroupPoints(env.nk, env.logger, matchId, state.groupId, state.mode, players, winnerId, Date.now())
      : awardRankedPoints(env.nk, env.logger, matchId, state.mode, players, winnerId, Date.now());
    if (points) result.points = points;
  }
  if (state.tournament) {
    const scores: { [userId: string]: number } = {};
    for (const id of ids) scores[id] = score(state.board, state.players[id].side);
    const gained = (winnerId && result.points?.[winnerId]?.gained) || 0;
    reportPair(env.nk, env.logger, state.groupId, env.ctx.matchId ?? '',
      { winner: winnerId, end: winnerId ? 'match' : 'draw', scores, gained }, Date.now());
  }
  send(d, OP.RESULT, result);
  return null; // kończy mecz
}

export function matchTerminate(_c: Ctx, _l: Log, _n: Nk, _d: Disp, _t: number, state: State, _grace: number) {
  return { state };
}
export function matchSignal(_c: Ctx, _l: Log, _n: Nk, _d: Disp, _t: number, state: State, _data: string) {
  return { state };
}
