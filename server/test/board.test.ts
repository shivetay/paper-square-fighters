import { test } from 'node:test';
import assert from 'node:assert/strict';
import { claim as applyTap, claimMany, createBoard, get, grow, isKnockedOut, PLAYER_A, PLAYER_B, score } from '../src/board';

test('pierwszy tap A idzie prosto w stronę bazy B', () => {
  const b = createBoard();
  applyTap(b, PLAYER_A);
  assert.equal(get(b, [b.bases[PLAYER_A][0], b.h - 2]), PLAYER_A);
});

test('A tapujący sam dochodzi do nokautu B', () => {
  const b = createBoard();
  let taps = 0;
  while (!isKnockedOut(b, PLAYER_B) && taps < 500) {
    applyTap(b, PLAYER_A);
    taps++;
  }
  assert.ok(isKnockedOut(b, PLAYER_B));
  assert.ok(taps < 40, `za dużo tapów do KO: ${taps}`);
});

test('przy równym tempie żaden gracz nie dostaje KO', () => {
  const b = createBoard();
  for (let i = 0; i < 300; i++) {
    applyTap(b, PLAYER_A);
    applyTap(b, PLAYER_B);
  }
  assert.ok(!isKnockedOut(b, PLAYER_A) && !isKnockedOut(b, PLAYER_B));
  assert.ok(Math.abs(score(b, PLAYER_A) - score(b, PLAYER_B)) <= 2);
});

test('wzrost automatyczny nie zajmuje kratek przeciwnika i staje na froncie', () => {
  const b = createBoard();
  for (let i = 0; i < 200; i++) {
    grow(b, PLAYER_A);
    grow(b, PLAYER_B);
  }
  assert.equal(score(b, PLAYER_A) + score(b, PLAYER_B), b.w * b.h);
  assert.ok(Math.abs(score(b, PLAYER_A) - score(b, PLAYER_B)) <= b.w);
  assert.ok(!isKnockedOut(b, PLAYER_A) && !isKnockedOut(b, PLAYER_B));
});

// Kratki z wygranego Momentu: połowa do przodu, reszta na boki przy czubku (ADR 0007). Te same przypadki są w client/test/board_test.dart.
const cells = (b: ReturnType<typeof createBoard>, p: number) =>
  b.cells.flatMap((o, i) => (o === p ? [`${i % b.w},${Math.floor(i / b.w)}`] : [])).sort();

test('PERFEKT na pustej planszy: 3 kratki do przodu, 2 na boki przy czubku, a nie sama linia', () => {
  const b = createBoard();
  claimMany(b, PLAYER_A, 5);
  assert.deepEqual(cells(b, PLAYER_A), ['5,14', '6,14', '6,15', '6,16', '6,17', '7,14']);
  const c = createBoard();
  claimMany(c, PLAYER_B, 5);
  assert.deepEqual(cells(c, PLAYER_B), ['5,3', '6,0', '6,1', '6,2', '6,3', '7,3']);
});

test('DOBRZE (3 kratki): 2 do przodu i 1 na bok przy czubku', () => {
  const b = createBoard();
  claimMany(b, PLAYER_A, 3);
  assert.deepEqual(cells(b, PLAYER_A), ['5,15', '6,15', '6,16', '6,17']);
});

test('pierwsza kratka grotu to ta sama kratka co zwykły atak', () => {
  const a = createBoard();
  const b = createBoard();
  for (let i = 0; i < 6; i++) grow(a, PLAYER_A), grow(b, PLAYER_A);
  claimMany(a, PLAYER_A, 1);
  applyTap(b, PLAYER_A);
  assert.deepEqual(a.cells, b.cells);
});

test('w grocie kratka przeciwnika ma pierwszeństwo przed pustą w tej samej odległości', () => {
  const b = createBoard();
  // A ma kolumnę do rzędu 10, B stoi tuż obok czubka, po lewej i z przodu.
  for (let y = 10; y <= 16; y++) b.cells[y * b.w + 6] = PLAYER_A;
  for (let y = 1; y <= 9; y++) b.cells[y * b.w + 6] = PLAYER_B;
  for (let y = 1; y <= 9; y++) b.cells[y * b.w + 5] = PLAYER_B;
  b.cells[9 * b.w + 5] = PLAYER_B;
  b.cells[10 * b.w + 5] = PLAYER_B;
  claimMany(b, PLAYER_A, 2);
  // Czubek: kratka B przed kolumną (6,9). Druga: (5,9) B obok czubka, a nie pusta (7,9).
  assert.equal(get(b, [6, 9]), PLAYER_A);
  assert.equal(get(b, [5, 9]), PLAYER_A);
  assert.equal(get(b, [7, 9]), 0);
});

test('same wygrane PERFEKTY nadal prowadzą do nokautu', () => {
  const b = createBoard();
  let moments = 0;
  while (!isKnockedOut(b, PLAYER_B) && moments < 100) {
    claimMany(b, PLAYER_A, 5);
    moments++;
  }
  assert.ok(isKnockedOut(b, PLAYER_B));
  assert.ok(moments <= 12, `za dużo Momentów do KO: ${moments}`);
});

// Wzrost rzędami od bazy (ADR 0008). Te same przypadki są w client/test/board_test.dart.
test('wzrost wypełnia najpierw cały rząd bazy od środka na boki, potem rząd wyżej', () => {
  const b = createBoard();
  for (let i = 0; i < 4; i++) grow(b, PLAYER_A);
  assert.deepEqual(cells(b, PLAYER_A), ['4,17', '5,17', '6,17', '7,17', '8,17']);
  for (let i = 0; i < 8; i++) grow(b, PLAYER_A);
  assert.equal(cells(b, PLAYER_A).length, b.w, 'cały rząd bazy');
  assert.ok(cells(b, PLAYER_A).every((c) => c.endsWith(',17')));
  grow(b, PLAYER_A);
  assert.deepEqual(cells(b, PLAYER_A).filter((c) => c.endsWith(',16')), ['6,16']);
  const c = createBoard();
  for (let i = 0; i < 12; i++) grow(c, PLAYER_B);
  assert.ok(cells(c, PLAYER_B).every((x) => x.endsWith(',0')) && cells(c, PLAYER_B).length === c.w);
});
