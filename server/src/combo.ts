// Tryb Combo: Moment z mnożnikiem za serię PERFECTÓW i większą planszą.
// Czysta logika, bez Nakamy. Zasady: docs/01-koncepcja.md i ADR 0019.
import type { Board } from './board';
import { createBoard } from './board';
import type { Grade, MomentOutcome, MomentSpec, TapResult } from './moment';
import { resolveMoment, schedule } from './moment';

/** Wzrost automatyczny w Combo: dwa razy szybszy niż w Momencie, bo plansza jest dwa razy większa. */
export const COMBO_GROWTH_EVERY_MS = 300;
const COMBO_MAX_MULTIPLIER = 8;

/** 19 × 26: proporcje kartki jak w 13 × 18, nieparzysta szerokość, żeby bazy stały na środku. */
export const comboBoard = (): Board => createBoard(19, 26);

/** Seria gracza po Momencie: PERFECT ją wydłuża (także przegrany), każda inna ocena zeruje. */
export const comboStreak = (streak: number, grade: Grade): number => (grade === 'perfect' ? streak + 1 : 0);

/** Mnożnik, który dostanie następny PERFECT gracza z serią [streak]: 1, 2, 4, 8 i dalej 8. */
export const comboNext = (streak: number): number => Math.min(COMBO_MAX_MULTIPLIER, 2 ** streak);

/** Rozstrzyga Moment w Combo. [streaks]: serie [A, B] przed Momentem; zwraca też serie po nim. */
export function resolveCombo(
  m: MomentSpec, a: TapResult, b: TapResult, streaks: [number, number],
): { outcome: MomentOutcome; streaks: [number, number] } {
  const outcome = resolveMoment(m, a, b);
  // Mnożnik tylko dla kratek zwycięzcy, który trafił PERFECT; bonus za falstart zostaje bez mnożnika.
  if (outcome.winner !== null && [a, b][outcome.winner].grade === 'perfect') {
    outcome.cells *= comboNext(streaks[outcome.winner]);
  }
  return { outcome, streaks: [comboStreak(streaks[0], a.grade), comboStreak(streaks[1], b.grade)] };
}

/** Harmonogram jak w Momencie, ale ostatni Moment ma zwykłą siłę: mnoży tylko seria. */
export const comboSchedule = (seed: number): MomentSpec[] => schedule(seed).map((m) => ({ ...m, multiplier: 1 }));
