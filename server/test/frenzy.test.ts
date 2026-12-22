import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Board, createBoard, EMPTY, get, grow, isKnockedOut, opponent, Owner, PLAYER_A, PLAYER_B, score } from '../src/board';
import {
  Clash,
  FRENZY_BOT_TAPS_PER_S,
  FRENZY_FIGHT_MS,
  FRENZY_OVERTIME_MS,
  frenzyBotTaps,
  frenzyFirst,
  frenzyTick,
  frenzyVerdict,
} from '../src/frenzy';
import { rng } from '../src/moment';

// Tryb Szał (ADR 0009 i 0020). Te same przypadki są w client/test/frenzy_test.dart.

const copy = (b: Board): Board => ({ ...b, cells: [...b.cells] });
const clash = (): Clash => ({ on: false });
/** Po jednym tapie na stronę i tick, aż kartka będzie pełna: front w połowie, po 9 rzędów. */
function fullBoard() {
  const b = createBoard();
  const c = clash();
  while (!c.on) frenzyTick(b, [1, 1], PLAYER_A, false, c);
  return { b, c };
}
/** Środkowa kolumna od góry (baza B) do dołu (baza A). */
const middle = (b: Board) => Array.from({ length: b.h }, (_, y) => get(b, [6, y])).join('');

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

test('przed spotkaniem tap to jedna pusta kratka, rzędami od bazy', () => {
  const b = createBoard();
  const expected = copy(b);
  grow(expected, PLAYER_A);
  const changes = frenzyTick(b, [1, 0], PLAYER_A, false, clash());
  assert.deepEqual(b.cells, expected.cells);
  assert.equal(changes.length, 1);
  assert.equal(score(b, PLAYER_A), 2);
});

test('tapy obu graczy rozliczane naprzemiennie od strony, która zaczyna', () => {
  const b = createBoard();
  const expected = copy(b);
  for (const side of [PLAYER_B, PLAYER_A, PLAYER_B, PLAYER_A, PLAYER_B] as Owner[]) grow(expected, side);
  frenzyTick(b, [2, 3], PLAYER_B, false, clash());
  assert.deepEqual(b.cells, expected.cells);
  assert.equal(score(b, PLAYER_A), 3);
  assert.equal(score(b, PLAYER_B), 4);
});

test('w dogrywce tap daje 2 kratki', () => {
  const b = createBoard();
  const expected = copy(b);
  for (const side of [PLAYER_A, PLAYER_A, PLAYER_B, PLAYER_B] as Owner[]) grow(expected, side);
  frenzyTick(b, [1, 1], PLAYER_A, true, clash());
  assert.deepEqual(b.cells, expected.cells);
  assert.equal(score(b, PLAYER_A), 3);
});

test('nokaut w trakcie ticku kończy rozliczanie: tapy po nokaucie przepadają', () => {
  const { b, c } = fullBoard();
  frenzyTick(b, [11, 0], PLAYER_A, false, c); // do nokautu brakuje jednego tapu
  assert.equal(isKnockedOut(b, PLAYER_B), false);
  frenzyTick(b, [3, 3], PLAYER_A, false, c);
  assert.ok(isKnockedOut(b, PLAYER_B), 'B dalej znokautowany: jego tapy się nie liczyły');
  assert.deepEqual(frenzyVerdict(b, false, 1000), { winner: PLAYER_A, reason: 'ko' });
});

test('kartka zapełnia się cała, po połowie, i dopiero wtedy ruszają szpice', () => {
  const b = createBoard();
  const c = clash();
  for (let i = 0; i < 115; i++) frenzyTick(b, [1, 1], PLAYER_A, false, c);
  assert.equal(c.on, false, 'została pusta kratka u każdego');
  assert.equal(b.cells.filter((o) => o === EMPTY).length, 2);
  frenzyTick(b, [1, 1], PLAYER_A, false, c);
  assert.equal(c.on, true);
  assert.deepEqual([score(b, PLAYER_A), score(b, PLAYER_B)], [117, 117]);
  assert.equal(middle(b), '222222222111111111');
});

test('szpica: tap zabiera rywalowi jedną kratkę w środkowej kolumnie, tap rywala ją cofa', () => {
  const { b, c } = fullBoard();
  const start = copy(b);
  frenzyTick(b, [3, 0], PLAYER_A, false, c);
  assert.equal(middle(b), '222222111111111111');
  assert.deepEqual([score(b, PLAYER_A), score(b, PLAYER_B)], [120, 114]);
  frenzyTick(b, [0, 3], PLAYER_A, false, c);
  assert.deepEqual(b.cells, start.cells);
  frenzyTick(b, [0, 2], PLAYER_A, false, c);
  assert.equal(middle(b), '222222222221111111', 'szpica B idzie tą samą kolumną');
  frenzyTick(b, [5, 5], PLAYER_A, false, c);
  assert.equal(middle(b), '222222222221111111', 'równe tempo trzyma front');
});

