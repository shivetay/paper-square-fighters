// Zasady planszy w porcie Dart: te same przypadki co server/test/board.test.ts.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/game/board.dart';

List<String> cellsOf(Board b, int p) => [
      for (var i = 0; i < b.cells.length; i++)
        if (b.cells[i] == p) '${i % b.w},${i ~/ b.w}',
    ]..sort();

void main() {
  test('PERFEKT na pustej planszy: czubek 4 kratki do przodu i cała piramida pod nim', () {
    final b = Board()..claimMany(playerA, 5);
    expect(cellsOf(b, playerA), [
      '3,17', '4,16', '4,17', '5,15', '5,16', '5,17', '6,13', '6,14', '6,15', '6,16', '6,17', '7,15', '7,16', '7,17', //
      '8,16', '8,17', '9,17',
    ]);
    final c = Board()..claimMany(playerB, 5);
    expect(cellsOf(c, playerB), [
      '3,0', '4,0', '4,1', '5,0', '5,1', '5,2', '6,0', '6,1', '6,2', '6,3', '6,4', '7,0', '7,1', '7,2', '8,0', '8,1', //
      '9,0',
    ]);
  });

  test('DOBRZE i OK (2 do przodu) dają małą piramidę, bonus (1) jedną kratkę', () {
    for (final n in [3, 2]) {
      final b = Board()..claimMany(playerA, n);
      expect(cellsOf(b, playerA), ['5,17', '6,15', '6,16', '6,17', '7,17'], reason: 'n=$n');
    }
    expect(cellsOf(Board()..claimMany(playerA, 1), playerA), ['6,16', '6,17']);
  });

  test('claimMany zwraca wszystkie kratki zamalowane przez gracza (czubek i piramida)', () {
    final b = Board();
    for (var i = 0; i < 13; i++) {
      b.grow(playerA);
    }
    final before = b.score(playerA);
    final gained = b.claimMany(playerA, 5);
    expect(gained, b.score(playerA) - before);
    expect(gained, greaterThan(5));
  });

  test('Moment Finałowy (10): czubek 7 do przodu i cała piramida pod nim', () {
    final all = cellsOf(Board()..claimMany(playerA, 10), playerA);
    expect(all.length, 50);
    expect(['6,10', '6,11', '5,12', '6,12', '7,12'].every(all.contains), isTrue);
    expect(all.contains('6,9'), isFalse);
  });

  test('pierwsza kratka z Momentu to ta sama kratka co zwykły atak', () {
    final a = Board(), b = Board();
    for (var i = 0; i < 6; i++) {
      a.grow(playerA);
      b.grow(playerA);
    }
    a.claimMany(playerA, 1);
    b.claim(playerA);
    expect(a.cells, b.cells);
  });

  test('kratka z boku: przy tym samym poziomie piramidy kratka przeciwnika przed pustą', () {
    final b = Board();
    b.cells[16 * b.w + 6] = playerA; // czubek (6,15) po 2 kratkach do przodu
    b.cells[15 * b.w + 6] = playerA;
    expect(b.pickSlope(playerA, const Point(6, 15)), const Point(5, 17));
    b.cells[17 * b.w + 7] = playerB;
    expect(b.pickSlope(playerA, const Point(6, 15)), const Point(7, 17));
  });

  test('kolejne PERFEKTY budują piramidę: zbocza 45° od krawędzi do czubka', () {
    final b = Board();
    for (var i = 0; i < 4; i++) {
      b.claimMany(playerA, 5);
    }
    int width(int y) => cellsOf(b, playerA).where((c) => c.endsWith(',$y')).length;
    expect([8, 7, 6, 5, 4, 3, 2, 1, 0].map(width).toList(), [13, 11, 9, 7, 5, 3, 1, 1, 0]);
  });

  test('same wygrane PERFEKTY nadal prowadzą do nokautu', () {
    final b = Board();
    var moments = 0;
    while (!b.isKnockedOut(playerB) && moments < 100) {
      b.claimMany(playerA, 5);
      moments++;
    }
    expect(b.isKnockedOut(playerB), isTrue);
    expect(moments, lessThanOrEqualTo(12));
  });

  // Wzrost rzędami od bazy (ADR 0008).
  test('wzrost wypełnia najpierw cały rząd bazy od środka na boki, potem rząd wyżej', () {
    final b = Board();
    for (var i = 0; i < 4; i++) {
      b.grow(playerA);
    }
    expect(cellsOf(b, playerA), ['4,17', '5,17', '6,17', '7,17', '8,17']);
    for (var i = 0; i < 8; i++) {
      b.grow(playerA);
    }
    expect(cellsOf(b, playerA).length, b.w);
    expect(cellsOf(b, playerA).every((c) => c.endsWith(',17')), isTrue);
    b.grow(playerA);
    expect(cellsOf(b, playerA).where((c) => c.endsWith(',16')), ['6,16']);
    final c = Board();
    final order = <String>[];
    for (var i = 0; i < 4; i++) {
      final before = cellsOf(c, playerB);
      c.grow(playerB);
      order.addAll(cellsOf(c, playerB).where((x) => !before.contains(x)));
    }
    expect(order, ['7,0', '5,0', '8,0', '4,0'], reason: 'B: od środka, najpierw lewa z perspektywy B');
    for (var i = 4; i < 12; i++) {
      c.grow(playerB);
    }
    expect(cellsOf(c, playerB).length == c.w && cellsOf(c, playerB).every((x) => x.endsWith(',0')), isTrue);
  });
}
