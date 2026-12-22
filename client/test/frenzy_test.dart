// Tryb Szał w porcie Dart: te same przypadki co server/test/frenzy.test.ts (ADR 0009 i 0020).

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/game/board.dart';
import 'package:paper_square_fighters/game/frenzy.dart';
import 'package:paper_square_fighters/game/moment.dart';

Board replay(List<int> sides) {
  final b = Board();
  for (final s in sides) {
    b.grow(s);
  }
  return b;
}

/// Po jednym tapie na stronę i tick, aż kartka będzie pełna: front w połowie, po 9 rzędów.
(Board, Clash) fullBoard() {
  final b = Board();
  final c = Clash();
  while (!c.on) {
    frenzyTick(b, 1, 1, playerA, overtime: false, clash: c);
  }
  return (b, c);
}

/// Środkowa kolumna od góry (baza B) do dołu (baza A).
String middle(Board b) => [for (var y = 0; y < b.h; y++) b.get(Point(6, y))].join();

void main() {
  test('rng: ten sam ciąg co serwer (mulberry32)', () {
    final r = rng(42);
    expect([r(), r(), r()].map((x) => (x * 1e9).round()), [601103752, 448290559, 852465793]);
  });

  test('kolejność w ticku: mniej tapów zaczyna, przy równej liczbie strona z ziarna i numeru ticku', () {
    expect(frenzyFirst(42, 7, 1, 3), playerA);
    expect(frenzyFirst(42, 7, 3, 1), playerB);
    final seq = [for (var t = 0; t < 12; t++) frenzyFirst(42, t, 2, 2)];
    expect(seq, [2, 2, 2, 1, 1, 2, 2, 1, 2, 1, 1, 1]);
    expect([for (var t = 0; t < 12; t++) frenzyFirst(7, t, 2, 2)], isNot(seq), reason: 'inne ziarno, inna kolejność');
  });

  test('przed spotkaniem tap to jedna pusta kratka, rzędami od bazy', () {
    final b = Board();
    frenzyTick(b, 1, 0, playerA, overtime: false, clash: Clash());
    expect(b.cells, replay([playerA]).cells);
    expect(b.score(playerA), 2);
  });

  test('tapy obu graczy rozliczane naprzemiennie od strony, która zaczyna', () {
    final b = Board();
    frenzyTick(b, 2, 3, playerB, overtime: false, clash: Clash());
    expect(b.cells, replay([playerB, playerA, playerB, playerA, playerB]).cells);
    expect(b.score(playerA), 3);
    expect(b.score(playerB), 4);
  });

  test('w dogrywce tap daje 2 kratki', () {
    final b = Board();
    frenzyTick(b, 1, 1, playerA, overtime: true, clash: Clash());
    expect(b.cells, replay([playerA, playerA, playerB, playerB]).cells);
    expect(b.score(playerA), 3);
  });

  test('nokaut w trakcie ticku kończy rozliczanie: tapy po nokaucie przepadają', () {
    final (b, c) = fullBoard();
    frenzyTick(b, 11, 0, playerA, overtime: false, clash: c); // do nokautu brakuje jednego tapu
    expect(b.isKnockedOut(playerB), isFalse);
    frenzyTick(b, 3, 3, playerA, overtime: false, clash: c);
    expect(b.isKnockedOut(playerB), isTrue, reason: 'B dalej znokautowany: jego tapy się nie liczyły');
    expect(frenzyVerdict(b, overtime: false, elapsedMs: 1000), const FrenzyVerdict(playerA, 'ko'));
  });

  test('kartka zapełnia się cała, po połowie, i dopiero wtedy ruszają szpice', () {
    final b = Board();
    final c = Clash();
    for (var i = 0; i < 115; i++) {
      frenzyTick(b, 1, 1, playerA, overtime: false, clash: c);
    }
    expect(c.on, isFalse, reason: 'została pusta kratka u każdego');
    expect(b.score(empty), 2);
    frenzyTick(b, 1, 1, playerA, overtime: false, clash: c);
    expect(c.on, isTrue);
    expect([b.score(playerA), b.score(playerB)], [117, 117]);
    expect(middle(b), '222222222111111111');
  });

  test('szpica: tap zabiera rywalowi jedną kratkę w środkowej kolumnie, tap rywala ją cofa', () {
    final (b, c) = fullBoard();
    final start = [...b.cells];
    void taps(int a, int bb) => frenzyTick(b, a, bb, playerA, overtime: false, clash: c);
    taps(3, 0);
    expect(middle(b), '222222111111111111');
    expect([b.score(playerA), b.score(playerB)], [120, 114]);
    taps(0, 3);
    expect(b.cells, start);
    taps(0, 2);
    expect(middle(b), '222222222221111111', reason: 'szpica B idzie tą samą kolumną');
    taps(5, 5);
    expect(middle(b), '222222222221111111', reason: 'równe tempo trzyma front');
  });

  test('nokaut ze środka kartki to 12 tapów przewagi, a odcięte kratki nie wracają do wypełniania', () {
    for (final p in [playerA, playerB]) {
      final (b, c) = fullBoard();
      void taps(int n) =>
          frenzyTick(b, p == playerA ? n : 0, p == playerB ? n : 0, p, overtime: false, clash: c);
      taps(11);
      expect(b.cells, contains(empty), reason: 'szpica odcięła część terenu');
      expect(frenzyVerdict(b, overtime: false, elapsedMs: 1000), isNull);
      taps(1);
      expect(frenzyVerdict(b, overtime: false, elapsedMs: 1000), FrenzyVerdict(p, 'ko'));
    }
  });

  test('pod bazą tap rywala cofa tylko ostatnią kratkę: nokaut to zawsze 12 tapów przewagi', () {
    for (final p in [playerA, playerB]) {
      for (var held = 8; held <= 11; held++) {
        final (b, c) = fullBoard();
        void tap(int mine, int theirs) => frenzyTick(b, p == playerA ? mine : theirs, p == playerA ? theirs : mine, p,
            overtime: false, clash: c);
        tap(held, 0);
        for (var i = 0; i < 5; i++) {
          tap(0, 1); // rywal odpowiada tap za tap
          tap(1, 0);
        }
        tap(0, 3);
        tap(3 + 11 - held, 0);
        expect(b.isKnockedOut(opponentOf(p)), isFalse, reason: 'przewaga 11, szpica stała na $held');
        tap(1, 0);
        expect(b.isKnockedOut(opponentOf(p)), isTrue, reason: 'przewaga 12, szpica stała na $held');
      }
    }
  });

  test('nierówne wypełnienie: szybszy zaczyna szpicę bliżej bazy rywala i potrzebuje mniej tapów', () {
    final b = Board();
    final c = Clash();
    while (!c.on) {
      frenzyTick(b, 2, 1, playerA, overtime: false, clash: c);
    }
    expect(b.cells, isNot(contains(empty)));
    expect(middle(b), '222222111111111111');
    frenzyTick(b, 8, 0, playerA, overtime: false, clash: c);
    expect(b.isKnockedOut(playerB), isFalse);
    frenzyTick(b, 1, 0, playerA, overtime: false, clash: c);
    expect(b.isKnockedOut(playerB), isTrue, reason: '5 rzędów i 4 kratki wokół bazy');
  });

  test('w dogrywce tap przesuwa szpicę o 2 kratki', () {
    final (b, c) = fullBoard();
    frenzyTick(b, 1, 0, playerA, overtime: true, clash: c);
    expect(middle(b), '222222211111111111');
    frenzyTick(b, 0, 1, playerA, overtime: true, clash: c);
    expect(middle(b), '222222222111111111');
  });

  test('szybszy o 3 tapy/s nokautuje, choć rywal cały czas się broni', () {
    final (b, c) = fullBoard();
    var s = 0;
    for (; s < 10 && !b.isKnockedOut(playerB); s++) {
      for (var i = 0; i < 12; i++) {
        frenzyTick(b, 1, i % 4 == 0 ? 0 : 1, playerB, overtime: false, clash: c);
      }
    }
    expect(b.isKnockedOut(playerB), isTrue);
    expect(s, 4, reason: '12 tapów przewagi po 3 na sekundę');
  });

  test('koniec walki: przed 30 s gramy dalej, po 30 s więcej kratek wygrywa', () {
    final b = replay([playerB]);
    expect(frenzyVerdict(b, overtime: false, elapsedMs: frenzyFightMs - 100), isNull);
    expect(frenzyVerdict(b, overtime: false, elapsedMs: frenzyFightMs), const FrenzyVerdict(playerB, 'cells'));
  });

  test('dogrywka tylko przy remisie w kratkach po 30 s, do 15 s, potem remis albo więcej kratek', () {
    final b = Board();
    expect(frenzyVerdict(b, overtime: false, elapsedMs: frenzyFightMs), FrenzyVerdict.overtime);
    expect(frenzyVerdict(b, overtime: true, elapsedMs: frenzyOvertimeMs - 100), isNull);
    expect(frenzyVerdict(b, overtime: true, elapsedMs: frenzyOvertimeMs), const FrenzyVerdict(0, 'draw'));
    b.grow(playerA);
    expect(frenzyVerdict(b, overtime: true, elapsedMs: frenzyOvertimeMs), const FrenzyVerdict(playerA, 'cells'));
  });

  test('bot Szału: tempo z poziomu (łatwy 5, normalny 7, trudny 9 tapów/s) z lekkim rozrzutem', () {
    expect(frenzyBotTapsPerS, {'easy': 5, 'normal': 7, 'hard': 9});
    var carry = 0.0;
    var taps = 0;
    for (var i = 0; i < 100; i++) {
      final out = frenzyBotTaps(carry, 7, 100, () => 0.5);
      carry = out.carry;
      taps += out.taps;
    }
    expect(taps, inInclusiveRange(69, 70));
    final r = rng(5);
    carry = 0;
    taps = 0;
    final perTick = <int>{};
    for (var i = 0; i < 100; i++) {
      final out = frenzyBotTaps(carry, 9, 100, r);
      carry = out.carry;
      taps += out.taps;
      perTick.add(out.taps);
    }
    expect(taps, inInclusiveRange(80, 100));
    expect(perTick.length, greaterThan(1));
  });

  group('mecz offline', () {
    FrenzyMatch play({required int seed, required int playerTapsPerTick, int bot = 7}) {
      final m = FrenzyMatch(seed: seed, botTapsPerS: bot, random: Random(seed).nextDouble);
      for (var i = 0; i < 500 && m.result == null; i++) {
        for (var k = 0; k < playerTapsPerTick; k++) {
          m.tap();
        }
        m.step();
      }
      return m;
    }

    test('bierny gracz przegrywa z botem, szybki wygrywa nokautem', () {
      expect(play(seed: 1, playerTapsPerTick: 0).result?.winner, playerB);
      final fast = play(seed: 1, playerTapsPerTick: 2, bot: 5);
      expect(fast.result, const FrenzyVerdict(playerA, 'ko'));
    });

    test('ten sam przebieg z tego samego ziarna i tapów', () {
      expect(play(seed: 3, playerTapsPerTick: 1).board.cells, play(seed: 3, playerTapsPerTick: 1).board.cells);
    });

    test('bez tapów: remis po 30 s, dogrywka 15 s, remis; tap po końcu się nie liczy', () {
      final m = FrenzyMatch(seed: 1, botTapsPerS: 0, random: () => 0.5);
      var steps = 0;
      for (; steps < 1000 && m.result == null; steps++) {
        m.step();
      }
      expect(m.overtime, isTrue, reason: 'bez tapów remis 1:1 po 30 s');
      expect(steps, 301 + 150);
      expect(m.result, const FrenzyVerdict(0, 'draw'));
      m.tap();
      m.step();
      expect(m.board.score(playerA), 1);
    });
  });
}
