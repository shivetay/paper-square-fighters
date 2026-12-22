import { test } from 'node:test';
import assert from 'node:assert/strict';
import { claimMany, isKnockedOut, PLAYER_A, PLAYER_B, score } from '../server/src/board.ts';
import { rng } from '../server/src/moment.ts';
import { registerHooks } from 'node:module';

// server/src/frenzy.ts i combo.ts importują './board' i './moment' bez rozszerzenia, jak cały kod serwera:
// Node dostaje podpowiedź, że chodzi o plik .ts. Mecze ładujemy dopiero po rejestracji.
registerHooks({
  resolve(spec, ctx, next) {
    if (/^\.\.?\/[^.]*$/.test(spec) && ctx.parentURL?.endsWith('.ts')) return next(`${spec}.ts`, ctx);
    return next(spec, ctx);
  },
});
const { BOTS, Match } = await import('./match.js');
const { FrenzyMatch } = await import('./frenzy.js');
const { FRENZY_BOT_TAPS_PER_S } = await import('../server/src/frenzy.ts');

// error(m) = odchylenie tapu gracza w ms albo null (brak tapu)
function play(seed, sigma, error, combo = false) {
  const match = new Match({ seed, sigma, combo, random: rng(seed + 1) });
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

// ---------- Combo (ADR 0019) ----------

test('Combo: seria PERFECTÓW podnosi mnożnik do 8 i kończy się nokautem na planszy 19×26', () => {
  const match = new Match({ seed: 2, sigma: 150, combo: true });
  match.gauss = () => 1; // bot tapuje 150 ms za późno: zawsze OK
  assert.equal(match.board.cells.length, 494);
  assert.deepEqual(match.multipliers, [1, 1]);
  const seen = [];
  for (const m of match.moments.slice(0, 4)) {
    match.playerTap = m.perfectAt;
    match.resolve(m, []);
    seen.push(match.multipliers[0]);
  }
  assert.deepEqual(seen, [2, 4, 8, 8]);
  assert.ok(isKnockedOut(match.board, PLAYER_B));
});

test('Combo: każdy mecz się kończy, precyzyjny gracz wygrywa, bierny przegrywa', () => {
  const games = (error) => Array.from({ length: 50 }, (_, seed) => play(seed, BOTS.normal, error, true));
  const human = games((m) => Math.round(m.gauss() * 70));
  for (const { match, t } of human) {
    assert.equal(match.phase, 'end');
    assert.ok(t < 36000, `mecz trwał ${t} ms`);
  }
  assert.ok(wins(games(() => 0)) > 45);
  assert.ok(wins(games(() => null)) < 3);
});

// ---------- Szał (ADR 0009) ----------

// tapsPerS: tempo gracza; tapy rozłożone równo w czasie
function playFrenzy(seed, rate, tapsPerS) {
  const match = new FrenzyMatch({ seed, rate, random: rng(seed + 1) });
  let next = 0;
  let t = -3000;
  for (; match.phase !== 'end' && t < 60000; t += 16) {
    while (tapsPerS > 0 && t >= next) {
      match.tap(t);
      next += 1000 / tapsPerS;
    }
    match.tick(t);
  }
  return { match, t };
}

test('Szał: każdy mecz się kończy, najpóźniej po dogrywce, a wynik zgadza się z planszą', () => {
  for (const rate of Object.values(FRENZY_BOT_TAPS_PER_S)) {
    for (let seed = 0; seed < 50; seed++) {
      const { match, t } = playFrenzy(seed, rate, 7);
      assert.equal(match.phase, 'end');
      assert.ok(t <= 45200, `mecz trwał ${t} ms`);
      const { winner, reason } = match.result;
      const a = score(match.board, PLAYER_A);
      const b = score(match.board, PLAYER_B);
      if (reason === 'points') assert.equal(winner, a > b ? 0 : 1);
      if (reason === 'draw') assert.equal(a, b);
    }
  }
});

test('Szał: szybszy palec wygrywa, bierny przegrywa', () => {
  const games = (rate, tps) => Array.from({ length: 50 }, (_, seed) => playFrenzy(seed, rate, tps));
  const won = (g) => g.filter((x) => x.match.result.winner === 0).length;
  assert.ok(won(games(FRENZY_BOT_TAPS_PER_S.normal, 10)) > 45);
  assert.equal(won(games(FRENZY_BOT_TAPS_PER_S.easy, 0)), 0);
});

test('Szał: remis po 30 s daje dogrywkę 15 s, bez remisu mecz kończy się po 30 s', () => {
  const idle = new FrenzyMatch({ seed: 1, rate: 0 });
  idle.tick(30000);
  assert.equal(idle.phase, 'overtime');
  idle.tick(45000);
  assert.deepEqual(idle.result, { winner: null, reason: 'draw' });

  const lead = new FrenzyMatch({ seed: 1, rate: 0 });
  lead.tap(0);
  lead.tick(30000);
  assert.deepEqual(lead.result, { winner: 0, reason: 'points' });
});

test('Szał: tap przed startem walki się nie liczy', () => {
  const match = new FrenzyMatch({ seed: 1, rate: 0 });
  assert.equal(match.tap(-500), false);
  match.tick(0);
  assert.equal(score(match.board, PLAYER_A), 1);
});
