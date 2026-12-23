// Wymuszona aktualizacja (ADR 0021): kiedy gra się blokuje, kiedy odblokowuje i kiedy otwiera okno sklepu.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/ads/game_ads.dart';
import 'package:paper_square_fighters/main.dart';
import 'package:paper_square_fighters/menu_gate.dart';
import 'package:paper_square_fighters/ui/notebook.dart';
import 'package:paper_square_fighters/update/forced_update.dart';

import 'fake_ads_sdk.dart';

class FakeStore implements UpdateStore {
  bool available = true;

  /// Brak sieci, błąd Play albo APK spoza sklepu.
  bool checkFails = false;
  bool startFails = false;
  int checks = 0;
  int starts = 0;

  /// Ustawione = trwa, dopóki test nie dokończy.
  Completer<void>? checking;
  Completer<void>? updating;

  @override
  Future<bool> updateAvailable() async {
    checks++;
    await checking?.future;
    if (checkFails) throw PlatformException(code: 'TASK_FAILURE');
    return available;
  }

  @override
  Future<void> startUpdate() async {
    starts++;
    if (startFails) throw StateError('not allowed');
    await updating?.future;
  }
}

void main() {
  final block = find.text('Update required');
  final button = find.widgetWithText(InkButton, 'Update');
  late FakeStore store;

  setUpAll(() async {
    final font = FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'));
    await font.load();
  });

  setUp(() {
    store = FakeStore();
    gameAds = GameAds();
  });

  Future<void> openMenu(WidgetTester tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const PaperSquareFightersApp());
  }

  Future<void> startApp(WidgetTester tester) async {
    await openMenu(tester);
    addTearDown(ForcedUpdate(store, menuGate).start().dispose);
    await tester.pumpAndSettle();
  }

  /// Aplikacja schodzi w tło i wraca, także po zamknięciu okna Google.
  Future<void> resume(WidgetTester tester) async {
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  testWidgets('bez aktualizacji gra działa, a każdy powrót sprawdza ponownie', (tester) async {
    store.available = false;
    await startApp(tester);
    expect(block, findsNothing);
    await resume(tester);
    expect(store.checks, 2);
    expect(store.starts, 0);

    store.available = true;
    await resume(tester);
    expect(block, findsOneWidget, reason: 'wersja wyszła, gdy gra była w tle');
    expect(store.starts, 1);
  });

  testWidgets('dostępna aktualizacja blokuje grę i otwiera okno sklepu', (tester) async {
    await startApp(tester);
    expect(block, findsOneWidget);
    expect(find.text('Quick match'), findsNothing);
    expect(store.starts, 1);
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
  });

  testWidgets('po anulowaniu okno wraca tylko z przycisku', (tester) async {
    store.updating = Completer<void>();
    await startApp(tester);
    await resume(tester);
    expect(store.checks, 1, reason: 'okno sklepu jeszcze otwarte');
    store.updating!.complete();
    await tester.pump();
    await resume(tester);
    await resume(tester);
    expect(block, findsOneWidget);
    expect(store.checks, 3);
    expect(store.starts, 1);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(store.checks, 4, reason: 'każde okno potrzebuje świeżego sprawdzenia');
    expect(store.starts, 2);
    await resume(tester);
    expect(store.starts, 2);
  });

  testWidgets('przycisk w trakcie sprawdzania otwiera okno po nim, raz', (tester) async {
    await startApp(tester);
    store.checking = Completer<void>();
    await resume(tester);
    await tester.tap(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(store.starts, 1);
    store.checking!.complete();
    await tester.pumpAndSettle();
    expect(store.checks, 2);
    expect(store.starts, 2);
  });

  testWidgets('błąd uruchomienia aktualizacji zostawia blokadę z działającym przyciskiem', (tester) async {
    store.startFails = true;
    await startApp(tester);
    expect(block, findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(store.starts, 2);
    expect(block, findsOneWidget);
  });

  testWidgets('nieudane sprawdzenie nie blokuje gry', (tester) async {
    store.checkFails = true;
    await startApp(tester);
    expect(block, findsNothing);
    expect(find.text('Quick match'), findsOneWidget);
    expect(store.starts, 0);
  });

  testWidgets('blokada zostaje po nieudanym sprawdzeniu, a znika, gdy aktualizacji już nie ma', (tester) async {
    await startApp(tester);
    store.checkFails = true;
    await resume(tester);
    expect(block, findsOneWidget);

    store
      ..checkFails = false
      ..available = false;
    await resume(tester);
    expect(block, findsNothing);
    expect(find.text('Quick match'), findsOneWidget);

    store.available = true;
    await resume(tester);
    expect(block, findsOneWidget);
    expect(store.starts, 2, reason: 'nowa blokada otwiera okno znowu');
  });

  testWidgets('blokada czeka, aż gracz wróci do menu', (tester) async {
    store.available = false;
    await startApp(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    store.available = true;
    await resume(tester);
    await resume(tester);
    expect(block, findsNothing, reason: 'nie zasłania innego ekranu, np. meczu');
    expect(store.starts, 0);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(block, findsOneWidget);
    expect(store.starts, 1);
  });

  testWidgets('wstecz nie zamyka blokady', (tester) async {
    await startApp(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(block, findsOneWidget);
    expect(find.text('Quick match'), findsNothing);
  });

  group('formularz zgody', () {
    late FakeSdk sdk;

    setUp(() => sdk = FakeSdk()
      ..install()
      ..formRequired = true);

    testWidgets('nie wyskakuje na blokadzie, tylko po jej zniknięciu', (tester) async {
      await startApp(tester);
      final init = gameAds.init();
      await tester.pumpAndSettle();
      expect(sdk.count('ConsentForm#show'), 0);

      store.available = false;
      await resume(tester);
      await init;
      expect(sdk.count('ConsentForm#show'), 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('blokada czeka, aż gracz odpowie', (tester) async {
      await openMenu(tester);
      final answer = Completer<void>();
      unawaited(menuGate.onMenu(() => answer.future));
      addTearDown(ForcedUpdate(store, menuGate).start().dispose);
      await tester.pumpAndSettle();
      expect(block, findsNothing);
      answer.complete();
      await tester.pumpAndSettle();
      expect(block, findsOneWidget);
    });

    testWidgets('po powrocie do menu pokazuje się jedno naraz', (tester) async {
      await openMenu(tester);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      final answer = Completer<void>();
      unawaited(menuGate.onMenu(() => answer.future));
      addTearDown(ForcedUpdate(store, menuGate).start().dispose);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(block, findsNothing);
      answer.complete();
      await tester.pumpAndSettle();
      expect(block, findsOneWidget);
    });
  });

  group('Google Play', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('de.ffuf.in_app_update/methods');
    const links = MethodChannel('plugins.flutter.io/url_launcher');
    final opened = <String>[];
    final calls = <String>[];
    var availability = 2;
    var allowed = true;
    var updateError = 'USER_DENIED_UPDATE';

    setUp(() {
      calls.clear();
      updateError = 'USER_DENIED_UPDATE';
      opened.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(links, (call) async {
        opened.add((call.arguments as Map)['url'] as String);
        return true;
      });
      allowed = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'performImmediateUpdate') throw PlatformException(code: updateError);
        return {
          'updateAvailability': availability,
          'immediateAllowed': allowed,
          'flexibleAllowed': false,
          'installStatus': 0,
          'packageName': 'test',
          'updatePriority': 0,
        };
      });
    });

    test('nowa i przerwana aktualizacja blokują, brak nowej nie', () async {
      final play = PlayUpdateStore();
      availability = 1;
      expect(await play.updateAvailable(), isFalse);
      availability = 2;
      expect(await play.updateAvailable(), isTrue);
      availability = 3;
      expect(await play.updateAvailable(), isTrue);
      await play.startUpdate();
      expect(calls.last, 'performImmediateUpdate', reason: 'przerwana rusza od nowa, a anulowanie nie jest błędem');
      expect(opened, isEmpty, reason: 'anulowanie nie wyrzuca gracza do sklepu');
    });

    test('nieznany stan to nieudane sprawdzenie', () {
      availability = 0;
      expect(PlayUpdateStore().updateAvailable(), throwsStateError);
    });

    test('okno rusza tylko po świeżym sprawdzeniu, które na nie pozwala, a inaczej strona sklepu', () async {
      final play = PlayUpdateStore();
      availability = 2;
      await play.updateAvailable();
      await play.startUpdate();
      await play.startUpdate();
      expect(opened, hasLength(1));
      allowed = false;
      await play.updateAvailable();
      await play.startUpdate();
      expect(opened, hasLength(2));
      expect(calls.where((c) => c == 'performImmediateUpdate'), hasLength(1));
    });

    test('błąd okna aktualizacji otwiera stronę sklepu', () async {
      final play = PlayUpdateStore();
      availability = 2;
      updateError = 'IN_APP_UPDATE_FAILED';
      await play.updateAvailable();
      await play.startUpdate();
      expect(opened, [PlayUpdateStore.storePage.toString()]);
    });
  });

  test('debug nie sprawdza aktualizacji', () => expect(ForcedUpdate.supported, isFalse));
}
