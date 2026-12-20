// Tryb Moment: ocena pojedynczego tapu i rozstrzyganie Momentu.
// Czysta logika, bez Nakamy. Zasady: docs/01-koncepcja.md#moment

export type Grade = 'perfect' | 'good' | 'ok' | 'miss' | 'falstart';

export const GRADE_WINDOWS = { perfect: 40, good: 100, ok: 200 } as const;
export const POWER: { [g in Grade]: number } = { perfect: 5, good: 3, ok: 2, miss: 0, falstart: 0 };
const RANK: { [g in Grade]: number } = { perfect: 4, good: 3, ok: 2, miss: 1, falstart: 0 };
/** Tap wcześniej niż tyle ms przed idealną chwilą to falstart. */
export const FALSTART_MS = 400;
export const FALSTART_BONUS = 1;

export interface MomentSpec {
  id: number;
  startAt: number; // ms, czas meczu: okrąg zaczyna się zaciskać
  perfectAt: number; // ms: okrąg dotyka przycisku
  multiplier: number; // 2 dla Momentu Finałowego
}

export interface TapResult {
  grade: Grade;
  offset: number | null; // ms, |tap - perfectAt|
}

/** Ocena tapu. `at` = czas tapu w zegarze meczu albo null (brak tapu). */
export function gradeTap(m: MomentSpec, at: number | null): TapResult {
  if (at === null) return { grade: 'miss', offset: null };
  const signed = at - m.perfectAt;
  if (at < m.startAt || signed < -FALSTART_MS) return { grade: 'falstart', offset: Math.abs(signed) };
  const offset = Math.abs(signed);
  if (offset <= GRADE_WINDOWS.perfect) return { grade: 'perfect', offset };
  if (offset <= GRADE_WINDOWS.good) return { grade: 'good', offset };
  if (offset <= GRADE_WINDOWS.ok) return { grade: 'ok', offset };
  return { grade: 'miss', offset };
}

export interface MomentOutcome {
  winner: 0 | 1 | null; // indeks gracza (0 = A, 1 = B) albo null
  cells: number; // ile kratek dostaje zwycięzca
  bonus: [number, number]; // kratki za falstart przeciwnika
}

/** Rozstrzyga Moment na podstawie ocen obu graczy. */
export function resolveMoment(m: MomentSpec, a: TapResult, b: TapResult): MomentOutcome {
  const bonus: [number, number] = [
    b.grade === 'falstart' ? FALSTART_BONUS : 0,
    a.grade === 'falstart' ? FALSTART_BONUS : 0,
  ];
  const ra = RANK[a.grade];
  const rb = RANK[b.grade];
  const scoring = (r: TapResult) => POWER[r.grade] > 0;
  if (!scoring(a) && !scoring(b)) return { winner: null, cells: 0, bonus };

  let winner: 0 | 1;
  let sameGrade = false;
  if (ra !== rb) winner = ra > rb ? 0 : 1;
  else {
    sameGrade = true;
    if (a.offset === b.offset) return { winner: null, cells: 0, bonus };
    winner = (a.offset ?? Infinity) < (b.offset ?? Infinity) ? 0 : 1;
  }
  const grade = winner === 0 ? a.grade : b.grade;
  const base = POWER[grade] - (sameGrade ? 1 : 0);
  return { winner, cells: Math.max(0, base) * m.multiplier, bonus };
}

/** Deterministyczny generator liczb (mulberry32), żeby harmonogram dało się odtworzyć z ziarna. */
export function rng(seed: number) {
  let t = seed >>> 0;
  return () => {
    t = (t + 0x6d2b79f5) >>> 0;
    let r = Math.imul(t ^ (t >>> 15), 1 | t);
    r = (r + Math.imul(r ^ (r >>> 7), 61 | r)) ^ r;
    return ((r ^ (r >>> 14)) >>> 0) / 4294967296;
  };
}

export interface ScheduleOptions {
  fightMs: number; // długość walki
  gapMinMs: number; // minimalny odstęp między Momentami (od końca poprzedniego)
  gapMaxMs: number;
  durationMinMs: number; // czas zaciskania okręgu
  durationMaxMs: number;
  firstAfterMs: number; // pierwszy Moment nie wcześniej niż
}

export const DEFAULT_SCHEDULE: ScheduleOptions = {
  fightMs: 30_000,
  gapMinMs: 2_500,
  gapMaxMs: 4_000,
  durationMinMs: 1_200,
  durationMaxMs: 1_200, // prototyp: stała; wariant 1000–1500 do sprawdzenia
  firstAfterMs: 2_500,
};

/** Harmonogram Momentów walki. Ostatni Moment jest Finałowy (podwójna siła). */
export function schedule(seed: number, o: ScheduleOptions = DEFAULT_SCHEDULE): MomentSpec[] {
  const r = rng(seed);
  const between = (lo: number, hi: number) => Math.round(lo + (hi - lo) * r());
  const out: MomentSpec[] = [];
  let t = o.firstAfterMs;
  for (let id = 1; ; id++) {
    const duration = between(o.durationMinMs, o.durationMaxMs);
    const perfectAt = t + duration;
    if (perfectAt + GRADE_WINDOWS.ok > o.fightMs) break;
    out.push({ id, startAt: t, perfectAt, multiplier: 1 });
    t = perfectAt + between(o.gapMinMs, o.gapMaxMs);
  }
  if (out.length) out[out.length - 1].multiplier = 2;
  return out;
}
