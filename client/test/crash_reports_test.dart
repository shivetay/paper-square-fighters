// Raporty awarii (ADR 0027): nic bez zgody, pytanie raz po meczu, tylko typ błędu w raporcie, awaria SDK nie psuje gry.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/ads/game_ads.dart';
import 'package:paper_square_fighters/crash/crash_place.dart';
import 'package:paper_square_fighters/crash/crash_reports.dart';
import 'package:paper_square_fighters/feedback/settings.dart';
import 'package:paper_square_fighters/legal_links.dart';
import 'package:paper_square_fighters/main.dart';
import 'package:paper_square_fighters/menu_gate.dart';
import 'package:paper_square_fighters/net/nakama_service.dart' show GameMode;
import 'package:paper_square_fighters/ui/notebook.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_crash_sdk.dart';

class _SecretError implements Exception {
  @override
  String toString() => 'wss://server/ws?token=SECRET';
}

void main() {
  final question = find.text('Send crash reports?');
  final yes = find.widgetWithText(InkButton, 'Yes, send');
  final no = find.widgetWithText(InkButton, 'No, thanks');
  late FakeCrashSdk sdk;

  setUpAll(() async {
    final font = FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'));
    await font.load();
  });

  void newReports() => crashReports = CrashReports(sdk, gameSettings, crashPlace, menuGate);

  /// Nowe uruchomienie gry na tym samym telefonie.
  Future<void> restart() async {
    await gameSettings.load();
    newReports();
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    gameAds = GameAds();
    sdk = FakeCrashSdk();
    await restart();
  });
  tearDownAll(() => crashReports = CrashReports(null, gameSettings, crashPlace, menuGate));

  /// Podpina raporty i przywraca obsługę błędów po teście.
  Future<void> start() async {
    final flutterError = FlutterError.onError;
    final otherError = PlatformDispatcher.instance.onError;
    addTearDown(() {
      FlutterError.onError = flutterError;
      PlatformDispatcher.instance.onError = otherError;
    });
    crashReports.start();
    await pumpEventQueue();
  }

  bool dartError(Object error) => PlatformDispatcher.instance.onError!(error, StackTrace.current);

  group('zgoda', () {
    test('przed odpowiedzią i po odmowie Firebase w ogóle nie startuje', () async {
      await start();
      dartError(StateError('x'));
      await pumpEventQueue();
      expect(sdk.calls, isEmpty);

      await crashReports.setAllowed(false);
      dartError(StateError('x'));
      await pumpEventQueue();
      expect(sdk.calls, isEmpty);

      await restart();
      await start();
      expect(sdk.calls, isEmpty);
    });

    test('zgoda najpierw kasuje raporty sprzed niej, potem włącza wysyłanie', () async {
      sdk.unsent = true;
      await start();
      await crashReports.setAllowed(true);
      expect(sdk.calls.take(3), ['init', 'delete', 'enabled true']);
    });

    test('po ponownym uruchomieniu pamięta zgodę i nie kasuje raportów, które mają wyjść', () async {
      await crashReports.setAllowed(true);
      sdk
        ..calls.clear()
        ..unsent = true;
      await restart();
      await start();
      expect(gameSettings.crashReports, isTrue);
      expect(sdk.calls, ['init', 'screen=menu', 'mode=none']);
    });

    test('wycofanie działa od razu, a resztę raportów kasuje następny start', () async {
      await start();
      await crashReports.setAllowed(true);
      await crashReports.setAllowed(false);
      expect(sdk.calls.last, 'enabled false');
      sdk.calls.clear();
      dartError(StateError('x'));
      crashPlace.didPush(MaterialPageRoute<void>(builder: (_) => const SizedBox()), null);
      await pumpEventQueue();
      expect(sdk.calls, isEmpty);

      sdk.unsent = true;
      await restart();
      await start();
      expect(sdk.calls, ['init', 'delete']);
      sdk.calls.clear();
      await restart();
      await start();
      expect(sdk.calls, isEmpty, reason: 'posprzątane, Firebase już nie startuje');
    });

    test('zgoda cofnięta w trakcie startu SDK nie włącza wysyłania', () async {
      sdk.starting = Completer<void>();
      final on = crashReports.setAllowed(true);
      await pumpEventQueue();
      final off = crashReports.setAllowed(false);
      sdk.starting!.complete();
      await Future.wait([on, off]);
      expect(sdk.calls, isNot(contains('enabled true')));
      expect(sdk.enabled, isFalse);
    });
  });

  group('raport', () {
    test('ma typ błędu bez treści, a domyślna obsługa błędów zostaje', () async {
      final shown = <Object>[];
      final original = FlutterError.onError;
      addTearDown(() => FlutterError.onError = original);
      FlutterError.onError = (details) => shown.add(details.exception);
      await start();
      await crashReports.setAllowed(true);
      sdk.calls.clear();

      final error = _SecretError();
      FlutterError.onError!(FlutterErrorDetails(exception: error, stack: StackTrace.current));
      expect(dartError(error), isFalse, reason: 'silnik wypisuje błąd jak dotąd');
      await pumpEventQueue();
      expect(shown, [error]);
      expect(sdk.calls, ['record _SecretError', 'record _SecretError']);
    });

    test('błąd ze startu gry czeka na SDK', () async {
      await crashReports.setAllowed(true);
      await restart();
      sdk
        ..calls.clear()
        ..starting = Completer<void>();
      await start();
      dartError(StateError('x'));
      await pumpEventQueue();
      expect(sdk.calls, ['init']);
      sdk.starting!.complete();
      await pumpEventQueue();
      expect(sdk.calls, ['init', 'screen=menu', 'mode=none', 'record StateError']);
    });

    test('awaria SDK nie dociera do gry i nie blokuje następnych zmian zgody', () async {
      sdk.initFails = true;
      await start();
      await crashReports.setAllowed(true);
      dartError(StateError('x'));
      await pumpEventQueue();
      expect(sdk.calls, ['init']);

      sdk
        ..initFails = false
        ..recordFails = true;
      await crashReports.setAllowed(false);
      await crashReports.setAllowed(true);
      expect(sdk.enabled, isTrue);
      dartError(StateError('x'));
      dartError(StateError('x'));
      await pumpEventQueue();
      expect(sdk.calls.where((c) => c.startsWith('record')), hasLength(2));
    });

    test('ekran i tryb idą z tras, a kartki ich nie zmieniają', () {
      final place = CrashPlaceObserver();
      Route<void> route([RouteSettings? s]) => MaterialPageRoute<void>(settings: s, builder: (_) => const SizedBox());
      final menu = route();
      final match = route(const CrashPlace(CrashScreen.online, GameMode.combo));
      final next = route(const CrashPlace(CrashScreen.online, GameMode.frenzy));
      final card = route();
      place.didPush(menu, null);
      expect((place.screen, place.mode), ('menu', 'none'));
      place.didPush(match, menu);
      place.didPush(card, match);
      expect((place.screen, place.mode), ('online', 'combo'));
      place.didPop(card, match);
      place.didReplace(newRoute: next, oldRoute: match);
      expect((place.screen, place.mode), ('online', 'frenzy'));
      place.didPop(next, menu);
      expect((place.screen, place.mode), ('menu', 'none'));
    });
  });

  group('pytanie', () {
    Future<void> openMenu(WidgetTester tester, {Size size = const Size(375, 812), double scale = 1}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      // Kolejka zmian zgody musi powstać w strefie czasu testu, inaczej pump jej nie ruszy.
      if (crashReports.available) newReports();
      await tester.pumpWidget(const PaperSquareFightersApp());
      await tester.pumpAndSettle();
    }

    /// Wyjście z dowolnego ekranu do menu, z meczem po drodze albo bez.
    Future<void> visit(WidgetTester tester, {required bool match}) async {
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      if (match) crashReports.matchPlayed();
      await tester.pumpAndSettle();
      expect(question, findsNothing, reason: 'nie zasłania innego ekranu');
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
    }

    testWidgets('dopiero po meczu, w menu, i tylko raz', (tester) async {
      await openMenu(tester);
      await visit(tester, match: false);
      expect(question, findsNothing);
      await visit(tester, match: true);
      expect(question, findsOneWidget);
      expect(tester.getSize(yes), tester.getSize(no), reason: 'odmowa tak samo łatwa jak zgoda');
      expect(tester.getSize(no).height, greaterThanOrEqualTo(48));
      await tester.tap(yes);
      await tester.pumpAndSettle();
      expect(gameSettings.crashReports, isTrue);
      expect(sdk.enabled, isTrue);
      await visit(tester, match: true);
      expect(question, findsNothing);
    });

    testWidgets('odmowa i zamknięcie bez wyboru nie są zgodą', (tester) async {
      await openMenu(tester);
      await visit(tester, match: true);
      await tester.tap(no);
      await tester.pumpAndSettle();
      expect(gameSettings.crashReports, isFalse);

      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(gameSettings.load);
      newReports();
      await visit(tester, match: true);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      expect(gameSettings.crashReports, isFalse);
      await visit(tester, match: true);
      expect(question, findsNothing);
      expect(sdk.calls, isEmpty);
    });

    testWidgets('czeka, aż zniknie formularz zgody na reklamy', (tester) async {
      await openMenu(tester);
      final form = Completer<void>();
      unawaited(menuGate.onMenu(() => form.future));
      await visit(tester, match: true);
      expect(question, findsNothing);
      form.complete();
      await tester.pumpAndSettle();
      expect(question, findsOneWidget);
      await tester.tap(no);
      await tester.pumpAndSettle();
    });

    testWidgets('odpowiedź w ustawieniach przed powrotem do menu wystarcza', (tester) async {
      await openMenu(tester);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      crashReports.matchPlayed();
      final toggle = find.widgetWithText(InkWell, 'Crash reports');
      expect(tester.getSize(toggle).height, greaterThanOrEqualTo(48));
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(sdk.enabled, isTrue);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(sdk.enabled, isFalse);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(question, findsNothing);
    });

    testWidgets('link otwiera politykę, a okno zostaje', (tester) async {
      final opened = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/url_launcher'),
          (call) async {
        opened.add((call.arguments as Map)['url']);
        return true;
      });
      await openMenu(tester);
      await visit(tester, match: true);
      final link = find.widgetWithText(TextButton, 'Privacy Policy');
      expect(tester.getSize(link).height, greaterThanOrEqualTo(48));
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(opened, ['$privacyPolicyUrl']);
      expect(question, findsOneWidget);
      await tester.tap(no);
      await tester.pumpAndSettle();
    });

    testWidgets('mieści się na małym ekranie z dużym tekstem', (tester) async {
      await openMenu(tester, size: const Size(320, 568), scale: 1.5);
      await visit(tester, match: true);
      for (final button in [yes, no]) {
        final box = tester.getRect(button);
        expect(box.bottom, lessThanOrEqualTo(568));
      }
      await tester.tap(no);
      await tester.pumpAndSettle();
    });

    testWidgets('bez raportów nie ma pytania ani przełącznika', (tester) async {
      crashReports = CrashReports(null, gameSettings, crashPlace, menuGate)..start();
      await openMenu(tester);
      await visit(tester, match: true);
      expect(question, findsNothing);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Sound'), findsOneWidget);
      expect(find.text('Crash reports'), findsNothing);
    });
  });

  test('debug nie wysyła raportów', () => expect(CrashReports.supported, isFalse));
}
