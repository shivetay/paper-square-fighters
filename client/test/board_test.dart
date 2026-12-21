// Zasady planszy w porcie Dart: te same przypadki co server/test/board.test.ts.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/game/board.dart';

List<String> cellsOf(Board b, int p) => [
      for (var i = 0; i < b.cells.length; i++)
        if (b.cells[i] == p) '${i % b.w},${i ~/ b.w}',
    ]..sort();

void main() {
  test('PERFEKT na pustej planszy: 4 kratki do przodu, 1 na bok u podstawy piramidy', () {
    final b = Board()..claimMany(playerA, 5);
    expect(cellsOf(b, playerA), ['5,17', '6,13', '6,14', '6,15', '6,16', '6,17']);
    final c = Board()..claimMany(playerB, 5);
    expect(cellsOf(c, playerB), ['6,0', '6,1', '6,2', '6,3', '6,4', '7,0']);
  });

  test('DOBRZE (3 kratki): 2 do przodu i 1 na bok u podstawy', () {
    final b = Board()..claimMany(playerA, 3);
    expect(cellsOf(b, playerA), ['5,17', '6,15', '6,16', '6,17']);
  });

  test('pierwsza kratka grotu to ta sama kratka co zwykły atak', () {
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

  test('kolejne PERFEKTY budują piramidę: zbocza od krawędzi w stronę czubka', () {
    final b = Board();
    for (var i = 0; i < 4; i++) {
      b.claimMany(playerA, 5);
    }
    int width(int y) => cellsOf(b, playerA).where((c) => c.endsWith(',$y')).length;
    for (var y = 17; y > 6; y--) {
      expect(width(y), greaterThanOrEqualTo(width(y - 1)), reason: 'rząd $y');
    }
    expect(width(17), 3, reason: 'podstawa piramidy po 4 kratkach z boku');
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
    for (var i = 0; i < 12; i++) {
      c.grow(playerB);
    }
    expect(cellsOf(c, playerB).length == c.w && cellsOf(c, playerB).every((x) => x.endsWith(',0')), isTrue);
  });
}
