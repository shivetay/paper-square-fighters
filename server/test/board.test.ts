import { test } from 'node:test';
import assert from 'node:assert/strict';
import { claim as applyTap, claimMany, createBoard, pickSlope, get, grow, isKnockedOut, PLAYER_A, PLAYER_B, score } from '../src/board';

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

// Kratki z wygranego Momentu: połowa do przodu (ADR 0007), reszta w piramidę pod czubkiem (ADR 0008). Te same przypadki są w client/test/board_test.dart.
const cells = (b: ReturnType<typeof createBoard>, p: number) =>
  b.cells.flatMap((o, i) => (o === p ? [`${i % b.w},${Math.floor(i / b.w)}`] : [])).sort();

test('PERFEKT na pustej planszy: 4 kratki do przodu, 1 na bok u podstawy piramidy', () => {
  const b = createBoard();
  claimMany(b, PLAYER_A, 5);
  assert.deepEqual(cells(b, PLAYER_A), ['5,17', '6,13', '6,14', '6,15', '6,16', '6,17']);
  const c = createBoard();
  claimMany(c, PLAYER_B, 5);
  assert.deepEqual(cells(c, PLAYER_B), ['6,0', '6,1', '6,2', '6,3', '6,4', '7,0']);
});

test('DOBRZE (3 kratki): 2 do przodu i 1 na bok u podstawy', () => {
  const b = createBoard();
  claimMany(b, PLAYER_A, 3);
  assert.deepEqual(cells(b, PLAYER_A), ['5,17', '6,15', '6,16', '6,17']);
});

test('pierwsza kratka grotu to ta sama kratka co zwykły atak', () => {
  const a = createBoard();
  const b = createBoard();
  for (let i = 0; i < 6; i++) grow(a, PLAYER_A), grow(b, PLAYER_A);
  claimMany(a, PLAYER_A, 1);
  applyTap(b, PLAYER_A);
  assert.deepEqual(a.cells, b.cells);
});

test('kratka z boku: przy tym samym poziomie piramidy kratka przeciwnika przed pustą', () => {
  const b = createBoard();
  b.cells[16 * b.w + 6] = PLAYER_A; // czubek (6,15) po 2 kratkach do przodu
  b.cells[15 * b.w + 6] = PLAYER_A;
  assert.deepEqual(pickSlope(b, PLAYER_A, [6, 15]), [5, 17], 'bez rywala: lewa z perspektywy A');
  b.cells[17 * b.w + 7] = PLAYER_B; // (5,17) i (7,17) mają ten sam poziom piramidy
  assert.deepEqual(pickSlope(b, PLAYER_A, [6, 15]), [7, 17]);
});

test('kolejne PERFEKTY budują piramidę: zbocza od krawędzi w stronę czubka', () => {
  const b = createBoard();
  for (let i = 0; i < 4; i++) claimMany(b, PLAYER_A, 5);
  const width = (y: number) => cells(b, PLAYER_A).filter((c) => c.endsWith(`,${y}`)).length;
  // Szerokość terenu maleje od bazy w stronę czubka.
  for (let y = 17; y > 6; y--) assert.ok(width(y) >= width(y - 1), `rząd ${y}: ${width(y)} < ${width(y - 1)}`);
  assert.equal(width(17), 3, 'podstawa piramidy po 4 kratkach z boku');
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
