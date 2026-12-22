// Przebieg meczu gracz (A) vs bot (B). Bez DOM, żeby dało się to testować.
// Zasady planszy, Momentu i Combo pochodzą wprost z serwera, nie są tu powielone.
import { claimMany, createBoard, grow, isKnockedOut, PLAYER_A, PLAYER_B, score } from '../server/src/board.ts';
import { COMBO_GROWTH_EVERY_MS, comboBoard, comboNext, comboSchedule, resolveCombo } from '../server/src/combo.ts';
import { GRADE_WINDOWS, gradeTap, resolveMoment, schedule } from '../server/src/moment.ts';

export const COUNTDOWN_MS = 3000;
export const FIGHT_MS = 30000;
export const GROWTH_EVERY_MS = 600;
export const ANNOUNCE_MS = 500;
/** Odchylenie standardowe tapu bota w ms: mniej = lepszy bot. */
export const BOTS = { easy: 140, normal: 70, hard: 35 };

// Czas t to ms od startu walki (ujemny w trakcie odliczania).
export class Match {
  constructor({ seed, sigma, combo = false, random = Math.random }) {
    this.board = combo ? comboBoard() : createBoard();
    this.moments = combo ? comboSchedule(seed) : schedule(seed);
    this.growthEvery = combo ? COMBO_GROWTH_EVERY_MS : GROWTH_EVERY_MS;
    this.combo = combo;
    this.streaks = [0, 0]; // Combo: serie PERFECTÓW gracza i bota
    this.sigma = sigma;
    this.random = random;
    this.phase = 'countdown'; // countdown | fight | finale | end
    this.next = 0; // indeks pierwszego nierozstrzygniętego Momentu
    this.lastGrowth = 0;
    this.playerTap = null; // tap w bieżącym Momencie
    this.stats = { won: 0, lost: 0, perfect: 0 };
    this.result = null; // { winner: 0 | 1 | null, reason: 'ko' | 'points' | 'finale' }
  }

  /** Mnożniki, które dostanie następny PERFECT gracza i bota; poza Combo zawsze 1. */
  get multipliers() {
    return this.streaks.map(comboNext);
  }

  /** Moment, w którym tap się teraz liczy, albo null. */
  current(t) {
    const m = this.moments[this.next];
    return m && t >= m.startAt - ANNOUNCE_MS && t <= m.perfectAt + GRADE_WINDOWS.ok ? m : null;
  }

  /** Tap gracza. Zwraca ocenę albo null, gdy tap się nie liczy. */
  tap(t) {
    const m = this.current(t);
    if (!m || this.playerTap !== null || this.phase === 'end' || t < 0) return null;
    this.playerTap = t;
    return gradeTap(m, t);
  }

  /** Przesuwa mecz do chwili t. Zwraca zdarzenia do pokazania na ekranie. */
  tick(t) {
    const events = [];
    if (this.phase === 'end' || t < 0) return events;
    if (this.phase === 'countdown') this.phase = 'fight';

    const m = this.moments[this.next];
    if (m && t > m.perfectAt + GRADE_WINDOWS.ok) {
      this.resolve(m, events);
      this.lastGrowth = t;
    } else if (m && t >= m.startAt) {
      this.lastGrowth = t; // wzrost stoi, gdy okrąg się zaciska
    } else if (this.phase === 'fight') {
      while (t - this.lastGrowth >= this.growthEvery) {
        this.lastGrowth += this.growthEvery;
        events.push({ type: 'cells', changes: [...grow(this.board, PLAYER_A), ...grow(this.board, PLAYER_B)] });
      }
    }
    if (this.phase !== 'end') this.checkEnd(t);
    return events;
  }

  resolve(m, events) {
    const a = gradeTap(m, this.playerTap);
    const b = gradeTap(m, m.perfectAt + Math.round(this.gauss() * this.sigma));
    const combo = this.combo ? resolveCombo(m, a, b, this.streaks) : null;
    if (combo) this.streaks = combo.streaks;
    const out = combo ? combo.outcome : resolveMoment(m, a, b);
    this.next++;
    this.playerTap = null;
    if (out.winner === 0) this.stats.won++;
    if (out.winner === 1) this.stats.lost++;
    if (a.grade === 'perfect') this.stats.perfect++;

    // Jak na serwerze (match.ts): najpierw kratki zwycięzcy, potem osobno bonusy za falstart. claimMany dzieli
    // kratki na marsz do przodu i poszerzenie, więc jedno wywołanie z sumą dałoby inny kształt.
    const changes = [];
    if (out.winner !== null) changes.push(...claimMany(this.board, out.winner === 0 ? PLAYER_A : PLAYER_B, out.cells));
    if (out.bonus[0]) changes.push(...claimMany(this.board, PLAYER_A, out.bonus[0]));
    if (out.bonus[1]) changes.push(...claimMany(this.board, PLAYER_B, out.bonus[1]));
    // Ile kratek każdy faktycznie zamalował (czubek i piramida), jak MOMENT_RESULT.cells na serwerze (ADR 0008).
    const gainA = changes.filter(([, , o]) => o === PLAYER_A).length;
    const gainB = changes.filter(([, , o]) => o === PLAYER_B).length;
    events.push({ type: 'moment', a, b, winner: out.winner, gainA, gainB, changes });
    if (this.phase === 'finale') this.end(out.winner, 'finale');
  }

  checkEnd(t) {
    if (isKnockedOut(this.board, PLAYER_B)) return this.end(0, 'ko');
    if (isKnockedOut(this.board, PLAYER_A)) return this.end(1, 'ko');
    if (this.phase !== 'fight' || t < FIGHT_MS || this.next < this.moments.length) return;
    const a = score(this.board, PLAYER_A);
    const b = score(this.board, PLAYER_B);
    if (a !== b) return this.end(a > b ? 0 : 1, 'points');
    this.phase = 'finale'; // remis w kratkach: rozstrzyga jeden Moment
    const startAt = t + ANNOUNCE_MS;
    this.moments.push({ id: 1000, startAt, perfectAt: startAt + 1200, multiplier: 1 });
  }

  end(winner, reason) {
    this.phase = 'end';
    this.result = { winner, reason };
  }

  gauss() {
    return Math.sqrt(-2 * Math.log(1 - this.random())) * Math.cos(2 * Math.PI * this.random());
  }
}
