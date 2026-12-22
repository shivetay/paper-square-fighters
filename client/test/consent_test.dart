// Zgoda na reklamy (ADR 0018) i linki prawne w ustawieniach.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:paper_square_fighters/ads/ad_banner.dart';
import 'package:paper_square_fighters/ads/game_ads.dart';
import 'package:paper_square_fighters/legal_links.dart';
import 'package:paper_square_fighters/main.dart';
import 'package:paper_square_fighters/settings_screen.dart';

import 'fake_ads_sdk.dart';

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

  Future<void> openMenu(WidgetTester tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const PaperSquareFightersApp());
  }

  group('start', () {
    testWidgets('SDK rusza dopiero po sprawdzeniu zgody', (tester) async {
      await openMenu(tester);
      await gameAds.init();
      final methods = sdk.calls.map((c) => c.method).toList();
      expect(methods.first, 'ConsentInformation#requestConsentInfoUpdate');
      expect(methods.indexOf('MobileAds#initialize'), greaterThan(methods.indexOf('ConsentInformation#canRequestAds')));
      expect(sdk.count('UserMessagingPlatform#loadConsentForm'), 0, reason: 'zgoda niewymagana, więc bez formularza');
      expect(gameAds.status, AdsStatus.ready);
    });

    testWidgets('bez zgody SDK nie startuje, a menu nie ma miejsca na baner', (tester) async {
      sdk.canRequestAds = false;
      await openMenu(tester);
      await gameAds.init();
      await tester.pump();
      expect(gameAds.status, AdsStatus.off);
      expect(sdk.count('MobileAds#initialize'), 0);
      expect(sdk.count('loadBannerAd'), 0);
      expect(tester.getSize(find.byType(AdBanner)), Size.zero);
    });

    testWidgets('bez sieci obowiązuje zgoda z poprzedniego uruchomienia', (tester) async {
      sdk.updateFails = true;
      await openMenu(tester);
      await gameAds.init();
      expect(sdk.count('UserMessagingPlatform#loadConsentForm'), 0);
      expect(gameAds.status, AdsStatus.ready);

      sdk.canRequestAds = false;
      gameAds = GameAds();
      await gameAds.init();
      expect(gameAds.status, AdsStatus.off);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('po odpowiedzi w formularzu reklamy ruszają', (tester) async {
      sdk
        ..formRequired = true
        ..canRequestAds = false
        ..onForm = () => sdk.canRequestAds = true;
      await openMenu(tester);
      await gameAds.init();
      expect(sdk.count('ConsentForm#show'), 1);
      expect(sdk.count('ConsentForm#dispose'), 1);
      expect(gameAds.status, AdsStatus.ready);
    });
  });

  testWidgets('formularz czeka, aż gracz wróci do menu', (tester) async {
    sdk
      ..formRequired = true
      ..canRequestAds = false
      ..formLoading = Completer<void>()
      ..onForm = () => sdk.canRequestAds = true;
    await openMenu(tester);
    final init = gameAds.init();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    sdk.formLoading!.complete();
    await tester.pumpAndSettle();
    expect(sdk.count('ConsentForm#show'), 0, reason: 'nie zasłania innego ekranu, np. meczu');

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await init;
    expect(sdk.count('ConsentForm#show'), 1);
    expect(gameAds.status, AdsStatus.ready);
  });

  group('ustawienia', () {
    final opened = <Uri>[];
    var works = true;

    Future<void> openSettings(WidgetTester tester) async {
      opened.clear();
      await tester.pumpWidget(MaterialApp(
        home: SettingsScreen(
          host: TextEditingController(),
          profile: () => throw UnimplementedError(),
          openLink: (uri) async {
            opened.add(uri);
            return works;
          },
        ),
      ));
    }

    testWidgets('polityka i regulamin otwierają stronę gry', (tester) async {
      works = true;
      await openSettings(tester);
      for (final label in ['Privacy Policy', 'Terms of Service']) {
        await tester.ensureVisible(find.text(label));
        final button = find.ancestor(of: find.text(label), matching: find.byType(TextButton));
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        await tester.tap(button);
        await tester.pump();
      }
      expect(opened, [privacyPolicyUrl, termsUrl]);
      expect(opened.every((u) => u.isScheme('https')), isTrue);
    });

    testWidgets('bez przeglądarki gracz widzi adres', (tester) async {
      works = false;
      await openSettings(tester);
      await tester.tap(find.text('Privacy Policy'));
      await tester.pumpAndSettle();
      expect(find.textContaining('$privacyPolicyUrl'), findsOneWidget);
    });

    testWidgets('„Ad privacy” jest tylko tam, gdzie wymaga tego prawo', (tester) async {
      await gameAds.init();
      await openSettings(tester);
      expect(find.text('Ad privacy'), findsNothing);
    });

    testWidgets('zmiana zgody w „Ad privacy” wyłącza i włącza reklamy', (tester) async {
      sdk.privacyOptionsRequired = true;
      await gameAds.init();
      await openSettings(tester);

      sdk.onForm = () => sdk.canRequestAds = false;
      await tester.tap(find.text('Ad privacy'));
      await tester.pumpAndSettle();
      expect(sdk.count('UserMessagingPlatform#showPrivacyOptionsForm'), 1);
      expect(gameAds.status, AdsStatus.off);
      expect(find.text('Ad privacy'), findsOneWidget, reason: 'zgodę da się przywrócić');

      sdk.onForm = () => sdk.canRequestAds = true;
      await tester.tap(find.text('Ad privacy'));
      await tester.pumpAndSettle();
      expect(gameAds.status, AdsStatus.ready);
      expect(sdk.count('MobileAds#initialize'), 1, reason: 'SDK startuje raz');
    });
  });

  test('reklamy są niespersonalizowane', () {
    final ad = gameAds.createBanner(size: AdSize.banner, onLoaded: (_) {}, onFailed: (_) {});
    expect(ad.request.nonPersonalizedAds, isTrue);
  });
}