test('nokaut ze środka kartki to 12 tapów przewagi, a odcięte kratki nie wracają do wypełniania', () => {
  for (const p of [PLAYER_A, PLAYER_B] as Owner[]) {
    const { b, c } = fullBoard();
    const taps = (n: number): [number, number] => (p === PLAYER_A ? [n, 0] : [0, n]);
    frenzyTick(b, taps(11), p, false, c);
    assert.ok(b.cells.indexOf(EMPTY) >= 0, 'szpica odcięła część terenu');
    assert.equal(frenzyVerdict(b, false, 1000), null);
    frenzyTick(b, taps(1), p, false, c);
    assert.deepEqual(frenzyVerdict(b, false, 1000), { winner: p, reason: 'ko' });
  }
});

test('pod bazą tap rywala cofa tylko ostatnią kratkę: nokaut to zawsze 12 tapów przewagi', () => {
  for (const p of [PLAYER_A, PLAYER_B] as Owner[]) {
    for (let held = 8; held <= 11; held++) {
      const { b, c } = fullBoard();
      const tap = (mine: number, theirs: number) => frenzyTick(b, p === PLAYER_A ? [mine, theirs] : [theirs, mine], p, false, c);
      tap(held, 0);
      for (let i = 0; i < 5; i++) tap(0, 1), tap(1, 0); // rywal odpowiada tap za tap
      tap(0, 3);
      tap(3 + 11 - held, 0);
      assert.equal(isKnockedOut(b, opponent(p)), false, `przewaga 11, szpica stała na ${held}`);
      tap(1, 0);
      assert.equal(isKnockedOut(b, opponent(p)), true, `przewaga 12, szpica stała na ${held}`);
    }
  }
});

test('nierówne wypełnienie: szybszy zaczyna szpicę bliżej bazy rywala i potrzebuje mniej tapów', () => {
  const b = createBoard();
  const c = clash();
  while (!c.on) frenzyTick(b, [2, 1], PLAYER_A, false, c);
  assert.equal(b.cells.indexOf(EMPTY), -1);
  assert.equal(middle(b), '222222111111111111');
  frenzyTick(b, [8, 0], PLAYER_A, false, c);
  assert.equal(isKnockedOut(b, PLAYER_B), false);
  frenzyTick(b, [1, 0], PLAYER_A, false, c);
  assert.equal(isKnockedOut(b, PLAYER_B), true, '5 rzędów i 4 kratki wokół bazy');
});

test('w dogrywce tap przesuwa szpicę o 2 kratki', () => {
  const { b, c } = fullBoard();
  frenzyTick(b, [1, 0], PLAYER_A, true, c);
  assert.equal(middle(b), '222222211111111111');
  frenzyTick(b, [0, 1], PLAYER_A, true, c);
  assert.equal(middle(b), '222222222111111111');
});

test('szybszy o 3 tapy/s nokautuje, choć rywal cały czas się broni', () => {
  const { b, c } = fullBoard();
  let s = 0;
  for (; s < 10 && !isKnockedOut(b, PLAYER_B); s++) for (let i = 0; i < 12; i++) frenzyTick(b, [1, i % 4 ? 1 : 0], PLAYER_B, false, c);
  assert.ok(isKnockedOut(b, PLAYER_B));
  assert.equal(s, 4, '12 tapów przewagi po 3 na sekundę');
});

test('koniec walki: przed 30 s gramy dalej, po 30 s więcej kratek wygrywa', () => {
  const b = createBoard();
  grow(b, PLAYER_B);
  assert.equal(frenzyVerdict(b, false, FRENZY_FIGHT_MS - 100), null);
  assert.deepEqual(frenzyVerdict(b, false, FRENZY_FIGHT_MS), { winner: PLAYER_B, reason: 'cells' });
});

test('dogrywka tylko przy remisie w kratkach po 30 s, do 15 s, potem remis albo więcej kratek', () => {
  const b = createBoard();
  assert.equal(frenzyVerdict(b, false, FRENZY_FIGHT_MS), 'overtime');
  assert.equal(frenzyVerdict(b, true, FRENZY_OVERTIME_MS - 100), null);
  assert.deepEqual(frenzyVerdict(b, true, FRENZY_OVERTIME_MS), { winner: 0, reason: 'draw' });
  grow(b, PLAYER_A);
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
