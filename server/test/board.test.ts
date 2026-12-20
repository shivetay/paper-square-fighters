import { test } from 'node:test';
import assert from 'node:assert/strict';
import { claim as applyTap, createBoard, get, grow, isKnockedOut, PLAYER_A, PLAYER_B, score } from '../src/board';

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
