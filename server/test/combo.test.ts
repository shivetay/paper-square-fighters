// Tryb Combo: seria PERFECTÓW, mnożnik i duża plansza. Te same przypadki co client/test/combo_test.dart.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { claimMany, isKnockedOut, PLAYER_A, PLAYER_B, score } from '../src/board';
import { COMBO_GROWTH_EVERY_MS, comboBoard, comboNext, comboSchedule, comboStreak, resolveCombo } from '../src/combo';
import { gradeTap, MomentSpec, schedule } from '../src/moment';

const m: MomentSpec = { id: 1, startAt: 1000, perfectAt: 2200, multiplier: 1 };
/** Tap [ms] po idealnej chwili; null = brak tapu. */
const tap = (ms: number | null) => gradeTap(m, ms === null ? null : m.perfectAt + ms);

test('mnożnik kolejnych PERFECTÓW: 1, 2, 4, 8 i dalej 8', () => {
  assert.deepEqual([0, 1, 2, 3, 4, 40].map(comboNext), [1, 2, 4, 8, 8, 8]);
});

test('serię podtrzymuje tylko PERFECT: 40 ms tak, a 41 ms, OK, pudło, falstart i brak tapu zerują', () => {
  assert.equal(comboStreak(2, tap(40).grade), 3);
  assert.equal(comboStreak(2, tap(-40).grade), 3);
  for (const ms of [41, 200, 201, -401, null]) assert.equal(comboStreak(2, tap(ms).grade), 0, `${ms} ms`);
});

test('kratki zwycięzcy: siła oceny razy mnożnik', () => {
  let streaks: [number, number] = [0, 0];
  const cells: number[] = [];
  for (let i = 0; i < 5; i++) {
    const r = resolveCombo(m, tap(0), tap(null), streaks);
    cells.push(r.outcome.cells);
    streaks = r.streaks;
  }
  assert.deepEqual(cells, [5, 10, 20, 40, 40]);
  assert.deepEqual(streaks, [5, 0]);
});

test('ta sama ocena odejmuje 1 przed mnożeniem', () => {
  assert.equal(resolveCombo(m, tap(5), tap(20), [2, 0]).outcome.cells, 16);
});

test('PERFECT przegrany z bliższym PERFECTEM podtrzymuje serię, a mnożnik liczy się zwycięzcy', () => {
  const r = resolveCombo(m, tap(20), tap(5), [3, 1]);
  assert.deepEqual(r.outcome, { winner: 1, cells: 8, bonus: [0, 0] });
  assert.deepEqual(r.streaks, [4, 2]);
});

test('dwa PERFECTY równo co do ms: nikt nie dostaje kratek, obie serie rosną', () => {
  const r = resolveCombo(m, tap(7), tap(-7), [1, 0]);
  assert.equal(r.outcome.winner, null);
  assert.deepEqual(r.streaks, [2, 1]);
});

test('wygrana słabszą oceną nie ma mnożnika i zeruje serię', () => {
  const r = resolveCombo(m, tap(90), tap(null), [3, 3]);
  assert.equal(r.outcome.cells, 3);
  assert.deepEqual(r.streaks, [0, 0]);
});

test('bonus za falstart rywala jest bez mnożnika', () => {
  const r = resolveCombo(m, tap(0), tap(-500), [3, 2]);
  assert.deepEqual(r.outcome, { winner: 0, cells: 40, bonus: [1, 0] });
  assert.deepEqual(r.streaks, [4, 0]);
});

test('harmonogram jak w Momencie, ale ostatni Moment bez podwójnej siły', () => {
  for (let seed = 1; seed < 50; seed++) {
    const s = comboSchedule(seed);
    assert.ok(s.every((x) => x.multiplier === 1));
    assert.deepEqual(s.map((x) => x.perfectAt), schedule(seed).map((x) => x.perfectAt));
  }
});

test('plansza 19×26 z bazami na środku, wzrost co 300 ms', () => {
  const b = comboBoard();
  assert.deepEqual([b.w, b.h, b.cells.length], [19, 26, 494]);
  assert.deepEqual([b.bases[PLAYER_A], b.bases[PLAYER_B]], [[9, 25], [9, 0]]);
  assert.equal(COMBO_GROWTH_EVERY_MS, 300);
});

test('kratki na pustej planszy: piramidy ×1, ×2, ×4 i ×8', () => {
  for (const p of [PLAYER_A, PLAYER_B] as const) {
    const sizes = [5, 10, 20, 40].map((n) => {
      const b = comboBoard();
      claimMany(b, p, n);
      return score(b, p);
    });
    // Czubek 4, 7 i 14 kratek od bazy; przy ×8 sięga bazy rywala i obchodzi ją z jednej strony, bez nokautu.
    assert.deepEqual(sizes, [17, 50, 177, 370]);
  }
});

test('cztery PERFECTY z rzędu bez odpowiedzi rywala to nokaut', () => {
  const b = comboBoard();
  const out = [5, 10, 20, 40].map((n) => {
    claimMany(b, PLAYER_A, n);
    return isKnockedOut(b, PLAYER_B);
  });
  assert.deepEqual(out, [false, false, false, true]);
});
