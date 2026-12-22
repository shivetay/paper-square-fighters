// Reklamy (ADR 0016): cztery miejsca na baner i brak reklam bez uruchomionego SDK.
// Zamiast natywnego SDK odpowiada atrapa kanału wtyczki, więc testy widzą prawdziwe wywołania.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
// ignore: implementation_imports
import 'package:google_mobile_ads/src/ad_instance_manager.dart' show instanceManager;
import 'package:paper_square_fighters/ads/ad_banner.dart';
import 'package:paper_square_fighters/ads/game_ads.dart';
import 'package:paper_square_fighters/frenzy_training_screen.dart';
import 'package:paper_square_fighters/main.dart';
import 'package:paper_square_fighters/net/account.dart';
import 'package:paper_square_fighters/online_screen.dart';
import 'package:paper_square_fighters/profile_screen.dart';
import 'package:paper_square_fighters/training_screen.dart';
import 'package:paper_square_fighters/ui/avatars.dart';
import 'package:paper_square_fighters/ui/lobby_cards.dart';
import 'package:paper_square_fighters/ui/match_hud.dart';
import 'package:paper_square_fighters/ui/notebook.dart' show TornPagePainter;

/// Udaje natywną stronę google_mobile_ads: zapisuje wywołania i odsyła zdarzenia reklam.
class FakeSdk {
  final calls = <MethodCall>[];

  TestDefaultBinaryMessenger get _messenger => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void install() {
    _messenger.setMockMethodCallHandler(instanceManager.channel, (call) async {
      calls.add(call);
      if (call.method == 'MobileAds#initialize') return InitializationStatus(const {});
      return null;
    });
    _messenger.setMockMethodCallHandler(SystemChannels.platform_views, (call) async => null);
  }

  int count(String method) => calls.where((c) => c.method == method).length;

  int lastId(String method) => (calls.lastWhere((c) => c.method == method).arguments as Map)['adId'] as int;

  Future<void> send(int adId, String event, [Map<String, Object?> extra = const {}]) => _messenger.handlePlatformMessage(
      instanceManager.channel.name,
      instanceManager.channel.codec.encodeMethodCall(
          MethodCall('onAdEvent', <String, Object?>{'adId': adId, 'eventName': event, ...extra})),
      (_) {});
}

class OfflineProfile implements ProfileSource {
  @override
  Future<Profile> load() async => const Profile(nick: 'InkFox4821');

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  late FakeSdk sdk;

  setUpAll(() async {
    final font = FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'));
    await font.load();
  });

  setUp(() {
    sdk = FakeSdk()..install();
    gameAds = GameAds();
  });

