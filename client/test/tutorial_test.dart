// Samouczek (ADR 0028): rozgrzewka z botem pod „Quick match” i karteczki, które pokazują się raz.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/crash/crash_place.dart';
import 'package:paper_square_fighters/crash/crash_reports.dart';
import 'package:paper_square_fighters/feedback/settings.dart';
import 'package:paper_square_fighters/frenzy_training_screen.dart';
import 'package:paper_square_fighters/game/board.dart';
import 'package:paper_square_fighters/game/moment.dart';
import 'package:paper_square_fighters/menu_gate.dart';
import 'package:paper_square_fighters/menu_screen.dart';
import 'package:paper_square_fighters/net/account.dart';
import 'package:paper_square_fighters/net/cosmetics.dart';
import 'package:paper_square_fighters/net/energy.dart';
import 'package:paper_square_fighters/net/groups.dart';
import 'package:paper_square_fighters/net/nakama_service.dart' show GameMode;
import 'package:paper_square_fighters/net/ranking.dart';
import 'package:paper_square_fighters/online_screen.dart';
import 'package:paper_square_fighters/training_screen.dart';
import 'package:paper_square_fighters/ui/board_view.dart';
import 'package:paper_square_fighters/ui/countdown.dart';
import 'package:paper_square_fighters/ui/palette.dart';
import 'package:paper_square_fighters/ui/tap_button.dart';
import 'package:paper_square_fighters/ui/tutorial_note.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_cosmetics.dart';
import 'fake_crash_sdk.dart';
import 'fake_friends.dart';
import 'fake_purchases.dart';
import 'fake_rooms.dart';

class _Ranking implements RankingSource {
  _Ranking(this.points);

  final FutureOr<int> Function(GameMode mode) points;

  @override
  String? get userId => 'me';

  @override
  Future<RankingPage> load(GameMode mode) => throw UnimplementedError();

  @override
  Future<int> myPoints(GameMode mode) async => points(mode);

  @override
  Future<Map<GameMode, List<Champion>>> hallOfFame() => throw UnimplementedError();
}

class _Energy implements EnergySource {
  _Energy(this.value);

  final int value;

  @override
  Future<Energy?> load() async => Energy(value: value);
}

Widget _menu({FutureOr<int> Function(GameMode mode)? points, int energy = 25}) {
  final api = NakamaApi('', () async => '');
  return MaterialApp(
    navigatorObservers: [menuGate],
    home: MenuScreen(
      sources: (_) => (
        _Ranking(points ?? (_) => 0),
        NakamaProfile(api),
        NakamaGroups(api),
        _Energy(energy),
        FakeCosmetics(fail: true),
        FakeFriends(),
        FakePurchases(available: false),
        FakeRooms(),
      ),
    ),
  );
}

/// Ta wersja gry ma raporty awarii, więc po meczu pyta o zgodę (ADR 0027).
void _withCrashReports() {
  crashReports = CrashReports(FakeCrashSdk(), gameSettings, crashPlace, menuGate);
  addTearDown(() => crashReports = CrashReports(null, gameSettings, crashPlace, menuGate));
}

Future<void> _warmup(int matches) async {
  for (var i = 0; i < matches; i++) {
    await gameSettings.countBotMatch();
  }
}

Future<void> _see(Iterable<TutorialNote> notes) async {
  for (final n in notes) {
    await gameSettings.markNote(n);
  }
}

