// Zasady planszy w porcie Dart: te same przypadki co server/test/board.test.ts.

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/game/board.dart';

List<String> cellsOf(Board b, int p) => [
      for (var i = 0; i < b.cells.length; i++)
        if (b.cells[i] == p) '${i % b.w},${i ~/ b.w}',
    ]..sort();

void main() {
  test('PERFEKT na pustej planszy: 3 kratki do przodu, 2 na boki przy czubku, a nie sama linia', () {
    final b = Board()..claimMany(playerA, 5);
    expect(cellsOf(b, playerA), ['5,14', '6,14', '6,15', '6,16', '6,17', '7,14']);
    final c = Board()..claimMany(playerB, 5);
    expect(cellsOf(c, playerB), ['5,3', '6,0', '6,1', '6,2', '6,3', '7,3']);
  });

  test('DOBRZE (3 kratki): 2 do przodu i 1 na bok przy czubku', () {
    final b = Board()..claimMany(playerA, 3);
    expect(cellsOf(b, playerA), ['5,15', '6,15', '6,16', '6,17']);
  });

  test('OK (2 kratki): 1 do przodu i 1 na bok; Moment Finałowy (10): 5 do przodu i 5 na boki', () {
    final b = Board()..claimMany(playerA, 2);
    expect(cellsOf(b, playerA), ['5,16', '6,16', '6,17']);
    final c = Board()..claimMany(playerA, 10);
    final all = cellsOf(c, playerA);
    expect(all.length, 11);
    expect(['6,12', '6,13', '6,14', '6,15', '6,16'].every(all.contains), isTrue);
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

  test('w grocie kratka przeciwnika ma pierwszeństwo przed pustą w tej samej odległości', () {
    final b = Board();
    for (var y = 10; y <= 16; y++) {
      b.cells[y * b.w + 6] = playerA;
    }
    for (var y = 1; y <= 9; y++) {
      b.cells[y * b.w + 6] = playerB;
      b.cells[y * b.w + 5] = playerB;
    }
    b.cells[10 * b.w + 5] = playerB;
    b.claimMany(playerA, 2);
    expect(b.cells[9 * b.w + 6], playerA);
    expect(b.cells[9 * b.w + 5], playerA);
    expect(b.cells[9 * b.w + 7], empty);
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
}
