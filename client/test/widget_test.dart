import 'dart:io';
import 'dart:math';
import 'dart:ui' show PictureRecorder;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/feedback/settings.dart';
import 'package:paper_square_fighters/main.dart';
import 'package:paper_square_fighters/net/cosmetics.dart';
import 'package:paper_square_fighters/menu_screen.dart';
import 'package:paper_square_fighters/training_screen.dart';
import 'package:paper_square_fighters/game/board.dart';
import 'package:paper_square_fighters/ui/avatars.dart';
import 'package:paper_square_fighters/ui/board_paper.dart';
import 'package:paper_square_fighters/ui/board_view.dart';
import 'package:paper_square_fighters/ui/countdown.dart';
import 'package:paper_square_fighters/ui/match_hud.dart';
import 'package:paper_square_fighters/ui/materials.dart';
import 'package:paper_square_fighters/ui/notebook.dart';
import 'package:paper_square_fighters/ui/lobby_cards.dart';
import 'package:paper_square_fighters/ui/palette.dart';
import 'package:paper_square_fighters/ui/pens.dart';
import 'package:paper_square_fighters/ui/tap_button.dart';

final _notebook = paletteOf(GameTheme.notebook);

void main() {
  setUpAll(gameSettings.skipTutorial); // bez karteczek; samouczek sprawdza tutorial_test.dart

  setUpAll(() async {
    registerFontLicenses();
    // Prawdziwy Patrick Hand zamiast fontu testowego, żeby szerokości tekstu były jak na telefonie.
    final font = FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'));
    await font.load();
  });

  testWidgets('menu pokazuje tryby gry i pasek gracza', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    expect(find.text('Quick match'), findsOneWidget);
    expect(find.text('Play vs bot'), findsOneWidget);
    expect(find.text('Ranking'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
  });

  testWidgets('wybór awatara zmienia awatar w pasku', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    await tester.tap(find.bySemanticsLabel('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Your avatar'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Avatar: cap'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    final bar = tester.widget<DoodleAvatar>(find.byType(DoodleAvatar));
    expect(bar.index, avatarNames.indexOf('cap'));
  });

  testWidgets('profil przewija się na niskim ekranie', (tester) async {
    tester.view.physicalSize = const Size(812, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const PaperSquareFightersApp());
    await tester.tap(find.bySemanticsLabel('Profile'));
    await tester.pumpAndSettle();

    final last = find.bySemanticsLabel('Avatar: ${avatarNames[freeAvatars - 1]}');
    await tester.scrollUntilVisible(last, 80, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byTooltip('Back'), -80, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    final bar = tester.widget<DoodleAvatar>(find.byType(DoodleAvatar));
    expect(bar.index, freeAvatars - 1);
  });

  testWidgets('poziom bota trafia do gry offline z botem', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    await tester.tap(find.bySemanticsLabel('hard'));
    await tester.pump();
    expect(tester.getSemantics(find.bySemanticsLabel('hard')), isSemantics(isSelected: true));
    expect(tester.getSemantics(find.bySemanticsLabel('normal')), isSemantics(isSelected: false));

    await tester.tap(find.text('Play vs bot'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final screen = tester.widget<TrainingScreen>(find.byType(TrainingScreen));
    expect(screen.botSigmaMs, botSigmaMs['hard']);
    expect(screen.botFace, BotFace.terminator);
  });

  testWidgets('poziomy bota to same twarze, wybrany na czerwono i zakreślony', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    for (final label in ['easy', 'normal', 'hard']) {
      expect(find.text(label), findsNothing);
    }
    final faces = tester.widgetList<BotAvatar>(find.byType(BotAvatar)).toList();
    expect(faces.map((f) => f.face), [BotFace.friendly, BotFace.neutral, BotFace.terminator]);
    expect(faces.map((f) => f.ink), [_notebook.pencil, _notebook.inkB, _notebook.pencil]);

    await tester.tap(find.bySemanticsLabel('hard'));
    await tester.pump();
    expect(tester.widgetList<BotAvatar>(find.byType(BotAvatar)).map((f) => f.ink), [_notebook.pencil, _notebook.pencil, _notebook.inkB]);
  });

  testWidgets('poziomy bota mieszczą się przy dużym tekście na wąskim ekranie', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const PaperSquareFightersApp());
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('hard'), findsOneWidget);
  });

  testWidgets('cele dotyku w menu mają co najmniej 48×48', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('cele dotyku w profilu i ustawieniach mają co najmniej 48×48', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    await tester.tap(find.bySemanticsLabel('Profile'));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('ustawienia pokazują licencje, a font Patrick Hand ma swoją', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Licenses'), findsOneWidget);

    final licenses = await tester.runAsync(() => LicenseRegistry.licenses.toList());
    final patrick = licenses!.where((l) => l.packages.contains('Patrick Hand'));
    expect(patrick, isNotEmpty);
    expect(patrick.first.paragraphs.map((p) => p.text).join('\n'), contains('SIL OPEN FONT LICENSE'));
  });

  testWidgets('na dole ustawień jest wersja gry z pubspec.yaml', (tester) async {
    final version = RegExp(r'^version: (.+)\+', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    await tester.pumpWidget(const PaperSquareFightersApp());
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Version $version'), 100, scrollable: find.byType(Scrollable).first);
    expect(tester.getTopLeft(find.text('Version $version')).dy,
        greaterThan(tester.getBottomLeft(find.text('Delete account')).dy));
  });

  // Rozmiary i skale z review #56: na niskim ekranie z dużym tekstem „OK” wychodziło poza ekran.
  for (final (size, scale) in [
    (const Size(375, 812), 1.0),
    (const Size(568, 320), 1.3),
    (const Size(812, 300), 1.3),
    (const Size(375, 480), 2.0),
    (const Size(812, 375), 2.0),
  ]) {
    testWidgets(
        'kartka „No connection” mieści OK na ekranie ${size.width.toInt()}×${size.height.toInt()} '
        'przy skali tekstu $scale', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showNote(context,
                title: 'No connection', message: 'Could not connect to the server. Try again in a moment.'),
            child: const Text('show'),
          ),
        ),
      ));
      await tester.tap(find.text('show'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull); // bez przepełnienia układu
      expect(find.text('No connection'), findsOneWidget);

      final ok = tester.getRect(find.bySemanticsLabel('OK'));
      expect(ok.top >= 0 && ok.bottom <= size.height && ok.left >= 0 && ok.right <= size.width, isTrue,
          reason: 'OK poza ekranem: $ok');
      expect(ok.width >= 48 && ok.height >= 48, isTrue);

      await tester.tap(find.bySemanticsLabel('OK'));
      await tester.pumpAndSettle();
      expect(find.text('No connection'), findsNothing);
    });
  }

  group('ekran meczu z botem', () {
    // Ekran meczu odświeża się co klatkę (Ticker), więc zamiast pumpAndSettle są stałe kroki czasu.
    Future<void> openMatch(WidgetTester tester, {int avatar = 4}) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: TrainingScreen(avatar: avatar)));
      await tester.pump(const Duration(milliseconds: 100));
    }

    Future<void> leave(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox()); // zatrzymuje Ticker i timery dymków
      await tester.pump(const Duration(seconds: 3));
    }

    testWidgets('awatar gracza w lewym dolnym rogu, bot w prawym górnym', (tester) async {
      await openMatch(tester);
      final me = find.bySemanticsLabel('You');
      final bot = find.bySemanticsLabel('Opponent: Bot');
      expect(tester.widget<DoodleAvatar>(find.descendant(of: me, matching: find.byType(DoodleAvatar))).index, 4);
      expect(
          tester.widget<BotAvatar>(find.descendant(of: bot, matching: find.byType(BotAvatar))).face, BotFace.neutral);
      final meRect = tester.getRect(me), botRect = tester.getRect(bot);
      expect(meRect.left < 40 && meRect.bottom > 812 - 100, isTrue, reason: 'awatar gracza: $meRect');
      expect(botRect.right > 375 - 40 && botRect.top < 100, isTrue, reason: 'awatar bota: $botRect');
      await leave(tester);
    });

    for (final (level, face) in [
      ('easy', BotFace.friendly),
      ('normal', BotFace.neutral),
      ('hard', BotFace.terminator)
    ]) {
      testWidgets('bot na poziomie $level ma twarz ${face.name}', (tester) async {
        tester.view.physicalSize = const Size(375, 812);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(home: TrainingScreen(botFace: botFaceForLevel[level]!)));
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.widget<BotAvatar>(find.byType(BotAvatar)).face, face);
        await leave(tester);
      });
    }

    testWidgets('przed walką bazgrane 3, 2, 1, potem START! i plansza bez napisu', (tester) async {
      await openMatch(tester);
      Finder label(String text) =>
          find.descendant(of: find.byType(DoodleCountdown), matching: find.bySemanticsLabel(text));
      expect(label('3'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(label('2'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(label('1'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pump(const Duration(milliseconds: 100));
      expect(label('Start'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: startShowMs));
      expect(find.descendant(of: find.byType(DoodleCountdown), matching: find.byType(CustomPaint)), findsNothing);
      await leave(tester);
    });

    testWidgets('wiadomość z listy pokazuje dymek nad awatarem, a po trzech przycisk się blokuje', (tester) async {
      await openMatch(tester);
      await tester.tap(find.bySemanticsLabel('Quick messages'));
      await tester.pump();
      for (final text in [for (final e in defaultEmotes) e.text]) {
        expect(find.bySemanticsLabel(text), findsOneWidget);
      }

      await tester.tap(find.bySemanticsLabel('GG'));
      await tester.pump();
      expect(find.text('Bring it on!'), findsNothing, reason: 'lista zamknięta po wyborze');
      final bubble = find.byType(SpeechBubble);
      expect(bubble, findsOneWidget);
      expect(tester.getRect(bubble).bottom <= tester.getRect(find.bySemanticsLabel('You')).top, isTrue);

      // Trzy wiadomości w 10 s: przy czwartej próbie przycisk nie otwiera listy.
      // „Oops!”, bo tej emotki bot nie wysyła w odpowiedzi.
      for (var i = 0; i < 2; i++) {
        await tester.pump(const Duration(milliseconds: 2600)); // poprzedni dymek znika
        await tester.tap(find.bySemanticsLabel('Quick messages'));
        await tester.pump();
        await tester.tap(find.bySemanticsLabel('Oops!'));
        await tester.pump();
      }
      await tester.tap(find.bySemanticsLabel('Quick messages'));
      await tester.pump();
      expect(find.text('Bring it on!'), findsNothing);

      // Po 10 s można wysłać kolejną, a dymek dawno zniknął.
      await tester.pump(const Duration(milliseconds: 10100));
      await tester.tap(find.bySemanticsLabel('Quick messages'));
      await tester.pump();
      expect(find.text('Bring it on!'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Quick messages')); // zamyka listę
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.descendant(of: find.bySemanticsLabel('You'), matching: find.byType(SpeechBubble)), findsNothing);
      await leave(tester);
    });

    testWidgets('cele dotyku na ekranie meczu mają co najmniej 48×48', (tester) async {
      await openMatch(tester);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await tester.tap(find.bySemanticsLabel('Quick messages'));
      await tester.pump();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await leave(tester);
    });
  });

  testWidgets('emotka rywala pokazuje się przy jego awatarze i nie zużywa limitu', (tester) async {
    final chat = ChatController();
    addTearDown(chat.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MatchTopBar(
            myScore: 1, theirScore: 1, label: '', rivalAvatar: const SizedBox.square(dimension: 52), rivalName: 'Opponent', rivalChat: chat),
      ),
    ));
    for (var i = 0; i < 4; i++) {
      chat.show(Emote.gg);
    }
    chat.show(Emote.superstar);
    await tester.pump();
    expect(find.descendant(of: find.byType(SpeechBubble), matching: find.text('Superstar!')), findsOneWidget);
    expect(chat.canSend, isTrue);
    await tester.pump(const Duration(seconds: 3));
    expect(find.byType(SpeechBubble), findsNothing);
  });

  // Z review #57: na niskim i wąskim ekranie lista wiadomości wychodziła poza ekran albo wchodziła na pole TAP.
  // Pole TAP: 150 dp w grze z botem, 170 dp online.
  for (final tapSize in [150.0, 170.0]) {
    for (final (size, scale) in [
      (const Size(320, 568), 1.0),
      (const Size(320, 568), 1.3),
      (const Size(360, 800), 1.3),
      (const Size(375, 812), 1.0),
      (const Size(568, 320), 1.0),
      (const Size(568, 320), 1.3),
      (const Size(812, 300), 1.3),
      (const Size(812, 375), 1.0),
    ]) {
      testWidgets(
          'lista wiadomości mieści się i nie zasłania pola TAP $tapSize na '
          '${size.width.toInt()}×${size.height.toInt()} przy skali $scale', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final chat = ChatController();
        addTearDown(chat.dispose);
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SafeArea(
              child: MatchLayout(
                top: const SizedBox(),
                board: (_) => const SizedBox(),
                bottomHeight: tapSize + 8 + 40,
                bottom: MatchBottomBar(
                  result: const SizedBox(),
                  avatar: 0,
                  chat: chat,
                  actionSize: tapSize,
                  action: SizedBox.square(key: const Key('tap'), dimension: tapSize),
                ),
              ),
            ),
          ),
        ));
        await tester.tap(find.bySemanticsLabel('Quick messages'));
        await tester.pump();
        expect(tester.takeException(), isNull); // bez przepełnienia układu

        final sheet = tester.getRect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is PanelPainter));
        final tap = tester.getRect(find.byKey(const Key('tap')));
        expect(sheet.top >= 0 && sheet.left >= 0 && sheet.right <= size.width, isTrue, reason: 'kartka: $sheet');
        expect(sheet.overlaps(tap), isFalse, reason: 'kartka $sheet, pole TAP $tap');

        // Każdą wiadomość da się wybrać, w razie potrzeby po przewinięciu listy.
        final gg = find.bySemanticsLabel('GG');
        await tester.ensureVisible(gg);
        await tester.pump();
        await tester.tap(gg);
        await tester.pump();
        expect(find.byType(SpeechBubble), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
      });
    }
  }

  group('kolor przycisku TAP', () {
    test('niebieski, potem od dołu wchodzi żółty, a do idealnej chwili zielony', () {
      expect(tapFill(_notebook, active: true, ring: null), (base: _notebook.inkA, top: _notebook.inkA, level: 0.0));
      expect(tapFill(_notebook, active: true, ring: 0.3), (base: _notebook.inkA, top: _notebook.tapYellow, level: 0.5));
      expect(tapFill(_notebook, active: true, ring: 0.6), (base: _notebook.inkA, top: _notebook.tapYellow, level: 1.0));
      final halfGreen = tapFill(_notebook, active: true, ring: 0.8);
      expect((halfGreen.base, halfGreen.top), (_notebook.tapYellow, _notebook.tapGreen));
      expect(halfGreen.level, closeTo(0.5, 1e-9));
      expect(tapFill(_notebook, active: true, ring: 1), (base: _notebook.tapYellow, top: _notebook.tapGreen, level: 1.0));
    });

    test('po idealnej chwili gaśnie, a bez Momentu i po tapie jest przygaszony', () {
      expect(tapFill(_notebook, active: true, ring: 1.3).base, _notebook.tapIdle);
      expect(tapFill(_notebook, active: false, ring: 1).base, _notebook.tapIdle);
      expect(tapFill(_notebook, active: false).base, _notebook.tapIdle);
    });

    testWidgets('tap łapie przyłożenie palca, bez czekania na puszczenie', (tester) async {
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        home: Center(child: DoodleTapButton(size: 150, active: true, ring: 0.5, onTap: () => taps++)),
      ));
      final gesture = await tester.startGesture(tester.getCenter(find.byType(DoodleTapButton)));
      expect(taps, 1);
      await gesture.up();
      expect(taps, 1);
    });
  });

  group('kartka po meczu', () {
    // Mecz z botem toczy się w szybkich krokach czasu, aż pojawi się kartka z wynikiem.
    Future<void> playToEnd(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 3)); // odliczanie
      for (var i = 0; i < 60 && find.text('Next match').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('Next match'), findsOneWidget);
    }

    Future<void> openBotMatch(WidgetTester tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const PaperSquareFightersApp());
      await tester.tap(find.text('Play vs bot'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    testWidgets('po meczu z botem kartka z wynikiem, a „Następny mecz” zaczyna nowy', (tester) async {
      await openBotMatch(tester);
      await playToEnd(tester);
      final title = ['Victory!', 'Defeat', 'Draw'].where((t) => find.text(t).evaluate().isNotEmpty);
      expect(title, isNotEmpty, reason: 'tytuł wyniku na kartce');
      expect(find.text('Menu'), findsOneWidget);

      // Cofnięcie nie zamyka kartki: gracz wybiera jeden z dwóch przycisków.
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('Next match'), findsOneWidget);

      await tester.tap(find.text('Next match'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Next match'), findsNothing);
      expect(find.descendant(of: find.byType(DoodleCountdown), matching: find.bySemanticsLabel('3')), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('„Menu” na kartce po meczu wraca do menu', (tester) async {
      await openBotMatch(tester);
      await playToEnd(tester);
      await tester.tap(find.text('Menu'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Quick match'), findsOneWidget);
      expect(find.byType(TrainingScreen), findsNothing);
      await tester.pump(const Duration(seconds: 3));
    });

    for (final (size, scale) in [
      (const Size(320, 568), 1.3),
      (const Size(375, 812), 1.0),
      (const Size(568, 320), 1.3),
      (const Size(812, 300), 1.3),
    ]) {
      testWidgets('kartka po meczu mieści przyciski na ${size.width.toInt()}×${size.height.toInt()} przy skali $scale',
          (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMatchResult(context,
                  outcome: MatchOutcome.win,
                  how: matchHowText['cells']!,
                  myScore: 42,
                  theirScore: 31,
                  myAvatar: const DoodleAvatar(index: 0, size: 44),
                  rivalAvatar: const BotAvatar(face: BotFace.terminator, size: 44)),
              child: const Text('show'),
            ),
          ),
        ));
        await tester.tap(find.text('show'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Victory!'), findsOneWidget);
        expect(find.text('on squares'), findsOneWidget);
        for (final label in ['Menu', 'Next match']) {
          final r = tester.getRect(find.bySemanticsLabel(label));
          expect(r.top >= 0 && r.bottom <= size.height && r.left >= 0 && r.right <= size.width, isTrue,
              reason: '$label poza ekranem: $r');
          expect(r.width >= 48 && r.height >= 48, isTrue);
          // Napis mieści się w ramce przycisku, w jednej linii.
          final text = tester.getRect(find.text(label));
          expect(r.inflate(1).contains(text.topLeft) && r.inflate(1).contains(text.bottomRight), isTrue,
              reason: '$label: napis $text, przycisk $r');
          expect(text.height < 50, isTrue, reason: '$label w więcej niż jednej linii: $text');
        }
      });
    }
  });

  group('karta gotowości', () {
    Future<List<String>> show(WidgetTester tester,
        {Size size = const Size(375, 812),
        double scale = 1.0,
        bool meReady = false,
        bool rivalReady = false,
        bool sent = false}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final taps = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ReadyCard(
            leftMs: 3200,
            totalMs: 5000,
            myAvatar: const DoodleAvatar(index: 2, size: 56),
            rivalAvatar: DoodleAvatar(index: 0, size: 56, ink: _notebook.inkB),
            meReady: meReady,
            rivalReady: rivalReady,
            sent: sent,
            onReady: () => taps.add('gotowy'),
          ),
        ),
      ));
      expect(tester.takeException(), isNull);
      return taps;
    }

    testWidgets('„Gotowy!” wysyła potwierdzenie, ptaszki pokazują, kto potwierdził', (tester) async {
      final taps = await show(tester, rivalReady: true);
      expect(find.text('Opponent found!'), findsOneWidget);
      expect(find.bySemanticsLabel('You: waiting'), findsOneWidget);
      expect(find.bySemanticsLabel('Opponent: ready'), findsOneWidget);
      expect(find.bySemanticsLabel('4 s left'), findsOneWidget);
      await tester.tap(find.text('Ready!'));
      expect(taps, ['gotowy']);
    });

    testWidgets('po kliknięciu zamiast przycisku „Czekam na rywala…”', (tester) async {
      await show(tester, sent: true);
      expect(find.text('Ready!'), findsNothing);
      expect(find.text('Waiting for opponent…'), findsOneWidget);
      await show(tester, meReady: true);
      expect(find.bySemanticsLabel('You: ready'), findsOneWidget);
      expect(find.text('Ready!'), findsNothing);
    });

    for (final (size, scale) in [
      (const Size(320, 568), 1.3),
      (const Size(375, 812), 1.0),
      (const Size(568, 320), 1.3),
      (const Size(812, 300), 1.3),
    ]) {
      testWidgets('„Gotowy!” da się kliknąć na ${size.width.toInt()}×${size.height.toInt()} przy skali $scale',
          (tester) async {
        final taps = await show(tester, size: size, scale: scale);
        final button = find.bySemanticsLabel('Ready!');
        await tester.ensureVisible(button);
        await tester.pump();
        final r = tester.getRect(button);
        expect(r.top >= 0 && r.bottom <= size.height && r.left >= 0 && r.right <= size.width, isTrue,
            reason: 'przycisk poza ekranem: $r');
        expect(r.width >= 48 && r.height >= 48, isTrue);
        await tester.tap(button);
        expect(taps, ['gotowy']);
      });
    }
  });

  group('kartka szukania rywala', () {
    for (final (size, scale) in [
      (const Size(320, 568), 1.3),
      (const Size(375, 812), 1.0),
      (const Size(568, 320), 1.3),
      (const Size(812, 300), 1.3),
    ]) {
      testWidgets('„Anuluj” da się kliknąć na ${size.width.toInt()}×${size.height.toInt()} przy skali $scale',
          (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        var cancelled = 0;
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SearchCard(timeMs: 1234, status: '10 s, then a bot match', onCancel: () => cancelled++),
          ),
        ));
        expect(tester.takeException(), isNull);
        expect(find.text('Looking for an opponent…'), findsOneWidget);
        expect(find.text('10 s, then a bot match'), findsOneWidget);
        final button = find.bySemanticsLabel('Cancel');
        await tester.ensureVisible(button);
        await tester.pump();
        final r = tester.getRect(button);
        expect(r.top >= 0 && r.bottom <= size.height && r.width >= 48 && r.height >= 48, isTrue, reason: '$r');
        await tester.tap(button);
        expect(cancelled, 1);
      });
    }

    test('kształty rysują się w czasie, a nie stoją w miejscu', () {
      expect(SearchDoodlePainter(100, _notebook).shouldRepaint(SearchDoodlePainter(100, _notebook)), isFalse);
      expect(SearchDoodlePainter(116, _notebook).shouldRepaint(SearchDoodlePainter(100, _notebook)), isTrue);
    });
  });

  group('plansza w zeszycie', () {
    test('kratki są kwadratowe, a pole gry tak duże, jak się da, i na środku', () {
      for (final area in [
        const Rect.fromLTWH(0, 76, 375, 500),
        const Rect.fromLTWH(0, 76, 800, 300),
        const Rect.fromLTWH(0, 0, 320, 900),
      ]) {
        final g = boardGeometry(area, 13, 18);
        expect(g.field.width, closeTo(g.cell * 13, 0.001));
        expect(g.field.height, closeTo(g.cell * 18, 0.001));
        expect(g.field.width == area.width || g.field.height == area.height, isTrue, reason: 'wypełnia jeden wymiar');
        expect(
            area.inflate(0.001).contains(g.field.topLeft) && area.inflate(0.001).contains(g.field.bottomRight), isTrue);
        expect((g.field.center - area.center).distance, lessThan(0.001));
      }
    });

    test('zdobyte kratki dopisują się po kolei od bazy, przejęte najpierw są wymazywane', () {
      final board = Board();
      final anims = BoardAnimations()..sync(board, 0);
      expect(anims.anims, isEmpty, reason: 'nowa plansza rysuje się od razu');
      final far = 5 * board.w + board.bases[playerA]!.x; // dalej od bazy A
      final near = (board.h - 2) * board.w + board.bases[playerA]!.x; // tuż nad bazą A
      board.cells[far] = playerA;
      board.cells[near] = playerA;
      anims.sync(board, 1000);
      expect(anims.anims[near]!.startMs, 1000);
      expect(anims.anims[far]!.startMs, 1000 + staggerMs);
      expect(anims.anims[near]!.durationMs(), drawMs);

      board.cells[near] = playerB; // rywal przejmuje kratkę
      anims.sync(board, 2000);
      expect(anims.anims[near]!.from, playerA);
      expect(anims.anims[near]!.durationMs(), eraseMs + drawMs);

      expect(anims.prune(2000 + eraseMs + drawMs), isFalse, reason: 'po czasie animacje znikają');
      anims.sync(Board(), 3000);
      expect(anims.anims, isEmpty, reason: 'rewanż: nowa plansza bez animacji');
    });

    test('kreskowanie kratki jest stałe między klatkami i mieści się w kratce', () {
      const r = Rect.fromLTWH(10, 10, 30, 30);
      final a = hatchPath(r, Random(42), 30).getBounds();
      final b = hatchPath(r, Random(42), 30).getBounds();
      expect(a, b);
      expect(r.inflate(2).contains(a.topLeft) && r.inflate(2).contains(a.bottomRight), isTrue, reason: '$a');
    });

    test('każdy styl jest stały i nie wychodzi poza kratkę, także z grubością kreski', () {
      const r = Rect.fromLTWH(10, 10, 20, 20);
      for (final pen in CellPen.values) {
        for (var seed = 0; seed < 300; seed++) {
          Rect bounds() {
            final d = cellDoodle(pen, r, seed);
            final parts = [
              if (d.stroke case final p?) p.getBounds().inflate(d.cap == StrokeCap.butt ? 0 : d.width / 2),
              if (d.fill case final p?) p.getBounds(),
            ];
            return parts.reduce((a, b) => a.expandToInclude(b));
          }

          final b = bounds();
          expect(bounds(), b);
          expect(r.inflate(1).expandToInclude(b), r.inflate(1), reason: '$pen $seed: $b');
        }
      }
    });

    testWidgets('zajęta kratka każdego stylu jest wyraźna na każdej kartce i w każdym motywie', (tester) async {
      await tester.runAsync(() async {
        const cell = 20.0;
        final boards = [
          for (final b in BoardPaper.values) ('$b', paperColor(b), _notebook),
          // Deski mają własny test w theme_test.dart: na żółtym drewnie czerwień widać po jasności, nie po odcieniu.
          for (final t in GameTheme.values)
            if (t != GameTheme.wood) ('$t', paletteOf(t).paper, paletteOf(t)),
        ];
        for (final (name, bg, palette) in boards) {
          for (final pen in CellPen.values) {
            for (final ink in [palette.inkA, palette.inkB]) {
              final rec = PictureRecorder();
              final canvas = Canvas(rec)..drawRect(const Rect.fromLTWH(0, 0, cell, cell), Paint()..color = bg);
              cellDoodle(pen, const Rect.fromLTWH(0, 0, cell, cell), 3).paint(canvas, ink);
              final image = await rec.endRecording().toImage(cell.toInt(), cell.toInt());
              final px = (await image.toByteData())!;
              var r = 0.0, b = 0.0;
              for (var i = 0; i < px.lengthInBytes; i += 4) {
                r += px.getUint8(i);
                b += px.getUint8(i + 2);
              }
              const n = cell * cell * 255;
              // O ile średni kolor kratki przesuwa się w stronę tuszu względem pustej kartki.
              final shift = ((b - r) / n - (bg.b - bg.r)) * (ink == palette.inkA ? 1 : -1);
              expect(shift, greaterThan(0.12), reason: '$name $pen $ink');
            }
          }
        }
      });
    });

    // Prawdziwe paski meczu: trening (TAP 150) i online (TAP 170), wynik resultSlotHeight. Na 812×300 online paski
    // zajmują więcej niż ekran i pole gry ma ujemną wysokość: malowanie musi się skończyć.
    for (final tap in [150.0, 170.0]) {
      for (final size in [const Size(812, 300), const Size(568, 320), const Size(320, 568), const Size(375, 812)]) {
        testWidgets('plansza w układzie meczu (TAP ${tap.toInt()}) na ${size.width.toInt()}×${size.height.toInt()}',
            (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final board = Board()..cells[3] = playerB;
          await tester.pumpWidget(MaterialApp(
            home: Scaffold(
              body: MatchLayout(
                top: const SizedBox(),
                board: (field) => BoardView(board: board, field: field),
                bottomHeight: tap + 8 + resultSlotHeight,
                bottom: const SizedBox(),
              ),
            ),
          ));
          await tester.pump(const Duration(milliseconds: 600));
          expect(tester.takeException(), isNull);
        }, timeout: const Timeout(Duration(seconds: 10)));
      }
    }

    testWidgets('plansza rysuje się na całym ekranie, także po zmianie właściciela kratki', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final board = Board();
      Widget view() =>
          MaterialApp(home: BoardView(
              board: board,
              field: const EdgeInsets.only(top: 76, bottom: 226),
              me: playerB,
              myPen: CellPen.splat,
              rivalPen: CellPen.dots));
      await tester.pumpWidget(view());
      board.cells[3] = playerA;
      board.cells[board.cells.length - 3] = playerB;
      await tester.pumpWidget(view());
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(BoardView)), const Size(375, 812));
      await tester.pump(const Duration(milliseconds: 600)); // animacje się kończą, zegar staje
      await tester.pump(); // ostatnie przerysowanie po zatrzymaniu zegara
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  // Wynik Momentu nad TAP-em (trening TAP 150, online TAP 170): dwa wiersze mieszczą się w całości.
  for (final tap in [150.0, 170.0]) {
    for (final size in [const Size(320, 568), const Size(375, 812), const Size(568, 320), const Size(812, 300)]) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('wynik Momentu widać w całości nad TAP ${tap.toInt()} na '
            '${size.width.toInt()}×${size.height.toInt()} przy skali $scale', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final chat = ChatController();
          addTearDown(chat.dispose);
          const text = 'Bot +4\nYou: PERFECT! (22 ms). Bot: PERFECT! (9 ms)';
          await tester.pumpWidget(MaterialApp(
            home: Scaffold(
              body: MatchLayout(
                top: const SizedBox(),
                board: (_) => const SizedBox(),
                bottomHeight: tap + 8 + resultSlotHeight,
                bottom: MatchBottomBar(
                  result: MatchResultText(text, style: hand(19, color: _notebook.inkA)),
                  avatar: 0,
                  chat: chat,
                  actionSize: tap,
                  action: SizedBox.square(key: const Key('tap'), dimension: tap),
                ),
              ),
            ),
          ));
          expect(tester.takeException(), isNull);
          final r = tester.getRect(find.text(text));
          final tapRect = tester.getRect(find.byKey(const Key('tap')));
          final slotTop = size.height - (tap + 8 + resultSlotHeight);
          expect(r.left >= 0 && r.right <= size.width, isTrue, reason: 'wynik $r');
          expect(r.top >= slotTop - 0.5 && r.bottom <= tapRect.top + 0.5, isTrue, reason: 'wynik $r, TAP $tapRect');
          expect(r.height, greaterThan(28), reason: 'tekst nie może się zmniejszyć do nieczytelnego');
        });
      }
    }
  }
}