void _phone(WidgetTester tester, [Size size = const Size(375, 812), double scale = 1]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Nowy ekran po dotknięciu: animacja przejścia bez czekania na mecz, który sam się nie uspokaja.
Future<void> _press(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _run(WidgetTester tester, int ms) async {
  for (var left = ms; left > 0; left -= 50) {
    await tester.pump(Duration(milliseconds: left < 50 ? left : 50));
  }
}

/// Rozgrywa mecz do kartki wyniku i po drodze zamyka karteczki.
Future<void> _playToEnd(WidgetTester tester) async {
  for (var i = 0; i < 600 && find.text('Next match').evaluate().isEmpty; i++) {
    for (final button in ['Let’s go', 'Got it']) {
      if (find.text(button).evaluate().isNotEmpty) await tester.tap(find.text(button));
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pump(const Duration(milliseconds: 400));
  expect(find.text('Next match'), findsOneWidget);
}

Future<void> _leave(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 11));
}

Future<void> _tap(WidgetTester tester) async {
  final g = await tester.startGesture(tester.getCenter(find.byType(DoodleTapButton)));
  await g.up();
}

Finder _text(String part) => find.textContaining(part, findRichText: true);
Finder _digit(String n) => find.descendant(of: find.byType(DoodleCountdown), matching: find.bySemanticsLabel(n));
int _squares(WidgetTester tester) => tester.widget<BoardView>(find.byType(BoardView)).board.score(playerA);
double? _ring(WidgetTester tester) => tester.widget<DoodleTapButton>(find.byType(DoodleTapButton)).ring;

void main() {
  setUpAll(() => (FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'))).load());

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await gameSettings.load();
  });

  group('zapis', () {
    test('mecze i karteczki wracają po restarcie, licznik staje na 2', () async {
      expect((gameSettings.warmupMatches, gameSettings.warmupDone), (0, false));
      await _warmup(1);
      await gameSettings.markNote(TutorialNote.ring);
      final again = GameSettings();
      await again.load();
      expect((again.warmupMatches, again.warmupDone), (1, false));
      expect([for (final n in TutorialNote.values) if (again.noteSeen(n)) n], [TutorialNote.ring]);

      await _warmup(3);
      await again.load();
      expect((again.warmupMatches, again.warmupDone), (2, true));
    });

    test('po usunięciu konta postęp zostaje', () async {
      await _warmup(2);
      await _see([TutorialNote.ko]);
      await gameSettings.setAvatar(null);
      await gameSettings.setCosmetics(null);
      await gameSettings.load();
      expect((gameSettings.warmupDone, gameSettings.noteSeen(TutorialNote.ko)), (true, true));
    });
  });

  group('Quick match', () {
    testWidgets('nowy gracz dostaje łatwego bota, a dopisek liczy mecze', (tester) async {
      await tester.pumpWidget(_menu());
      await tester.pumpAndSettle();
      expect(find.text('warm-up vs bot · 1 of 2'), findsOneWidget);
      await _press(tester, 'Quick match');
      final match = tester.widget<TrainingScreen>(find.byType(TrainingScreen));
      expect((match.botSigmaMs, match.combo, match.quick), (botSigmaMs['easy'], false, true));
      await _leave(tester);

      await _warmup(1);
      await tester.pumpWidget(_menu());
      await tester.pumpAndSettle();
      expect(find.text('warm-up vs bot · 2 of 2'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Frenzy'));
      await tester.pumpAndSettle();
      await _press(tester, 'Quick match');
      expect(tester.widget<FrenzyTrainingScreen>(find.byType(FrenzyTrainingScreen)).botTapsPerS, 5);
      await _leave(tester);
    });

    testWidgets('po dwóch meczach dopisek znika, a przycisk szuka ludzi', (tester) async {
      await _warmup(2);
      await _see(TutorialNote.values);
      await tester.pumpWidget(_menu());
      await tester.pumpAndSettle();
      expect(find.textContaining('warm-up'), findsNothing);
      await tester.tap(find.text('Quick match'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(OnlineScreen), findsOneWidget);
      await _leave(tester);
    });

    testWidgets('punkty w jednym z trybów kończą rozgrzewkę i samouczek', (tester) async {
      await tester.pumpWidget(_menu(points: (mode) => mode == GameMode.combo ? 3 : 0));
      await tester.pumpAndSettle();
      expect(find.textContaining('warm-up'), findsNothing);
      final again = GameSettings();
      await again.load();
      expect(again.warmupDone && TutorialNote.values.every(again.noteSeen), isTrue);
    });

    testWidgets('bez serwera i bez energii rozgrzewka działa', (tester) async {
      await tester.pumpWidget(_menu(points: (_) => throw StateError('offline'), energy: 0));
      await tester.pumpAndSettle();
      expect(find.text('warm-up vs bot · 1 of 2'), findsOneWidget);
      await _press(tester, 'Quick match');
      expect(find.byType(TrainingScreen), findsOneWidget);
      expect(find.text('Out of energy'), findsNothing);
      await _leave(tester);
    });

    testWidgets('klik czeka na sprawdzenie punktów najwyżej 1,5 s, a dwuklik otwiera jeden mecz', (tester) async {
      await tester.pumpWidget(_menu(points: (_) => Completer<int>().future));
      await tester.pump();
      await tester.tap(find.text('Quick match'));
      await tester.tap(find.text('Quick match'));
      await tester.pump(const Duration(milliseconds: 1400));
      expect(find.byType(TrainingScreen), findsNothing);
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(TrainingScreen, skipOffstage: false), findsOneWidget);
      await _leave(tester);
    });

    testWidgets('punkty, które przyszły w czasie czekania, prowadzą do ludzi', (tester) async {
      final answer = Completer<int>();
      await tester.pumpWidget(_menu(points: (_) => answer.future));
      await tester.pump();
      await tester.tap(find.text('Quick match'));
      await tester.pump(const Duration(milliseconds: 500));
      answer.complete(6);
      await tester.pump(const Duration(milliseconds: 50)); // zapis na urządzeniu
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(OnlineScreen), findsOneWidget);
      expect(find.byType(TrainingScreen), findsNothing);
      await _leave(tester);
    });

    testWidgets('inny ekran otwarty w czasie czekania zostaje na wierzchu', (tester) async {
      await tester.pumpWidget(_menu(points: (_) => Completer<int>().future));
      await tester.pump();
      await tester.tap(find.text('Quick match'));
      await _press(tester, 'Play vs bot');
      await tester.pump(const Duration(seconds: 2));
      expect(tester.widget<TrainingScreen>(find.byType(TrainingScreen, skipOffstage: false)).quick, isFalse);
      await _leave(tester);
    });
  });

  group('Next match', () {
    for (final mode in ['Moment', 'Frenzy']) {
      testWidgets('$mode: po 1. meczu znów bot, po 2. „You’re ready!” i ludzie', (tester) async {
        _phone(tester);
        _withCrashReports();
        await tester.pumpWidget(_menu());
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel(mode));
        await tester.pumpAndSettle();
        await _press(tester, 'Quick match');
        await _playToEnd(tester);
        expect(gameSettings.warmupMatches, 1);
        expect(find.text(warmupDoneLine), findsNothing);
        await _press(tester, 'Next match');
        expect(find.byType(OnlineScreen), findsNothing);
        await _playToEnd(tester);
        expect(find.text(warmupDoneLine), findsOneWidget);

        // Formularz zgody czekający na menu nie może wejść między mecze.
        var form = false;
        unawaited(menuGate.onMenu(() async => form = true));
        await _see([TutorialNote.ring]);
        await tester.tap(find.text('Next match'));
        await tester.pump();
        await tester.pump();
        expect(find.byType(OnlineScreen), findsOneWidget);
        expect(form, isFalse);
        expect(find.text('Send crash reports?'), findsNothing);
        await _leave(tester);
      });

      testWidgets('$mode: po powrocie z pierwszego meczu menu pyta o raporty awarii', (tester) async {
        _phone(tester);
        _withCrashReports();
        await tester.pumpWidget(_menu());
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel(mode));
        await tester.pumpAndSettle();
        await _press(tester, 'Play vs bot');
        await _playToEnd(tester);
        expect(find.text('Send crash reports?'), findsNothing);
        await tester.tap(find.text('Menu'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('No, thanks'));
        await tester.pumpAndSettle();
        expect(gameSettings.crashReports, isFalse);
        await _leave(tester);
      });
    }

    testWidgets('po rozgrzewce bez energii „Next match” pokazuje kartkę energii', (tester) async {
      await _warmup(1);
      await _see(TutorialNote.values);
      await tester.pumpWidget(_menu(energy: 0));
      await tester.pumpAndSettle();
      await _press(tester, 'Quick match');
      await _playToEnd(tester);
      await _press(tester, 'Next match');
      await tester.pumpAndSettle();
      expect(find.text('Out of energy'), findsOneWidget);
      expect(find.byType(OnlineScreen), findsNothing);
      await _leave(tester);
    });

    testWidgets('„Play vs bot” też liczy mecze, ale gra dalej z botem i bez dodatkowej linii', (tester) async {
      await _warmup(1);
      await _see(TutorialNote.values);
      await tester.pumpWidget(_menu());
      await tester.pumpAndSettle();
      await _press(tester, 'Play vs bot');
      await _playToEnd(tester);
      expect(gameSettings.warmupDone, isTrue);
      expect(find.text(warmupDoneLine), findsNothing);
      await _press(tester, 'Next match');
      expect(find.byType(TrainingScreen), findsOneWidget);
      await _leave(tester);
    });

    testWidgets('przerwany mecz się nie liczy, a cofnięcie działa także na karteczce', (tester) async {
      await tester.pumpWidget(_menu());
      await tester.pumpAndSettle();
      await _press(tester, 'Quick match');
      expect(find.text('Let’s go'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TrainingScreen), findsNothing);
      expect((gameSettings.warmupMatches, gameSettings.noteSeen(TutorialNote.moment)), (0, false));
      expect(find.text('warm-up vs bot · 1 of 2'), findsOneWidget);
      await _leave(tester);
    });
  });

  group('karteczki przed odliczaniem', () {
    Future<void> open(WidgetTester tester, Widget match, {GameTheme theme = GameTheme.notebook}) async {
      await tester.pumpWidget(MaterialApp(theme: gameThemeData(theme), home: match));
      await tester.pump(const Duration(milliseconds: 100));
    }

    for (final (note, match, text) in [
      (TutorialNote.moment, const TrainingScreen(), 'Have more than the bot after 30\u00A0s to win.'),
      (TutorialNote.combo, const TrainingScreen(combo: true), 'PERFECT taps in a row multiply your squares:\n×2, ×4, ×8!'),
      (TutorialNote.frenzy, const FrenzyTrainingScreen(), 'Tap as fast as you can!'),
    ]) {
      testWidgets('${note.name}: mecz stoi do „Let’s go”, potem w kolejnym meczu nokaut, potem nic', (tester) async {
        _phone(tester);
        await open(tester, match);
        expect(_text(text), findsOneWidget);
        await tester.pump(const Duration(seconds: 20));
        expect(_digit('3'), findsNothing);
        await tester.tap(find.text('Let’s go'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(_digit('3'), findsOneWidget);
        expect(gameSettings.noteSeen(note), isTrue);
        await _leave(tester);

        await open(tester, match);
        expect(_text('Surround the red base and you win at once!'), findsOneWidget);
        await tester.tap(find.text('Let’s go'));
        await _leave(tester);

        await open(tester, match);
        expect(find.byType(TutorialPause), findsNothing);
        expect(_digit('3'), findsOneWidget);
        await _leave(tester);
      });
    }

    testWidgets('na cegle baza rywala jest żółta', (tester) async {
      await _see([TutorialNote.moment]);
      await open(tester, const TrainingScreen(), theme: GameTheme.brick);
      expect(_text('Surround the yellow base'), findsOneWidget);
      await _leave(tester);
    });
  });

  group('okrąg', () {
    // Bot z ogromnym rozrzutem prawie nigdy nie trafia, więc wynik zależy od gracza.
    Future<void> toRing(WidgetTester tester, {double botSigmaMs = 1e7, bool combo = false}) async {
      await _see([TutorialNote.moment, TutorialNote.combo, TutorialNote.ko]);
      await tester.pumpWidget(MaterialApp(home: TrainingScreen(botSigmaMs: botSigmaMs, combo: combo)));
      await _run(tester, 5600);
      expect(find.text('Got it'), findsOneWidget);
    }

    /// Od „Got it” do idealnej chwili: zapowiedź 500 ms i 1200 ms okręgu.
    Future<void> gotIt(WidgetTester tester) async {
      await tester.tap(find.text('Got it'));
      await tester.pump();
      expect(_ring(tester), isNull, reason: 'zapowiedź od nowa');
    }

    testWidgets('w pauzie nic się nie zmienia, tap jest ignorowany, a potem można trafić PERFECT', (tester) async {
      _phone(tester);
      await toRing(tester);
      expect(_ring(tester), 0);
      final before = _squares(tester);
      expect(before, 5, reason: 'baza i 4 kratki wzrostu w 2,5 s');
      await _run(tester, 3000);
      await tester.pump(const Duration(minutes: 1));
      await _tap(tester);
      await tester.pump();
      expect((_ring(tester), _squares(tester)), (0, before));

      await gotIt(tester);
      expect(gameSettings.noteSeen(TutorialNote.ring), isTrue);
      await _run(tester, 1700);
      expect(_squares(tester), before, reason: 'plansza nie rośnie drugi raz');
      await _tap(tester);
      await _run(tester, 250);
      expect(find.textContaining('You: PERFECT! (0 ms)'), findsOneWidget);
      expect(_text('Nice! The closer tap takes the squares.'), findsOneWidget);
      await _run(tester, tapTipMs);
      expect(_text('Nice!'), findsNothing);
      await _leave(tester);
    });

    testWidgets('tap w zapowiedzi, tuż przed karteczką, nie zostaje falstartem', (tester) async {
      await _see([TutorialNote.moment, TutorialNote.ko]);
      await tester.pumpWidget(const MaterialApp(home: TrainingScreen(botSigmaMs: 1e7)));
      await _run(tester, 5300);
      await _tap(tester);
      await _run(tester, 300);
      await gotIt(tester);
      await _run(tester, 1700);
      await _tap(tester);
      await _run(tester, 250);
      expect(find.textContaining('You: PERFECT! (0 ms)'), findsOneWidget);
      await _leave(tester);
    });

    for (final (name, tapAt, tip) in [
      ('falstart', 600, 'Too early!'),
      ('pudło za wcześnie', 1400, 'Too early!'),
      ('brak tapu', null, 'No tap!'),
      ('tap po oknie oceny', 2100, 'Too late!'),
    ]) {
      testWidgets('podpowiedź: $name', (tester) async {
        await toRing(tester, combo: true);
        await gotIt(tester);
        await _run(tester, tapAt ?? 2100);
        if (tapAt != null) await _tap(tester);
        await _run(tester, tapAt == null || tapAt > 1900 ? 50 : 2000 - tapAt);
        expect(_text(tip), findsOneWidget);
        await _leave(tester);
      });
    }

    test('bot bliżej: podpowiedź mówi, dlaczego trafiony tap nic nie dał', () {
      const m = MomentSpec(id: 1, startAt: 0, perfectAt: 1200);
      expect(tapTip(m, 1250, iWon: false), 'The bot was closer. The closer tap takes the squares.');
      expect(tapTip(m, 1200, iWon: null), isNull);
    });

    testWidgets('karteczka wyniku nie przechwytuje dotyku i pokazuje się tylko raz', (tester) async {
      await toRing(tester);
      await gotIt(tester);
      await _run(tester, 2000);
      expect(_text('No tap!'), findsOneWidget);
      expect(find.ancestor(of: _text('No tap!'), matching: find.byType(IgnorePointer)), findsWidgets);
      for (var i = 0; i < 200 && find.textContaining('You: no tap').evaluate().isNotEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Got it'), findsNothing);
      expect(_text('No tap!'), findsNothing);
      await _leave(tester);
    });
  });

  group('ostatni Moment', () {
    // Bot zawsze pudłuje (botSigmaMs: 1e7), bo celny nokautuje nietapującego gracza przed ostatnim Momentem.
    Future<bool> shows(WidgetTester tester, Widget match) async {
      await tester.pumpWidget(MaterialApp(home: match));
      var seen = false;
      for (var i = 0; i < 400 && find.text('Next match').evaluate().isEmpty; i++) {
        for (final button in ['Let’s go', 'Got it']) {
          if (find.text(button).evaluate().isNotEmpty) await tester.tap(find.text(button));
        }
        await tester.pump(const Duration(milliseconds: 100));
        final note = _text('Last one');
        if (note.evaluate().isEmpty) continue;
        seen = true;
        expect(find.text('TAP ×2'), findsOneWidget);
        expect(tester.getRect(note).overlaps(tester.getRect(find.byType(DoodleTapButton))), isFalse);
      }
      await _leave(tester);
      return seen;
    }

    testWidgets('dopiero w meczu bez karteczki „moment” i tylko raz', (tester) async {
      _phone(tester, const Size(320, 568), 1.3);
      expect(await shows(tester, const TrainingScreen(botSigmaMs: 1e7)), isFalse);
      expect(await shows(tester, const TrainingScreen(botSigmaMs: 1e7)), isTrue);
      expect(gameSettings.noteSeen(TutorialNote.last), isTrue);
      expect(await shows(tester, const TrainingScreen(botSigmaMs: 1e7)), isFalse);
    });

    testWidgets('w Combo go nie ma', (tester) async {
      await _see([TutorialNote.combo]);
      expect(await shows(tester, const TrainingScreen(combo: true, botSigmaMs: 1e7)), isFalse);
      expect(gameSettings.noteSeen(TutorialNote.last), isFalse);
    });
  });

  group('przed meczem online', () {
    testWidgets('niewidziany tryb i okrąg są objaśnione w menu, z „your rival”', (tester) async {
      await _warmup(2);
      await tester.pumpWidget(_menu());
      await tester.pumpAndSettle();
      await _press(tester, 'Quick match');
      expect(_text('Have more than your rival'), findsOneWidget);
      expect(find.byType(OnlineScreen), findsNothing);
      await _press(tester, 'Let’s go');
      expect(_text('The ring is closing in.'), findsOneWidget);
      await tester.tap(find.text('Got it'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(OnlineScreen), findsOneWidget);
      expect(gameSettings.noteSeen(TutorialNote.moment) && gameSettings.noteSeen(TutorialNote.ring), isTrue);
      await _leave(tester);
    });

    testWidgets('w Szale bez okręgu, a cofnięcie zostawia w menu', (tester) async {
      await _warmup(2);
      await tester.pumpWidget(_menu());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Frenzy'));
      await tester.pumpAndSettle();
      await _press(tester, 'Quick match');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(OnlineScreen), findsNothing);
      expect(gameSettings.noteSeen(TutorialNote.frenzy), isFalse);

      await _press(tester, 'Quick match');
      await tester.tap(find.text('Let’s go'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(OnlineScreen), findsOneWidget);
      await _leave(tester);
    });
  });

  for (final (size, scale) in [(const Size(320, 568), 1.3), (const Size(360, 800), 1.0), (const Size(568, 320), 1.3)]) {
    testWidgets('karteczki mieszczą się na ${size.width.toInt()}×${size.height.toInt()}, skala $scale', (tester) async {
      _phone(tester, size, scale);
      final screen = Offset.zero & size;
      Future<void> check(String button) async {
        expect(tester.takeException(), isNull);
        final rect = tester.getRect(find.bySemanticsLabel(button));
        expect(rect.width >= 48 && rect.height >= 48, isTrue, reason: '$button: $rect');
        final card = tester.getRect(find.byType(StickyNote));
        expect(screen.contains(card.topLeft) && screen.contains(card.bottomRight), isTrue, reason: '$button: $card');
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      }

      for (final match in [const TrainingScreen(), const FrenzyTrainingScreen(), const TrainingScreen(combo: true)]) {
        await tester.pumpWidget(MaterialApp(home: match));
        await tester.pump();
        await check('Let’s go');
        await _leave(tester);
      }
      await _see([TutorialNote.moment]);
      await tester.pumpWidget(const MaterialApp(home: TrainingScreen()));
      await tester.pump();
      await check('Let’s go'); // nokaut z rysunkiem
      await tester.tap(find.text('Let’s go'));
      await _run(tester, 5700);
      await check('Got it');
      expect(tester.getRect(find.byType(StickyNote)).overlaps(tester.getRect(find.byType(DoodleTapButton))), isFalse);
      await tester.tap(find.text('Got it'));
      await _run(tester, 2000);
      expect(_text('No tap!'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _leave(tester);
    });
  }
}