  void phone(WidgetTester tester, [Size size = const Size(375, 812)]) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('bez uruchomionych reklam', () {
    testWidgets('menu, profil i szukanie rywala nie mają reklamy i nie wołają wtyczki', (tester) async {
      phone(tester);
      for (final screen in [
        const PaperSquareFightersApp(),
        MaterialApp(home: ProfileScreen(source: OfflineProfile())),
        const MaterialApp(home: OnlineScreen(host: '127.0.0.1')),
      ]) {
        await tester.pumpWidget(screen);
        await tester.pump();
        expect(tester.getSize(find.byType(AdBanner)), Size.zero, reason: '$screen');
        expect(find.byType(AdWidget), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
      expect(sdk.calls, isEmpty);
    });

    testWidgets('na komputerze init nic nie robi', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      await gameAds.init();
      debugDefaultTargetPlatformOverride = null;
      expect(gameAds.status, AdsStatus.off);
      expect(sdk.calls, isEmpty);
    });
  });

  group('baner', () {
    testWidgets('w menu: miejsce od pierwszej klatki, jedna reklama, w trakcie innego ekranu zwolniona', (tester) async {
      phone(tester);
      final init = gameAds.init();
      await tester.pumpWidget(const PaperSquareFightersApp());
      final slot = tester.getRect(find.byType(AdBanner));
      expect(slot.height, 50 + adBannerGap, reason: 'zarezerwowane, zanim SDK wystartuje');
      await init;
      await tester.pump();
      expect(sdk.count('loadBannerAd'), 1);
      expect(find.byType(AdWidget), findsNothing);

      final id = sdk.lastId('loadBannerAd');
      await sdk.send(id, 'onAdLoaded');
      await tester.pump();
      expect(find.byType(AdWidget), findsOneWidget);
      expect(tester.getRect(find.byType(AdBanner)), slot, reason: 'układ nie skacze');

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(sdk.count('disposeAd'), 1);
      expect(sdk.lastId('disposeAd'), id);
      expect(find.byType(AdWidget), findsNothing);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(sdk.count('loadBannerAd'), 2, reason: 'po powrocie nowa reklama');
      await tester.pumpWidget(const SizedBox());
      expect(sdk.count('disposeAd'), 2);
    });

    testWidgets('nieudane ładowanie nie zostawia widocznej ramki ani nie przesuwa menu', (tester) async {
      phone(tester);
      await gameAds.init();
      await tester.pumpWidget(const PaperSquareFightersApp());
      final slot = tester.getRect(find.byType(AdBanner));
      // ignore: invalid_use_of_protected_member
      await sdk.send(sdk.lastId('loadBannerAd'), 'onAdFailedToLoad', {'loadAdError': LoadAdError(3, '', '', null)});
      await tester.pump();
      expect(find.byType(AdWidget), findsNothing);
      expect(tester.getRect(find.byType(AdBanner)), slot);
      expect(sdk.count('disposeAd'), 1);
      expect(sdk.count('loadBannerAd'), 1, reason: 'bez pętli ponowień');
    });

    testWidgets('nieudane odświeżenie zostawia poprzednią reklamę', (tester) async {
      phone(tester);
      await gameAds.init();
      await tester.pumpWidget(const PaperSquareFightersApp());
      final id = sdk.lastId('loadBannerAd');
      await sdk.send(id, 'onAdLoaded');
      await tester.pump();
      // ignore: invalid_use_of_protected_member
      await sdk.send(id, 'onAdFailedToLoad', {'loadAdError': LoadAdError(3, '', '', null)});
      await tester.pump();
      expect(find.byType(AdWidget), findsOneWidget);
      expect(sdk.count('disposeAd'), 0);
    });

    testWidgets('w profilu znika przy otwartej klawiaturze i wraca bez ponownego ładowania', (tester) async {
      phone(tester);
      await gameAds.init();
      await tester.pumpWidget(MaterialApp(home: ProfileScreen(source: OfflineProfile())));
      await tester.pump();
      expect(find.byType(AdBanner), findsOneWidget);
      expect(tester.getRect(find.byType(AdBanner)).bottom, 812);

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();
      expect(find.byType(AdBanner), findsNothing);
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pump();
      expect(find.byType(AdBanner), findsOneWidget);
      expect(sdk.count('loadBannerAd'), 1);
    });

    testWidgets('przy szukaniu rywala jedna reklama mimo odświeżania co klatkę', (tester) async {
      phone(tester);
      await gameAds.init();
      await tester.pumpWidget(const MaterialApp(home: OnlineScreen(host: '127.0.0.1')));
      await sdk.send(sdk.lastId('loadBannerAd'), 'onAdLoaded');
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.byType(SearchCard), findsOneWidget);
      expect(find.byType(AdWidget), findsOneWidget);
      expect(sdk.count('loadBannerAd'), 1);
      await tester.pumpWidget(const SizedBox());
      expect(sdk.count('disposeAd'), 1);
    });

    testWidgets('gdy szukanie się kończy, reklama znika razem z kartką', (tester) async {
      phone(tester);
      await gameAds.init();
      // Publiczny adres bez klucza serwera: połączenie od razu się nie udaje, bez sieci.
      await tester.pumpWidget(const MaterialApp(home: OnlineScreen(host: 'example.com')));
      expect(find.byType(SearchCard), findsOneWidget);
      expect(sdk.count('loadBannerAd'), 1);
      await tester.pump();
      expect(find.byType(SearchCard), findsNothing);
      expect(find.byType(AdBanner), findsNothing);
      expect(sdk.count('disposeAd'), 1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('karta gotowości i ekran meczu nie mają reklamy', (tester) async {
      phone(tester);
      await gameAds.init();
      await tester.pumpWidget(MaterialApp(
        home: ReadyCard(
          leftMs: 3000,
          totalMs: 5000,
          myAvatar: const DoodleAvatar(index: 0, size: 56),
          rivalAvatar: const DoodleAvatar(index: 1, size: 56),
          meReady: false,
          rivalReady: false,
          sent: false,
          onReady: () {},
        ),
      ));
      expect(find.byType(AdBanner), findsNothing);
      for (final match in [const TrainingScreen(), const FrenzyTrainingScreen()]) {
        await tester.pumpWidget(MaterialApp(home: match));
        await tester.pump(const Duration(seconds: 4));
        expect(find.byType(AdBanner), findsNothing);
      }
      expect(sdk.count('loadBannerAd'), 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    });

    for (final (size, scale) in [
      (const Size(320, 480), 1.3),
      (const Size(375, 812), 1.0),
      (const Size(568, 320), 1.3),
      (const Size(812, 300), 1.3),
    ]) {
      testWidgets('nie zachodzi na „Cancel” na ${size.width.toInt()}×${size.height.toInt()} przy skali $scale',
          (tester) async {
        phone(tester, size);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await gameAds.init();
        await tester.pumpWidget(MaterialApp(
          home: SearchCard(timeMs: 0, status: '10 s, then a bot match', onCancel: () {}, footer: const AdBanner()),
        ));
        await tester.ensureVisible(find.bySemanticsLabel('Cancel'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        final cancel = tester.getRect(find.bySemanticsLabel('Cancel'));
        final banner = tester.getRect(find.byType(AdBanner));
        expect(cancel.bottom + 12 <= banner.top + adBannerGap, isTrue, reason: 'Cancel $cancel, baner $banner');
        expect(banner.bottom <= size.height && banner.width >= 320, isTrue);
      });
    }
  });

  group('pod kartką wyniku', () {
    Future<void> open(WidgetTester tester, Widget match) async {
      phone(tester);
      await gameAds.init();
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => match)),
            child: const Text('play'),
          ),
        ),
      ));
      await tester.tap(find.text('play'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> playToEnd(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 3));
      for (var i = 0; i < 60 && find.text('Next match').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('Next match'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> press(WidgetTester tester, String label) async {
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> leave(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));
    }

    for (final match in [const TrainingScreen(), const FrenzyTrainingScreen(botTapsPerS: 9)]) {
      testWidgets('${match.runtimeType}: miejsce i ładowanie od razu, reklama dopiero po 1,5 s', (tester) async {
        await open(tester, match);
        await tester.pump(const Duration(seconds: 3));
        while (find.text('Next match').evaluate().isEmpty) {
          expect(find.byType(AdBanner), findsNothing, reason: 'w meczu bez reklamy');
          await tester.pump(const Duration(milliseconds: 100));
        }
        final slot = tester.getRect(find.byType(AdBanner));
        expect(slot.size, const Size(320, 100 + adBannerGap));
        expect(sdk.count('loadBannerAd'), 1);
        final id = sdk.lastId('loadBannerAd');
        await sdk.send(id, 'onAdLoaded');
        await tester.pump(const Duration(milliseconds: 1490));
        expect(find.byType(AdWidget), findsNothing);
        await tester.pump(const Duration(milliseconds: 20));
        expect(tester.getSize(find.byType(AdWidget)), const Size(320, 100));
        expect(tester.getRect(find.byType(AdBanner)), slot, reason: 'układ nie skacze');

        await tester.tap(find.text('Menu'));
        await tester.pump();
        expect(sdk.count('disposeAd'), 0, reason: 'reklamy nie wolno zwolnić, dopóki jest w drzewie');
        await tester.pumpAndSettle();
        expect(find.text('play'), findsOneWidget);
        expect(find.byType(match.runtimeType), findsNothing);
        expect(find.byType(AdBanner), findsNothing);
        expect(sdk.count('disposeAd'), 1);
        expect(sdk.lastId('disposeAd'), id);
      });

      testWidgets('${match.runtimeType}: przyciski działają od razu, zanim pojawi się reklama', (tester) async {
        await open(tester, match);
        await playToEnd(tester);
        await press(tester, 'Next match');
        expect(find.text('Next match'), findsNothing);
        expect(find.byType(AdBanner), findsNothing, reason: 'nowy mecz bez reklamy');
        expect(sdk.count('disposeAd'), 1);

        await playToEnd(tester);
        expect(sdk.count('loadBannerAd'), 2, reason: 'reklama po każdym meczu');
        await tester.tap(find.text('Menu'));
        await tester.pumpAndSettle();
        expect(find.text('play'), findsOneWidget);
        expect(sdk.count('disposeAd'), 2);
      });
    }

    testWidgets('„Next match” przy widocznej reklamie od razu zaczyna mecz', (tester) async {
      await open(tester, const FrenzyTrainingScreen());
      await playToEnd(tester);
      await sdk.send(sdk.lastId('loadBannerAd'), 'onAdLoaded');
      await tester.pump(const Duration(milliseconds: 1500));
      expect(find.byType(AdWidget), findsOneWidget);
      await press(tester, 'Next match');
      expect(find.byType(FrenzyTrainingScreen), findsOneWidget);
      expect(find.byType(AdBanner), findsNothing);
      expect(sdk.count('disposeAd'), 1);
      await leave(tester);
    });

    testWidgets('bez uruchomionych reklam kartka wyniku nie ma na nie miejsca', (tester) async {
      phone(tester);
      await tester.pumpWidget(const MaterialApp(home: FrenzyTrainingScreen()));
      await playToEnd(tester);
      expect(tester.getSize(find.byType(AdBanner)), Size.zero);
      expect(sdk.calls, isEmpty);
      await leave(tester);
    });

    Future<void> showResult(WidgetTester tester) async {
      await gameAds.init();
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showMatchResult(context,
                outcome: MatchOutcome.win,
                how: 'by knockout',
                myScore: 120,
                theirScore: 114,
                myAvatar: const DoodleAvatar(index: 0, size: 44),
                rivalAvatar: const DoodleAvatar(index: 1, size: 44),
                points: '+3 · 42 pts'),
            child: const Text('end'),
          ),
        ),
      ));
      await tester.tap(find.text('end'));
      await tester.pump();
      await sdk.send(sdk.lastId('loadBannerAd'), 'onAdLoaded');
      await tester.pump(const Duration(milliseconds: 1500));
    }

    for (final (size, adHeight) in [
      (const Size(320, 568), 100.0),
      (const Size(375, 812), 100.0),
      (const Size(568, 320), 50.0),
      (const Size(812, 300), 50.0),
    ]) {
      for (final scale in [1.0, 1.3]) {
        testWidgets(
            '${size.width.toInt()}×${size.height.toInt()}, skala $scale: przyciski widoczne i co najmniej 24 dp od reklamy',
            (tester) async {
          phone(tester, size);
          tester.view.padding = const FakeViewPadding(bottom: 24);
          tester.view.viewPadding = const FakeViewPadding(bottom: 24);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await showResult(tester);
          expect(tester.takeException(), isNull);
          final ad = tester.getRect(find.byType(AdWidget));
          expect(ad.size, Size(320, adHeight));
          expect(ad.left >= 0 && ad.right <= size.width && ad.bottom <= size.height - 24, isTrue, reason: '$ad');
          for (final label in ['Menu', 'Next match']) {
            final button = tester.getRect(find.bySemanticsLabel(label));
            expect(button.top >= 0 && button.left >= 0 && button.right <= size.width, isTrue, reason: '$label $button');
            // Kartka jest obrócona w lewo, więc najniżej leży lewy dolny róg.
            final lowest = tester.getBottomLeft(find.bySemanticsLabel(label)).dy;
            expect(ad.top - lowest, greaterThanOrEqualTo(24), reason: '$label $button, reklama $ad');
          }
          // Cała kartka, razem z obrotem, kończy się nad reklamą.
          final page = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is TornPagePainter);
          expect(tester.getBottomLeft(page).dy, lessThanOrEqualTo(ad.top));
          await tester.tap(find.text('Menu'));
          await tester.pumpAndSettle();
          expect(find.text('Menu'), findsNothing);
          expect(sdk.count('disposeAd'), 1);
        });
      }
    }

    testWidgets('obrót telefonu wymienia reklamę na pasującą do ekranu', (tester) async {
      phone(tester);
      await showResult(tester);
      final first = sdk.lastId('loadBannerAd');
      tester.view.physicalSize = const Size(812, 375);
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(sdk.lastId('disposeAd'), first);
      expect(find.byType(AdWidget), findsNothing);
      await sdk.send(sdk.lastId('loadBannerAd'), 'onAdLoaded');
      await tester.pump();
      expect(tester.getSize(find.byType(AdWidget)), const Size(320, 50));
      await leave(tester);
    });
  });
}
