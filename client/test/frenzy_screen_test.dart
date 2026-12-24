// Tryb Szał w kliencie: przełącznik w menu, trening offline z botem, licznik tapów/s (ADR 0009).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/feedback/settings.dart';
import 'package:paper_square_fighters/frenzy_training_screen.dart';
import 'package:paper_square_fighters/main.dart';
import 'package:paper_square_fighters/menu_screen.dart';
import 'package:paper_square_fighters/training_screen.dart';
import 'package:paper_square_fighters/ui/avatars.dart';
import 'package:paper_square_fighters/ui/frenzy_hud.dart';
import 'package:paper_square_fighters/ui/tap_button.dart';

void main() {
  setUpAll(gameSettings.skipTutorial); // bez karteczek; samouczek sprawdza tutorial_test.dart

  setUpAll(() async {
    final font = FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'));
    await font.load();
  });

  test('licznik tapów/s: liczba pojedyncza tylko dla 1', () {
    expect([0, 1, 2, 12].map(tapRateText), ['0 taps/s', '1 tap/s', '2 taps/s', '12 taps/s']);
    expect(frenzyClock(14200, overtime: true), 'OVERTIME 0:15');
    expect(frenzyClock(-50, overtime: false), '0:00');
  });

  test('licznik tapów/s liczy tylko ostatnią sekundę', () {
    final r = TapRate()
      ..add(0)
      ..add(500)
      ..add(900);
    expect(r.perSecond(950), 3);
    expect(r.perSecond(1400), 2);
    expect(r.perSecond(2000), 0);
  });

  testWidgets('przełącznik „Moment / Szał” w menu: Szał i poziom bota trafiają do treningu Szału', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    expect(tester.getSemantics(find.bySemanticsLabel('Moment')), isSemantics(isSelected: true));
    await tester.tap(find.bySemanticsLabel('Frenzy'));
    await tester.tap(find.bySemanticsLabel('hard'));
    await tester.pump();
    expect(tester.getSemantics(find.bySemanticsLabel('Frenzy')), isSemantics(isSelected: true));

    await tester.tap(find.text('Play vs bot'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(TrainingScreen), findsNothing);
    final screen = tester.widget<FrenzyTrainingScreen>(find.byType(FrenzyTrainingScreen));
    expect(screen.botTapsPerS, 9);
    expect(screen.botFace, BotFace.terminator);
    expect(botSigmaMs, isNotEmpty, reason: 'Moment ma dalej swoje poziomy precyzji');
  });

  group('trening Szału', () {
    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: FrenzyTrainingScreen(botTapsPerS: 5)));
    }

    Future<void> tapButton(WidgetTester tester) async {
      final g = await tester.startGesture(tester.getCenter(find.byType(DoodleTapButton)));
      await g.up();
    }

    testWidgets('tap w odliczaniu nic nie daje, w walce zamalowuje kratkę i liczy tapy/s', (tester) async {
      await open(tester);
      await tapButton(tester);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.bySemanticsLabel('Score: you 1, Bot 1'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 50));
      for (var i = 0; i < 6; i++) {
        await tapButton(tester);
      }
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('6 taps/s'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Score: you 7,')), findsOneWidget, reason: 'baza + 6 kratek z tapów');
      expect(find.text('0:30'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('bierny gracz przegrywa z botem, kartka z wynikiem, „Następny mecz” zaczyna od nowa', (tester) async {
      await open(tester);
      await tester.pump(const Duration(seconds: 3));
      for (var i = 0; i < 50 && find.text('Next match').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('Defeat'), findsWidgets);
      await tester.tap(find.text('Next match'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Next match'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('cele dotyku na ekranie Szału mają co najmniej 48×48', (tester) async {
      await open(tester);
      await tester.pump(const Duration(seconds: 4));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await tester.pumpWidget(const SizedBox());
    });
  });
}
