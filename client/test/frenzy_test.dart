// Tryb Szał w porcie Dart: te same przypadki co server/test/frenzy.test.ts (ADR 0009).

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/game/board.dart';
import 'package:paper_square_fighters/game/frenzy.dart';
import 'package:paper_square_fighters/game/moment.dart';

Board replay(List<int> sides) {
  final b = Board();
  for (final s in sides) {
    b.claim(s);
  }
  return b;
}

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

  test('tap to jedna kratka według reguły ataku, nie piramida', () {
    final b = Board();
    frenzyTick(b, 1, 0, playerA, overtime: false);
    expect(b.cells, replay([playerA]).cells);
    expect(b.score(playerA), 2);
  });

  test('tapy obu graczy rozliczane naprzemiennie od strony, która zaczyna', () {
    final b = Board();
    frenzyTick(b, 2, 3, playerB, overtime: false);
    expect(b.cells, replay([playerB, playerA, playerB, playerA, playerB]).cells);
    expect(b.score(playerA), 3);
    expect(b.score(playerB), 4);
  });

  test('w dogrywce tap daje 2 kratki (dwa razy claim)', () {
    final b = Board();
    frenzyTick(b, 1, 1, playerA, overtime: true);
    expect(b.cells, replay([playerA, playerA, playerB, playerB]).cells);
    expect(b.score(playerA), 3);
  });

  test('nokaut w trakcie ticku kończy rozliczanie: tapy po nokaucie przepadają', () {
    final b = Board();
    var n = 0;
    for (;;) {
      final probe = replay([for (var i = 0; i <= n; i++) playerA]);
      if (probe.isKnockedOut(playerB)) break;
      b.claim(playerA);
      n++;
    }
    expect(n, inInclusiveRange(1, 39));
    frenzyTick(b, 3, 3, playerA, overtime: false);
    expect(b.isKnockedOut(playerB), isTrue, reason: 'B dalej znokautowany: jego tapy się nie liczyły');
    expect(frenzyVerdict(b, overtime: false, elapsedMs: 1000), const FrenzyVerdict(playerA, 'ko'));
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
    b.claim(playerA);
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
