import { test } from 'node:test';
import assert from 'node:assert/strict';
import { gradeTap, MomentSpec, resolveMoment, schedule } from '../src/moment';

const m: MomentSpec = { id: 1, startAt: 1000, perfectAt: 2200, multiplier: 1 };

test('ocena tapu według odchylenia', () => {
  assert.equal(gradeTap(m, 2200).grade, 'perfect');
  assert.equal(gradeTap(m, 2240).grade, 'perfect');
  assert.equal(gradeTap(m, 2130).grade, 'good');
  assert.equal(gradeTap(m, 2390).grade, 'ok');
  assert.equal(gradeTap(m, 2500).grade, 'miss');
  assert.equal(gradeTap(m, null).grade, 'miss');
  assert.equal(gradeTap(m, 1700).grade, 'falstart'); // 500 ms za wcześnie
  assert.equal(gradeTap(m, 900).grade, 'falstart'); // przed okręgiem
});

test('lepsza ocena wygrywa pełną siłą', () => {
  const r = resolveMoment(m, gradeTap(m, 2210), gradeTap(m, 2300));
  assert.deepEqual(r, { winner: 0, cells: 5, bonus: [0, 0] });
});

test('ta sama ocena: mniejsze odchylenie wygrywa, siła -1', () => {
  const r = resolveMoment(m, gradeTap(m, 2290), gradeTap(m, 2120));
  assert.equal(r.winner, 1);
  assert.equal(r.cells, 2); // DOBRZE 3 - 1
});

test('falstart daje przeciwnikowi bonus, obaj pudłują = nic', () => {
  const r = resolveMoment(m, gradeTap(m, 1500), gradeTap(m, null));
  assert.deepEqual(r, { winner: null, cells: 0, bonus: [0, 1] });
});

test('Moment Finałowy ma podwójną siłę', () => {
  const r = resolveMoment({ ...m, multiplier: 2 }, gradeTap(m, 2200), gradeTap(m, null));
  assert.equal(r.cells, 10);
});

test('harmonogram: 6-8 Momentów w 30 s, deterministyczny, ostatni finałowy', () => {
  for (let seed = 1; seed < 200; seed++) {
    const s = schedule(seed);
    assert.ok(s.length >= 6 && s.length <= 8, `seed ${seed}: ${s.length}`);
    assert.equal(s[s.length - 1].multiplier, 2);
    assert.deepEqual(schedule(seed), s);
  }
});
