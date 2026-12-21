import { test } from 'node:test';
import assert from 'node:assert/strict';
import { claimMany, PLAYER_A, PLAYER_B, score } from '../server/src/board.ts';
import { rng } from '../server/src/moment.ts';
import { BOTS, Match } from './match.js';

// error(m) = odchylenie tapu gracza w ms albo null (brak tapu)
function play(seed, sigma, error) {
  const match = new Match({ seed, sigma, random: rng(seed + 1) });
  let t = -3000;
  for (; match.phase !== 'end' && t < 60000; t += 16) {
    const m = match.current(t);
    const e = error(match);
    if (m && e !== null && t >= m.perfectAt + e) match.tap(t);
    match.tick(t);
  }
  return { match, t };
}
const all = (sigma, error) => Array.from({ length: 200 }, (_, seed) => play(seed, sigma, error));
const wins = (games) => games.filter((g) => g.match.result?.winner === 0).length;

test('każdy mecz się kończy i wynik zgadza się z planszą', () => {
  for (const sigma of Object.values(BOTS)) {
    for (const { match, t } of all(sigma, (m) => Math.round(m.gauss() * 70))) {
      assert.equal(match.phase, 'end');
      assert.ok(t < 36000, `mecz trwał ${t} ms`);
      const { winner, reason } = match.result;
      if (reason === 'points') {
        assert.equal(winner, score(match.board, PLAYER_A) > score(match.board, PLAYER_B) ? 0 : 1);
      }
    }
  }
});

test('precyzyjny gracz wygrywa, bierny przegrywa', () => {
  assert.ok(wins(all(BOTS.normal, () => 0)) > 190);
  assert.ok(wins(all(BOTS.normal, () => null)) < 5);
});

test('trudniejszy bot wygrywa częściej', () => {
  const human = (m) => Math.round(m.gauss() * 70);
  const [e, n, h] = Object.values(BOTS).map((s) => wins(all(s, human)));
  console.log(`wygrane gracza (błąd 70 ms) na 200: łatwy ${e}, normalny ${n}, trudny ${h}`);
  assert.ok(e > n && n > h);
});

test('liczy się tylko pierwszy tap w Momencie, a poza nim żaden', () => {
  const match = new Match({ seed: 1, sigma: 70 });
  assert.equal(match.tap(1000), null);
  const m = match.moments[0];
  assert.equal(match.tap(m.perfectAt).grade, 'perfect');
  assert.equal(match.tap(m.perfectAt + 5), null);
});

test('kratki zwycięzcy i bonus za falstart idą osobno, jak na serwerze', () => {
  const match = new Match({ seed: 3, sigma: 1000 });
  match.gauss = () => -1; // bot tapuje 1000 ms za wcześnie: falstart, gracz dostaje bonus
  const m = match.moments[0];
  match.playerTap = m.perfectAt + 70; // DOBRZE
  const expected = { ...match.board, cells: [...match.board.cells] };
  claimMany(expected, PLAYER_A, 3);
  claimMany(expected, PLAYER_A, 1);
  const before = score(match.board, PLAYER_A);
  const events = [];
  match.resolve(m, events);
  assert.deepEqual(match.board.cells, expected.cells);
  assert.equal(events[0].gainA, score(match.board, PLAYER_A) - before, 'wynik podaje zamalowane kratki, nie siłę oceny');
});
