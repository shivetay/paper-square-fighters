// Przebieg meczu Szał gracz (A) vs bot (B). Bez DOM, żeby dało się to testować.
// Zasady Szału pochodzą wprost z serwera (server/src/frenzy.ts), nie są tu powielone.
import { createBoard, PLAYER_A, PLAYER_B } from '../server/src/board.ts';
import { frenzyBotTaps, frenzyFirst, frenzyTick, frenzyVerdict } from '../server/src/frenzy.ts';

/** Serwer rozlicza tapy co 100 ms (10 ticków na sekundę). */
export const FRENZY_TICK_MS = 100;

// Czas t to ms od startu walki (ujemny w trakcie odliczania), jak w Match.
export class FrenzyMatch {
  constructor({ seed, rate, random = Math.random }) {
    this.board = createBoard();
    this.clash = { on: false }; // czy kartka była już pełna i idą szpice
    this.seed = seed;
    this.rate = rate; // tempo bota w tapach na sekundę
    this.random = random;
    this.phase = 'countdown'; // countdown | fight | overtime | end
    this.ticks = 0; // rozliczone ticki od startu walki
    this.phaseStart = 0; // tick startu walki albo dogrywki
    this.pending = 0; // tapy gracza do najbliższego ticku
    this.botCarry = 0;
    this.taps = 0;
    this.result = null; // { winner: 0 | 1 | null, reason: 'ko' | 'points' | 'draw' }
  }

  /** Czas bieżącej fazy (walki albo dogrywki) w ms. */
  get phaseMs() {
    return (this.ticks - this.phaseStart) * FRENZY_TICK_MS;
  }

  /** Tap gracza. Liczy się tylko w walce i dogrywce. */
  tap(t) {
    if (this.phase === 'end' || t < 0) return false;
    this.pending++;
    this.taps++;
    return true;
  }

  /** Przesuwa mecz do chwili t, tick po ticku jak pętla meczu na serwerze. Zwraca zdarzenia do pokazania. */
  tick(t) {
    const events = [];
    if (this.phase === 'end' || t < 0) return events;
    if (this.phase === 'countdown') this.phase = 'fight';
    while (this.phase !== 'end' && this.ticks * FRENZY_TICK_MS <= t) this.step(events);
    return events;
  }

  step(events) {
    const bot = frenzyBotTaps(this.botCarry, this.rate, FRENZY_TICK_MS, this.random);
    this.botCarry = bot.carry;
    const mine = this.pending;
    this.pending = 0;
    const overtime = this.phase === 'overtime';
    const elapsed = this.phaseMs;
    const first = frenzyFirst(this.seed, this.ticks, mine, bot.taps);
    const changes = frenzyTick(this.board, [mine, bot.taps], first, overtime, this.clash);
    if (changes.length) events.push({ type: 'cells', changes });
    const v = frenzyVerdict(this.board, overtime, elapsed);
    this.ticks++;
    if (v === 'overtime') {
      this.phase = 'overtime';
      this.phaseStart = this.ticks - 1;
    } else if (v) {
      this.phase = 'end';
      const winner = v.winner === PLAYER_A ? 0 : v.winner === PLAYER_B ? 1 : null;
      this.result = { winner, reason: v.reason === 'cells' ? 'points' : v.reason };
    }
  }
}
