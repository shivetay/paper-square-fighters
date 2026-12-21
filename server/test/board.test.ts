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

// Kratki z wygranego Momentu: czubek ⌈2n/3⌉ do przodu i cała piramida pod nim (ADR 0008). Te same przypadki są w client/test/board_test.dart.
const cells = (b: ReturnType<typeof createBoard>, p: number) =>
  b.cells.flatMap((o, i) => (o === p ? [`${i % b.w},${Math.floor(i / b.w)}`] : [])).sort();

test('PERFEKT na pustej planszy: czubek 4 kratki do przodu i cała piramida pod nim', () => {
  const b = createBoard();
  claimMany(b, PLAYER_A, 5);
  assert.deepEqual(cells(b, PLAYER_A), [
    '3,17', '4,16', '4,17', '5,15', '5,16', '5,17', '6,13', '6,14', '6,15', '6,16', '6,17', '7,15', '7,16', '7,17',
    '8,16', '8,17', '9,17',
  ]);
  const c = createBoard();
  claimMany(c, PLAYER_B, 5);
  assert.deepEqual(cells(c, PLAYER_B), [
    '3,0', '4,0', '4,1', '5,0', '5,1', '5,2', '6,0', '6,1', '6,2', '6,3', '6,4', '7,0', '7,1', '7,2', '8,0', '8,1',
    '9,0',
  ]);
});

test('DOBRZE i OK (2 do przodu) dają małą piramidę, bonus (1) jedną kratkę', () => {
  for (const n of [3, 2]) {
    const b = createBoard();
    claimMany(b, PLAYER_A, n);
    assert.deepEqual(cells(b, PLAYER_A), ['5,17', '6,15', '6,16', '6,17', '7,17'], `n=${n}`);
  }
  const b = createBoard();
  claimMany(b, PLAYER_A, 1);
  assert.deepEqual(cells(b, PLAYER_A), ['6,16', '6,17']);
});

test('claimMany zwraca wszystkie kratki zamalowane przez gracza (czubek i piramida)', () => {
  const b = createBoard();
  for (let i = 0; i < 13; i++) grow(b, PLAYER_A);
  const before = score(b, PLAYER_A);
  const ch = claimMany(b, PLAYER_A, 5);
  assert.equal(ch.filter(([, , o]) => o === PLAYER_A).length, score(b, PLAYER_A) - before);
  assert.ok(score(b, PLAYER_A) - before > 5, 'piramida daje więcej kratek niż siła oceny');
});

test('Moment Finałowy (10): czubek 7 do przodu i cała piramida pod nim', () => {
  const c = createBoard();
  claimMany(c, PLAYER_A, 10);
  const all = cells(c, PLAYER_A);
  assert.equal(all.length, 50);
  assert.ok(['6,10', '6,11', '5,12', '6,12', '7,12'].every((x) => all.includes(x)), 'czubek i wierzchołek piramidy');
  assert.ok(!all.includes('6,9'));
});

test('pierwsza kratka z Momentu to ta sama kratka co zwykły atak', () => {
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

test('kolejne PERFEKTY budują piramidę: zbocza 45° od krawędzi do czubka', () => {
  const b = createBoard();
  for (let i = 0; i < 4; i++) claimMany(b, PLAYER_A, 5);
  const width = (y: number) => cells(b, PLAYER_A).filter((c) => c.endsWith(`,${y}`)).length;
  // Rzędy 8–17 pełne, wyżej każdy rząd o 2 kratki węższy, na górze czubek.
  assert.deepEqual([8, 7, 6, 5, 4, 3, 2, 1, 0].map(width), [13, 11, 9, 7, 5, 3, 1, 1, 0]);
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
  const order: string[] = [];
  for (let i = 0; i < 4; i++) {
    const before = cells(c, PLAYER_B);
    grow(c, PLAYER_B);
    order.push(...cells(c, PLAYER_B).filter((x) => !before.includes(x)));
  }
  assert.deepEqual(order, ['7,0', '5,0', '8,0', '4,0'], 'B: od środka, najpierw lewa z perspektywy B');
  for (let i = 4; i < 12; i++) grow(c, PLAYER_B);
  assert.ok(cells(c, PLAYER_B).every((x) => x.endsWith(',0')) && cells(c, PLAYER_B).length === c.w);
});
