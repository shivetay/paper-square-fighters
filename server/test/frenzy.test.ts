import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Board, claim, createBoard, isKnockedOut, Owner, PLAYER_A, PLAYER_B, score } from '../src/board';
import {
  FRENZY_BOT_TAPS_PER_S,
  FRENZY_FIGHT_MS,
  FRENZY_OVERTIME_MS,
  frenzyBotTaps,
  frenzyFirst,
  frenzyTick,
  frenzyVerdict,
} from '../src/frenzy';
import { rng } from '../src/moment';

// Tryb Szał (ADR 0009). Te same przypadki są w client/test/frenzy_test.dart.

const copy = (b: Board): Board => ({ ...b, cells: [...b.cells] });

test('rng: ten sam ciąg co port w Dart (mulberry32)', () => {
  const r = rng(42);
  assert.deepEqual([r(), r(), r()].map((x) => Math.round(x * 1e9)), [601103752, 448290559, 852465793]);
});

test('kolejność w ticku: mniej tapów zaczyna, przy równej liczbie strona z ziarna i numeru ticku', () => {
  assert.equal(frenzyFirst(42, 7, 1, 3), PLAYER_A);
  assert.equal(frenzyFirst(42, 7, 3, 1), PLAYER_B);
  const seq = Array.from({ length: 12 }, (_, t) => frenzyFirst(42, t, 2, 2));
  assert.deepEqual(seq, [2, 2, 2, 1, 1, 2, 2, 1, 2, 1, 1, 1]);
  assert.deepEqual(seq, Array.from({ length: 12 }, (_, t) => frenzyFirst(42, t, 2, 2)), 'deterministycznie');
  const other = Array.from({ length: 12 }, (_, t) => frenzyFirst(7, t, 2, 2));
  assert.notDeepEqual(other, seq, 'inne ziarno, inna kolejność');
});

test('tap to jedna kratka według reguły ataku, nie piramida', () => {
  const b = createBoard();
  const expected = copy(b);
  claim(expected, PLAYER_A);
  const changes = frenzyTick(b, [1, 0], PLAYER_A, false);
  assert.deepEqual(b.cells, expected.cells);
  assert.equal(changes.length, 1);
  assert.equal(score(b, PLAYER_A), 2);
});

test('tapy obu graczy rozliczane naprzemiennie od strony, która zaczyna', () => {
  const b = createBoard();
  const expected = copy(b);
  for (const side of [PLAYER_B, PLAYER_A, PLAYER_B, PLAYER_A, PLAYER_B] as Owner[]) claim(expected, side);
  frenzyTick(b, [2, 3], PLAYER_B, false);
  assert.deepEqual(b.cells, expected.cells);
  assert.equal(score(b, PLAYER_A), 3);
  assert.equal(score(b, PLAYER_B), 4);
});

test('w dogrywce tap daje 2 kratki (dwa razy claim)', () => {
  const b = createBoard();
  const expected = copy(b);
  for (const side of [PLAYER_A, PLAYER_A, PLAYER_B, PLAYER_B] as Owner[]) claim(expected, side);
  frenzyTick(b, [1, 1], PLAYER_A, true);
  assert.deepEqual(b.cells, expected.cells);
  assert.equal(score(b, PLAYER_A), 3);
});

test('nokaut w trakcie ticku kończy rozliczanie: tapy po nokaucie przepadają', () => {
  const b = createBoard();
  let n = 0;
  // A zbliża się do nokautu B: zostaje mu jeden tap.
  for (;;) {
    const probe = copy(b);
    claim(probe, PLAYER_A);
    if (isKnockedOut(probe, PLAYER_B)) break;
    claim(b, PLAYER_A);
    n++;
  }
  assert.ok(n > 0 && n < 40);
  frenzyTick(b, [3, 3], PLAYER_A, false);
  assert.ok(isKnockedOut(b, PLAYER_B), 'B dalej znokautowany: jego tapy się nie liczyły');
  assert.deepEqual(frenzyVerdict(b, false, 1000), { winner: PLAYER_A, reason: 'ko' });
});

test('koniec walki: przed 30 s gramy dalej, po 30 s więcej kratek wygrywa', () => {
  const b = createBoard();
  claim(b, PLAYER_B);
  assert.equal(frenzyVerdict(b, false, FRENZY_FIGHT_MS - 100), null);
  assert.deepEqual(frenzyVerdict(b, false, FRENZY_FIGHT_MS), { winner: PLAYER_B, reason: 'cells' });
});

test('dogrywka tylko przy remisie w kratkach po 30 s, do 15 s, potem remis albo więcej kratek', () => {
  const b = createBoard();
  assert.equal(frenzyVerdict(b, false, FRENZY_FIGHT_MS), 'overtime');
  assert.equal(frenzyVerdict(b, true, FRENZY_OVERTIME_MS - 100), null);
  assert.deepEqual(frenzyVerdict(b, true, FRENZY_OVERTIME_MS), { winner: 0, reason: 'draw' });
  claim(b, PLAYER_A);
  assert.deepEqual(frenzyVerdict(b, true, FRENZY_OVERTIME_MS), { winner: PLAYER_A, reason: 'cells' });
});

test('bot Szału: tempo z poziomu (łatwy 5, normalny 7, trudny 9 tapów/s) z lekkim rozrzutem', () => {
  assert.deepEqual(FRENZY_BOT_TAPS_PER_S, { easy: 5, normal: 7, hard: 9 });
  // Bez rozrzutu (r = 0,5): dokładnie 7 tapów na sekundę.
  let carry = 0;
  let taps = 0;
  for (let i = 0; i < 100; i++) {
    const out = frenzyBotTaps(carry, 7, 100, () => 0.5);
    carry = out.carry;
    taps += out.taps;
  }
  assert.ok(taps >= 69 && taps <= 70, `${taps} tapów w 10 s`);
  // Z rozrzutem: średnio blisko tempa, ale nie zawsze tyle samo w ticku.
  const r = rng(5);
  carry = 0;
  taps = 0;
  const perTick = new Set<number>();
  for (let i = 0; i < 100; i++) {
    const out = frenzyBotTaps(carry, 9, 100, r);
    carry = out.carry;
    taps += out.taps;
    perTick.add(out.taps);
  }
  assert.ok(taps >= 80 && taps <= 100, `${taps} tapów w 10 s przy 9/s`);
  assert.ok(perTick.size > 1);
});
