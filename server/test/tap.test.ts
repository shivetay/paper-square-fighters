import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  allowMessage,
  FUTURE_TOLERANCE_MS,
  LATE_MARGIN_MS,
  MAX_MESSAGE_BYTES,
  MAX_MESSAGES_PER_S,
  RTT_DEFAULT_MS,
  RTT_MAX_MS,
  rttEstimate,
  validTap,
} from '../src/tap';

const NOW = 1_000_000;
const RTT = 100;
const tap = (at: number, momentId = 3) => ({ momentId, at });

test('tap z bieżącego Momentu w oknie odbioru jest przyjęty', () => {
  assert.equal(validTap(tap(NOW - 40), 3, false, NOW, RTT), NOW - 40);
});

test('tap z przyszłości jest odrzucony (poza tolerancją synchronizacji zegara)', () => {
  assert.equal(validTap(tap(NOW + FUTURE_TOLERANCE_MS + 1), 3, false, NOW, RTT), null);
  assert.equal(validTap(tap(NOW + 1000), 3, false, NOW, RTT), null);
});

test('tap cofnięty w czasie dalej niż RTT + margines jest odrzucony', () => {
  assert.equal(validTap(tap(NOW - (RTT + LATE_MARGIN_MS)), 3, false, NOW, RTT), NOW - (RTT + LATE_MARGIN_MS));
  assert.equal(validTap(tap(NOW - (RTT + LATE_MARGIN_MS) - 1), 3, false, NOW, RTT), null);
  assert.equal(validTap(tap(NOW - 999), 3, false, NOW, RTT), null);
});

test('tap jest przyjmowany tylko dla otwartego Momentu i tylko raz', () => {
  assert.equal(validTap(tap(NOW, 4), 3, false, NOW, RTT), null, 'inny Moment');
  assert.equal(validTap(tap(NOW), null, false, NOW, RTT), null, 'brak otwartego Momentu');
  assert.equal(validTap(tap(NOW), 3, true, NOW, RTT), null, 'drugi tap');
});

test('tap o złym kształcie jest odrzucony', () => {
  for (const body of [null, 'x', 7, {}, { momentId: '3', at: NOW }, { momentId: 3, at: 'teraz' },
    { momentId: 3, at: Infinity }, { momentId: 3.5, at: NOW }, [3, NOW]]) {
    assert.equal(validTap(body, 3, false, NOW, RTT), null, JSON.stringify(body));
  }
});

test('RTT: mediana ostatnich próbek, domyślna bez próbek, ograniczona z góry', () => {
  assert.equal(rttEstimate([]), RTT_DEFAULT_MS);
  assert.equal(rttEstimate([50, 400, 60]), 60);
  // Gracz, który celowo opóźnia odpowiedzi na ping, nie poszerzy sobie okna ponad limit.
  assert.equal(rttEstimate([5000, 5000, 5000]), RTT_MAX_MS);
  assert.equal(rttEstimate([-10]), 0);
});

test('limit wiadomości: liczba na sekundę i rozmiar', () => {
  let times: number[] = [];
  for (let i = 0; i < MAX_MESSAGES_PER_S; i++) {
    const r = allowMessage(times, NOW + i, 20);
    assert.ok(r.ok);
    times = r.times;
  }
  assert.equal(allowMessage(times, NOW + 500, 20).ok, false, 'za dużo w ciągu sekundy');
  assert.equal(allowMessage(times, NOW + 1000 + MAX_MESSAGES_PER_S, 20).ok, true, 'po sekundzie znów wolno');
  assert.equal(allowMessage([], NOW, MAX_MESSAGE_BYTES + 1).ok, false, 'za duża wiadomość');
});
