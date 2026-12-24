// Tryb Combo w porcie Dart: te same przypadki co server/test/combo.test.ts, plus trening i mnożnik na ekranie.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/feedback/settings.dart';
import 'package:paper_square_fighters/game/board.dart';
import 'package:paper_square_fighters/game/combo.dart';
import 'package:paper_square_fighters/game/moment.dart';
import 'package:paper_square_fighters/main.dart';
import 'package:paper_square_fighters/training_screen.dart';
import 'package:paper_square_fighters/ui/board_view.dart';
import 'package:paper_square_fighters/ui/combo_badge.dart';
import 'package:paper_square_fighters/ui/countdown.dart';
import 'package:paper_square_fighters/ui/match_hud.dart';
import 'package:paper_square_fighters/ui/tap_button.dart';

void main() {
  setUpAll(gameSettings.skipTutorial); // bez karteczek; samouczek sprawdza tutorial_test.dart

  setUpAll(() async {
    final font = FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'));
    await font.load();
  });

  const m = MomentSpec(id: 1, startAt: 1000, perfectAt: 2200);
  // Tap [ms] po idealnej chwili; null = brak tapu.
  TapResult tap(int? ms) => gradeTap(m, ms == null ? null : m.perfectAt + ms);

  group('zasady', () {
    test('mnożnik kolejnych PERFECTÓW: 1, 2, 4, 8 i dalej 8', () {
      expect([0, 1, 2, 3, 4, 40].map(comboNext), [1, 2, 4, 8, 8, 8]);
    });

    test('serię podtrzymuje tylko PERFECT: 40 ms tak, a 41 ms, OK, pudło, falstart i brak tapu zerują', () {
      expect(comboStreak(2, tap(40).grade), 3);
      expect(comboStreak(2, tap(-40).grade), 3);
      for (final ms in [41, 200, 201, -401, null]) {
        expect(comboStreak(2, tap(ms).grade), 0, reason: '$ms ms');
      }
    });

    test('kratki zwycięzcy: siła oceny razy mnożnik', () {
      var streaks = (0, 0);
      final cells = <int>[];
      for (var i = 0; i < 5; i++) {
        final r = resolveCombo(m, tap(0), tap(null), streaks);
        cells.add(r.outcome.cells);
        streaks = r.streaks;
      }
      expect(cells, [5, 10, 20, 40, 40]);
      expect(streaks, (5, 0));
    });

    test('ta sama ocena odejmuje 1 przed mnożeniem', () {
      expect(resolveCombo(m, tap(5), tap(20), (2, 0)).outcome.cells, 16);
    });

    test('PERFECT przegrany z bliższym PERFECTEM podtrzymuje serię, a mnożnik liczy się zwycięzcy', () {
      final r = resolveCombo(m, tap(20), tap(5), (3, 1));
      expect([r.outcome.winner, r.outcome.cells, r.outcome.bonus], [1, 8, [0, 0]]);
      expect(r.streaks, (4, 2));
    });

    test('dwa PERFECTY równo co do ms: nikt nie dostaje kratek, obie serie rosną', () {
      final r = resolveCombo(m, tap(7), tap(-7), (1, 0));
      expect(r.outcome.winner, isNull);
      expect(r.streaks, (2, 1));
    });

    test('wygrana słabszą oceną nie ma mnożnika i zeruje serię', () {
      final r = resolveCombo(m, tap(90), tap(null), (3, 3));
      expect(r.outcome.cells, 3);
      expect(r.streaks, (0, 0));
    });

    test('bonus za falstart rywala jest bez mnożnika', () {
      final r = resolveCombo(m, tap(0), tap(-500), (3, 2));
      expect([r.outcome.winner, r.outcome.cells, r.outcome.bonus], [0, 40, [1, 0]]);
      expect(r.streaks, (4, 0));
    });

    test('harmonogram jak w Momencie, ale ostatni Moment bez podwójnej siły', () {
      for (var seed = 1; seed < 50; seed++) {
        final s = comboSchedule(Random(seed));
        expect(s.every((x) => x.multiplier == 1), isTrue);
        expect(s.map((x) => x.perfectAt), schedule(Random(seed)).map((x) => x.perfectAt));
      }
    });

    test('plansza 19×26 z bazami na środku, wzrost co 300 ms', () {
      final b = comboBoard();
      expect([b.w, b.h, b.cells.length], [19, 26, 494]);
      expect([b.bases[playerA], b.bases[playerB]], const [Point(9, 25), Point(9, 0)]);
      expect(comboGrowthEveryMs, 300);
    });

    test('kratki na pustej planszy: piramidy ×1, ×2, ×4 i ×8', () {
      for (final p in [playerA, playerB]) {
        expect([5, 10, 20, 40].map((n) => (comboBoard()..claimMany(p, n)).score(p)), [17, 50, 177, 370]);
      }
    });

    test('cztery PERFECTY z rzędu bez odpowiedzi rywala to nokaut', () {
      final b = comboBoard();
      expect([
        for (final n in [5, 10, 20, 40]) (b..claimMany(playerA, n)).isKnockedOut(playerB)
      ], [false, false, false, true]);
    });
  });

  group('ekran', () {
    void phone(WidgetTester tester, [Size size = const Size(360, 800), double scale = 1]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }

    Future<void> tapNow(WidgetTester tester) async {
      final g = await tester.startGesture(tester.getCenter(find.byType(DoodleTapButton)));
      await g.up();
    }

    testWidgets('Combo z menu otwiera trening na dużej planszy, Moment na zwykłej', (tester) async {
      await tester.pumpWidget(const PaperSquareFightersApp());
      for (final (mode, w, h) in [('Combo', 19, 26), ('Moment', 13, 18)]) {
        await tester.tap(find.bySemanticsLabel(mode));
        await tester.pump();
        await tester.tap(find.text('Play vs bot'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        final board = tester.widget<BoardView>(find.byType(BoardView)).board;
        expect((board.w, board.h), (w, h), reason: mode);
        Navigator.of(tester.element(find.byType(TrainingScreen))).pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }
    });

    testWidgets('trening Combo: dwa PERFECTY dają przy TAP ×2 i ×4, brak tapu chowa mnożnik', (tester) async {
      phone(tester);
      // Bot z ogromnym rozrzutem praktycznie nie trafia PERFECT.
      await tester.pumpWidget(const MaterialApp(home: TrainingScreen(combo: true, botSigmaMs: 1e7)));
      await tester.pump(); // Ticker liczy od pierwszej klatki
      await tester.pump(const Duration(milliseconds: 3000));
      Board board() => tester.widget<BoardView>(find.byType(BoardView)).board;
      await tester.pump(const Duration(milliseconds: 2400));
      expect(board().score(playerA), 1 + 8, reason: 'wzrost co 300 ms');

      Future<void> untilRing() async {
        // Okrąg od zera: do idealnej chwili zostaje 1200 ms.
        for (var i = 0; i < 6000 && (tester.widget<DoodleTapButton>(find.byType(DoodleTapButton)).ring ?? 0) == 0; i++) {
          await tester.pump(const Duration(milliseconds: 1));
        }
      }

      Finder flash(String text) => find.descendant(of: find.byType(ComboFlash), matching: find.bySemanticsLabel(text));
      for (final (i, label) in ['×2', '×4'].indexed) {
        await untilRing();
        await tester.pump(const Duration(milliseconds: 1199));
        await tapNow(tester);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(label), findsOneWidget);
        expect(find.bySemanticsLabel('TAP, next PERFECT $label'), findsOneWidget);
        // Pierwszy PERFECT to jeszcze nie combo; drugi daje błysk i kartonik.
        expect(find.byType(ComboCard), i == 0 ? findsNothing : findsOneWidget);
        expect(flash('Combo ×2'), i == 0 ? findsNothing : findsOneWidget);
      }
      await tester.pump(const Duration(milliseconds: comboShowMs));
      expect(flash('Combo ×2'), findsNothing, reason: 'błysk znika');
      expect(find.text('COMBO ×2'), findsOneWidget, reason: 'kartonik zostaje');
      expect(find.text('next PERFECT ×4'), findsOneWidget);
      await untilRing();
      await tester.pump(const Duration(milliseconds: 1500));
      expect(find.textContaining('×'), findsNothing);
      expect(find.bySemanticsLabel('TAP'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });

    for (final (size, scale) in [(const Size(320, 568), 1.3), (const Size(360, 800), 1.0), (const Size(360, 800), 2.0)]) {
      testWidgets('mnożnik rywala stoi przy jego awatarze i nie skraca czasu, ${size.width.toInt()} dp, skala $scale',
          (tester) async {
        phone(tester, size, scale);
        Widget bar(int combo) => MaterialApp(
              home: Scaffold(
                body: Align(
                  alignment: Alignment.topCenter,
                  child: MatchTopBar(
                      myScore: 120,
                      theirScore: 98,
                      label: '0:25',
                      rivalAvatar: const SizedBox.square(dimension: 52),
                      rivalName: 'Bot',
                      rivalCombo: combo),
                ),
              ),
            );
        await tester.pumpWidget(bar(1));
        final clock = tester.getRect(find.text('0:25'));
        expect(find.bySemanticsLabel('Opponent: Bot'), findsOneWidget);
        expect(find.textContaining('×'), findsNothing);
        await tester.pumpWidget(bar(8));
        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.text('0:25')), clock);
        final badge = tester.getRect(find.text('×8'));
        final avatar = tester.getRect(find.bySemanticsLabel('Opponent: Bot, next PERFECT ×8'));
        expect(badge.overlaps(avatar), isTrue, reason: '$badge $avatar');
        expect(badge.right <= size.width, isTrue);
      });
    }

    for (final (width, scale) in [(360.0, 1.0), (360.0, 1.3), (360.0, 2.0), (320.0, 1.3)]) {
      testWidgets('trzy tryby mieszczą się na ${width.toInt()} dp przy skali $scale, cele min. 48 dp', (tester) async {
        phone(tester, Size(width, 800), scale);
        await tester.pumpWidget(const PaperSquareFightersApp());
        expect(tester.takeException(), isNull);
        final rects = [for (final l in ['Moment', 'Frenzy', 'Combo']) tester.getRect(find.bySemanticsLabel(l))];
        for (final r in rects) {
          expect(r.left >= 0 && r.right <= width && r.width >= 48 && r.height >= 48, isTrue, reason: '$r');
        }
        if (scale == 1) expect(rects.map((r) => r.top).toSet(), hasLength(1), reason: 'jeden wiersz');
      });
    }

    for (final (size, scale) in [(const Size(320, 568), 1.3), (const Size(360, 800), 1.0), (const Size(360, 800), 2.0)]) {
      testWidgets('kartonik combo nie wchodzi na awatar ani pole TAP, ${size.width.toInt()} dp, skala $scale',
          (tester) async {
        phone(tester, size, scale);
        final chat = ChatController();
        addTearDown(chat.dispose);
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                height: 150 + 8 + resultSlotHeight,
                child: MatchBottomBar(
                  result: const SizedBox(),
                  avatar: 0,
                  chat: chat,
                  combo: 8,
                  nextCombo: 8,
                  actionSize: 150,
                  action: DoodleTapButton(size: 150, active: true, combo: 8, onTap: () {}),
                ),
              ),
            ),
          ),
        ));
        expect(tester.takeException(), isNull);
        final card = tester.getRect(find.byType(ComboCard));
        expect(card.overlaps(tester.getRect(find.byType(DoodleTapButton))), isFalse, reason: '$card');
        expect(card.overlaps(tester.getRect(find.bySemanticsLabel('You'))), isFalse, reason: '$card');
        expect(card.left >= 0 && card.width >= 90, isTrue, reason: '$card');
      });
    }

    for (final still in [false, true]) {
      testWidgets('kartonik combo zmienia kolor z mnożnikiem, ${still ? 'bez ruchu przy wyłączonych animacjach' : 'i się rusza'}',
          (tester) async {
        final inks = <Color?>{};
        for (final n in [2, 4, 8]) {
          await tester.pumpWidget(MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: still),
              child: Center(child: ComboCard(multiplier: n, next: 8)),
            ),
          ));
          final text = find.text('COMBO ×$n');
          inks.add(tester.widget<Text>(text).style!.color);
          final before = tester.getRect(text);
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.getRect(text) == before, still, reason: '×$n');
        }
        expect(inks, hasLength(3));
        expect(tester.hasRunningAnimations, !still);
      });
    }

    testWidgets('mnożnik przy TAP nie zabiera dotyku', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
          MaterialApp(home: Center(child: DoodleTapButton(size: 150, active: true, combo: 4, onTap: () => taps++))));
      await tester.tapAt(tester.getCenter(find.text('×4')));
      expect(taps, 1);
    });
  });
}
