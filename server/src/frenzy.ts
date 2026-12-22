// Tryb Szał: ciągłe tapowanie, jeden tap = jedna kratka. Najpierw gracze wypełniają kartkę,
// potem przepychają szpicę na środku.
// Czysta logika, bez Nakamy. Zasady: docs/01-koncepcja.md#tryb-szał, ADR 0009 i ADR 0020.
import type { Board, Change, Owner } from './board';
import { claimSpike, EMPTY, grow, isKnockedOut, opponent, PLAYER_A, PLAYER_B, score } from './board';
import { rng } from './moment';

export const FRENZY_FIGHT_MS = 30_000;
/** Dogrywka tylko przy remisie w kratkach po walce. */
export const FRENZY_OVERTIME_MS = 15_000;
/** Ile kratek daje tap w dogrywce. */
export const FRENZY_OVERTIME_CELLS = 2;
/** Tempo bota Szału w tapach na sekundę dla poziomów. */
export const FRENZY_BOT_TAPS_PER_S: { [level: string]: number } = { easy: 5, normal: 7, hard: 9 };

/**
 * Strona, która zaczyna rozliczanie tapów w ticku. Mniej tapów zaczyna; przy równej liczbie
 * stronę wybiera rng(ziarno meczu + numer ticku), żeby wynik dało się odtworzyć.
 */
export function frenzyFirst(seed: number, tick: number, tapsA: number, tapsB: number): Owner {
  if (tapsA !== tapsB) return tapsA < tapsB ? PLAYER_A : PLAYER_B;
  return rng((seed + tick) >>> 0)() < 0.5 ? PLAYER_A : PLAYER_B;
}

/**
 * Czy gracze już się spotkali. Włącza się raz, gdy znika ostatnia pusta kratka, i zostaje do końca
 * meczu: kratki odcięte przez szpicę są puste, ale nie cofają meczu do wypełniania.
 */
export interface Clash {
  on: boolean;
}

/** Jedna kratka z tapu: przed spotkaniem pusta, rzędami od bazy, po spotkaniu szpica. */
function frenzyCell(b: Board, side: Owner, clash: Clash): Change[] {
  const filled = clash.on ? [] : grow(b, side);
  // Gracz odcięty od ostatnich pustych kratek też już pcha szpicę, żeby tap nie przepadł.
  const changes = filled.length ? filled : claimSpike(b, side);
  if (b.cells.indexOf(EMPTY) < 0) clash.on = true;
  return changes;
}

/**
 * Rozlicza tapy obu graczy z jednego ticku: naprzemiennie od [first], każdy tap to jedna kratka
 * (w dogrywce dwie). Zmienia planszę i [clash]. Nokaut przerywa rozliczanie: dalsze tapy przepadają.
 */
export function frenzyTick(b: Board, taps: [number, number], first: Owner, overtime: boolean, clash: Clash): Change[] {
  const left: { [side: number]: number } = { [PLAYER_A]: taps[0], [PLAYER_B]: taps[1] };
  const perTap = overtime ? FRENZY_OVERTIME_CELLS : 1;
  const changes: Change[] = [];
  let side = first;
  while (left[PLAYER_A] > 0 || left[PLAYER_B] > 0) {
    if (left[side] > 0) {
      left[side]--;
      for (let k = 0; k < perTap; k++) {
        changes.push(...frenzyCell(b, side, clash));
        if (isKnockedOut(b, opponent(side))) return changes;
      }
    }
    side = opponent(side);
  }
  return changes;
}

export interface FrenzyEnd {
  winner: Owner; // 0 = remis
  reason: 'ko' | 'cells' | 'draw';
}

/**
 * Stan meczu po ticku. [elapsedMs]: czas bieżącej fazy (walki albo dogrywki).
 * null = gramy dalej, 'overtime' = remis po walce, start dogrywki, inaczej koniec meczu.
 */
export function frenzyVerdict(b: Board, overtime: boolean, elapsedMs: number): FrenzyEnd | 'overtime' | null {
  for (const side of [PLAYER_A, PLAYER_B] as Owner[]) {
    if (isKnockedOut(b, side)) return { winner: opponent(side), reason: 'ko' };
  }
  if (elapsedMs < (overtime ? FRENZY_OVERTIME_MS : FRENZY_FIGHT_MS)) return null;
  const a = score(b, PLAYER_A);
  const bb = score(b, PLAYER_B);
  if (a !== bb) return { winner: a > bb ? PLAYER_A : PLAYER_B, reason: 'cells' };
  return overtime ? { winner: 0, reason: 'draw' } : 'overtime';
}

/**
 * Bot Szału: ile tapów w ticku o długości [tickMs] przy tempie [tapsPerS], z rozrzutem ±20%.
 * [carry]: ułamek tapu z poprzednich ticków. [r] zwraca liczbę z [0, 1): losowość bota jest
 * wyjątkiem od determinizmu, jak precyzja bota w Momencie.
 */
export function frenzyBotTaps(carry: number, tapsPerS: number, tickMs: number, r: () => number): { taps: number; carry: number } {
  const acc = carry + ((tapsPerS * tickMs) / 1000) * (0.8 + 0.4 * r());
  const taps = Math.floor(acc);
  return { taps, carry: acc - taps };
}
