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

/** Limit wiadomości od jednego gracza (TAP, SYNC, PONG razem; bez TAP w Szale). */
export const MAX_MESSAGES_PER_S = 8;
/** Szał: osobny limit wiadomości TAP (paczka co 100 ms). ADR 0009. */
export const FRENZY_MAX_MESSAGES_PER_S = 12;
/** Szał: najwyżej tyle tapów gracza w oknie przesuwnym 1 s. */
export const FRENZY_MAX_TAPS_PER_S = 12;
/** Szał: górna granica `n` w jednej paczce. */
export const FRENZY_MAX_BATCH = 2;
/** Szał: ile ostatnich niepustych paczek ocenia flaga zbyt równego tapowania (ok. 3 s). */
export const PACING_WINDOW = 30;
export const MAX_MESSAGE_BYTES = 128;
/** Emotki: najwyżej tyle w oknie (ADR 0022). Klient liczy 10 s; pół sekundy zapasu na wahania sieci. */
export const EMOTES_PER_WINDOW = 3;
export const EMOTE_WINDOW_MS = 9500;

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
export function allowMessage(times: number[], now: number, bytes: number, max = MAX_MESSAGES_PER_S): { ok: boolean; times: number[] } {
  const recent = times.filter((t) => now - t < 1000);
  if (bytes > MAX_MESSAGE_BYTES || recent.length >= max) return { ok: false, times: recent };
  recent.push(now);
  return { ok: true, times: recent };
}

/**
 * Emotka `{emote}`: nazwa z listy [allowed] gracza i miejsce w oknie. Zwraca nazwę do przekazania rywalowi albo null
 * i nową listę czasów. Odrzucone wiadomości nie zajmują miejsca.
 */
export function allowEmote(body: unknown, allowed: string[], times: number[], now: number): { emote: string | null; times: number[] } {
  const recent = times.filter((t) => now - t < EMOTE_WINDOW_MS);
  const emote = typeof body === 'object' && body !== null ? (body as { emote?: unknown }).emote : undefined;
  if (typeof emote !== 'string' || allowed.indexOf(emote) < 0 || recent.length >= EMOTES_PER_WINDOW) return { emote: null, times: recent };
  return { emote, times: recent.concat(now) };
}

/** Szał: liczba tapów z paczki `{n}`. Liczba całkowita obcięta do 0–FRENZY_MAX_BATCH, inna treść to null. */
export function frenzyTapCount(body: unknown): number | null {
  if (typeof body !== 'object' || body === null || Array.isArray(body)) return null;
  const { n } = body as { n?: unknown };
  if (typeof n !== 'number' || !Number.isInteger(n)) return null;
  return Math.min(FRENZY_MAX_BATCH, Math.max(0, n));
}

/** Szał: ile z [n] tapów zmieści się w oknie 1 s (najwyżej FRENZY_MAX_TAPS_PER_S). Nadmiar przepada. */
export function allowFrenzyTaps(times: number[], now: number, n: number): { accepted: number; times: number[] } {
  const recent = times.filter((t) => now - t < 1000);
  const accepted = Math.max(0, Math.min(n, FRENZY_MAX_TAPS_PER_S - recent.length));
  for (let i = 0; i < accepted; i++) recent.push(now);
  return { accepted, times: recent };
}

/**
 * Szał: flaga do przeglądu przy zbyt równym tapowaniu. [at]: czasy ostatnich niepustych paczek,
 * [counts]: ich `n`. Prawda, gdy PACING_WINDOW paczek ma tę samą liczbę tapów w równych odstępach.
 * Tylko do logu, bez bana: człowiek może tak tapować przez chwilę.
 */
export function evenPacing(at: number[], counts: number[]): boolean {
  if (at.length < PACING_WINDOW || counts.length < PACING_WINDOW) return false;
  const t = at.slice(-PACING_WINDOW);
  const n = counts.slice(-PACING_WINDOW);
  if (n.some((c) => c !== n[0])) return false;
  const gap = t[1] - t[0];
  for (let i = 2; i < t.length; i++) if (t[i] - t[i - 1] !== gap) return false;
  return true;
}
