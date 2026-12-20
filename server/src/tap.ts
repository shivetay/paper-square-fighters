// Walidacja wiadomości od klienta w meczu. Czysta logika, bez Nakamy, żeby dało się ją testować.
// Zasady: docs/02-architektura.md#moment-w-sieci i skill pvp-anti-cheat.

/** Tap może być „z przyszłości” najwyżej o tyle: błąd synchronizacji zegara klienta. */
export const FUTURE_TOLERANCE_MS = 25;
/** Margines ponad zmierzone RTT, o który tap może być starszy niż chwila odbioru. */
export const LATE_MARGIN_MS = 150;
/** RTT przyjmowane, zanim serwer zmierzy własne. */
export const RTT_DEFAULT_MS = 250;
/** Górny limit RTT: opóźnianie odpowiedzi na ping nie poszerzy okna ponad RTT_MAX + LATE_MARGIN. */
export const RTT_MAX_MS = 300;
const RTT_SAMPLES = 5;

/** Limit wiadomości od jednego gracza (TAP, SYNC, PONG razem). */
export const MAX_MESSAGES_PER_S = 8;
export const MAX_MESSAGE_BYTES = 128;

/** RTT gracza: mediana ostatnich próbek zmierzonych przez serwer (PING → PONG). */
export function rttEstimate(samples: number[]): number {
  if (!samples.length) return RTT_DEFAULT_MS;
  const last = samples.slice(-RTT_SAMPLES).sort((a, b) => a - b);
  const median = last[Math.floor(last.length / 2)];
  return Math.min(RTT_MAX_MS, Math.max(0, median));
}

/**
 * Sprawdza tap `{momentId, at}`. Zwraca przyjęty czas tapu albo null.
 * Tap liczy się tylko dla otwartego (ogłoszonego, nierozstrzygniętego) Momentu, raz,
 * i tylko gdy `at` mieści się w [now - (rtt + LATE_MARGIN_MS), now + FUTURE_TOLERANCE_MS].
 */
export function validTap(body: unknown, openMomentId: number | null, alreadyTapped: boolean, now: number, rttMs: number): number | null {
  if (openMomentId === null || alreadyTapped) return null;
  if (typeof body !== 'object' || body === null || Array.isArray(body)) return null;
  const { momentId, at } = body as { momentId?: unknown; at?: unknown };
  if (typeof momentId !== 'number' || !Number.isInteger(momentId) || momentId !== openMomentId) return null;
  if (typeof at !== 'number' || !isFinite(at)) return null;
  if (at > now + FUTURE_TOLERANCE_MS) return null;
  if (at < now - (rttMs + LATE_MARGIN_MS)) return null;
  return at;
}

/** Okno przesuwne 1 s: czy przyjąć kolejną wiadomość. Zwraca nową listę czasów. */
export function allowMessage(times: number[], now: number, bytes: number): { ok: boolean; times: number[] } {
  const recent = times.filter((t) => now - t < 1000);
  if (bytes > MAX_MESSAGE_BYTES || recent.length >= MAX_MESSAGES_PER_S) return { ok: false, times: recent };
  recent.push(now);
  return { ok: true, times: recent };
}
