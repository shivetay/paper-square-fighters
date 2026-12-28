// Zakup „Bez reklam” (ADR 0033): kiedy znika reklama, kiedy potwierdzamy zakup w Google Play i co widzi gracz.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart' show PurchaseStatus;
import 'package:paper_square_fighters/ads/ad_banner.dart';
import 'package:paper_square_fighters/ads/game_ads.dart';
import 'package:paper_square_fighters/feedback/settings.dart';
import 'package:paper_square_fighters/main.dart';
import 'package:paper_square_fighters/net/account.dart';
import 'package:paper_square_fighters/net/cosmetics.dart';
import 'package:paper_square_fighters/net/purchases.dart';
import 'package:paper_square_fighters/purchases/remove_ads.dart';
import 'package:paper_square_fighters/purchases/shop_purchases.dart';
import 'package:paper_square_fighters/purchases/store_item.dart';
import 'package:paper_square_fighters/settings_screen.dart';
import 'package:paper_square_fighters/shop_screen.dart';
import 'package:paper_square_fighters/ui/notebook.dart';
import 'package:paper_square_fighters/ui/palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_ads_sdk.dart';
import 'fake_cosmetics.dart';
import 'fake_purchases.dart';
import 'profile_test.dart' show FakeProfile;

class _Api implements NakamaApi {
  _Api(this.answer);

  final Map<String, dynamic> answer;
  Object? sent;

  @override
  Future<Map<String, dynamic>> rpc(String id, [Map<String, dynamic>? payload]) async {
    sent = payload;
    return answer;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

RemoveAds get removeAds => shopPurchases.removeAds;

void main() {
  late FakeSdk sdk;
  late FakePurchases server;
  late FakeBilling play;

  setUpAll(() async {
    final font = FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'));
    await font.load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await gameSettings.load();
    sdk = FakeSdk()..install();
    gameAds = GameAds();
    server = FakePurchases();
    play = FakeBilling();
    shopPurchases = ShopPurchases(billing: play);
  });

  tearDown(() async {
    await gameSettings.setAdsRemoved(false);
    await gameSettings.setCosmetics(null);
    shopPurchases = ShopPurchases();
  });

  /// W testWidgets czas stoi, więc odpowiedzi popycha [tester].
  Future<void> start([WidgetTester? tester]) async {
    shopPurchases.start(() => server);
    await (tester == null ? pumpEventQueue() : tester.pump());
  }

  group('start', () {
    test('sklep bez zakupu: cena z Google Play', () async {
      await start();
      expect([removeAds.state, removeAds.price], [StoreState.ready, '14,99 zł']);
      expect(gameSettings.adsRemoved, isFalse);
    });

    test('serwer bez kluczy albo brak produktu: „Coming soon”, a Google Play nietknięte bez kluczy', () async {
      server.available = false;
      await start();
      expect([removeAds.state, play.calls], [StoreState.comingSoon, 0]);
      server.available = true;
      play.inStore = false;
      await start();
      expect(removeAds.state, StoreState.comingSoon);
    });

    test('bez sieci zostaje uprawnienie z telefonu, a bez niego reklamy', () async {
      server.fail = true;
      await start();
      expect([removeAds.state, gameSettings.adsRemoved], [StoreState.offline, false]);
      await gameSettings.setAdsRemoved(true);
      await start();
      expect([removeAds.state, gameSettings.adsRemoved], [StoreState.owned, true]);
    });

    test('po zwrocie serwer odbiera uprawnienie', () async {
      await gameSettings.setAdsRemoved(true);
      await start();
      expect([removeAds.state, gameSettings.adsRemoved], [StoreState.ready, false]);
    });

    test('niedokończony zakup dokańcza się sam, bez przenoszenia', () async {
      play.onAccount = [purchase('t1', status: PurchaseStatus.restored)];
      await start();
      expect([server.claims, play.completed, removeAds.state], [['t1'], ['t1'], StoreState.owned]);
    });

    test('potwierdzony zakup (może innego profilu) zostaje nietknięty', () async {
      play.onAccount = [purchase('t1', status: PurchaseStatus.restored, acknowledged: true)];
      await start();
      expect([server.claims, removeAds.state], [isEmpty, StoreState.ready]);
    });

    test('niedokończony zakup innego profilu: potwierdzony w sklepie, ale bez uprawnienia tutaj', () async {
      play.onAccount = [purchase('t1', status: PurchaseStatus.restored)];
      server.refuse = PurchaseError.inUse;
      await start();
      expect([play.completed, gameSettings.adsRemoved, removeAds.message], [['t1'], false, null]);
    });
  });

  group('zakup', () {
    test('potwierdza w Google Play dopiero po odpowiedzi serwera', () async {
      await start();
      server.claiming = Completer();
      await removeAds.buy();
      play.send(purchase('t1'));
      await pumpEventQueue();
      expect([server.claims, play.completed, removeAds.state], [['t1'], isEmpty, StoreState.busy]);
      expect(gameSettings.adsRemoved, isFalse);
      server.claiming!.complete();
      await pumpEventQueue();
      expect([play.completed, removeAds.state, gameSettings.adsRemoved], [['t1'], StoreState.owned, true]);
    });

    for (final error in [...PurchaseError.values.where((e) => e != PurchaseError.inUse), null]) {
      test('odmowa ${error?.name ?? 'sieci'}: bez uprawnienia i bez potwierdzania w sklepie', () async {
        await start();
        server
          ..refuse = error
          ..fail = error == null;
        await removeAds.buy();
        play.send(purchase('t1'));
        await pumpEventQueue();
        expect([play.completed, gameSettings.adsRemoved], [isEmpty, false]);
        if (error == PurchaseError.pending) {
          expect(removeAds.state, StoreState.pending);
        } else {
          expect([removeAds.state, removeAds.message], [StoreState.ready, isNotNull]);
        }
      });
    }

    test('płatność w toku, anulowanie i błąd sklepu niczego nie zgłaszają', () async {
      await start();
      play.send(purchase('t1', status: PurchaseStatus.pending));
      expect(removeAds.state, StoreState.pending);
      play.send(purchase('', id: '', status: PurchaseStatus.canceled));
      expect([removeAds.state, removeAds.message], [StoreState.ready, null]);
      play.send(purchase('', id: '', status: PurchaseStatus.error));
      expect([removeAds.state, removeAds.message], [StoreState.ready, contains('Restore purchases')]);
      expect([server.claims, play.completed], [isEmpty, isEmpty]);
    });

    test('okno zakupu się nie otworzyło: można spróbować znowu', () async {
      await start();
      play.opens = false;
      await removeAds.buy();
      expect([removeAds.state, removeAds.message], [StoreState.ready, isNotNull]);
    });
  });

  group('przywracanie', () {
    test('przenosi zakup na ten profil', () async {
      play.onAccount = [purchase('t1', status: PurchaseStatus.restored, acknowledged: true)];
      await start();
      await shopPurchases.restore();
      expect([server.claims, removeAds.state, play.completed], [['restore:t1'], StoreState.owned, isEmpty]);
    });

    test('bez zakupu na koncie i po błędzie sklepu mówi, co się stało', () async {
      await start();
      await shopPurchases.restore();
      expect(shopPurchases.message, contains('No purchase found'));
      play.fail = true;
      await shopPurchases.restore();
      expect([removeAds.state, shopPurchases.message], [StoreState.ready, contains('Could not restore')]);
    });
  });

  group('zmiana profilu', () {
    test('usunięte konto traci uprawnienie, a spóźniona odpowiedź go nie oddaje', () async {
      await start();
      server.claiming = Completer();
      play.send(purchase('t1'));
      shopPurchases.profileDeleted();
      server.claiming!.complete();
      await pumpEventQueue();
      expect([gameSettings.adsRemoved, play.completed, removeAds.state], [false, isEmpty, StoreState.ready]);
    });

    test('po przejściu na inny profil liczy się jego uprawnienie, także bez sieci', () async {
      await start();
      server.removeAds = true;
      await shopPurchases.profileSwitched();
      expect(gameSettings.adsRemoved, isTrue);
      server.fail = true;
      await shopPurchases.profileSwitched();
      expect(gameSettings.adsRemoved, isFalse);
    });

    testWidgets('usunięcie konta w ustawieniach kasuje uprawnienie z telefonu', (tester) async {
      await gameSettings.setAdsRemoved(true);
      await tester.pumpWidget(MaterialApp(
          home: SettingsScreen(host: TextEditingController(), profile: () => FakeProfile(), forgetDevice: () async {})));
      await tester.ensureVisible(find.text('Delete account'));
      await tester.tap(find.text('Delete account'));
      await tester.pumpAndSettle();
      for (final label in ['Delete', 'Delete forever']) {
        await tester.tap(find.bySemanticsLabel(label));
        await tester.pumpAndSettle();
      }
      expect(gameSettings.adsRemoved, isFalse);
    });
  });

  group('reklamy', () {
    testWidgets('z zapamiętanym zakupem: bez zgody, SDK, banera i pustego miejsca', (tester) async {
      sdk.privacyOptionsRequired = true;
      await gameSettings.setAdsRemoved(true);
      await gameAds.init();
      await tester.pumpWidget(const PaperSquareFightersApp());
      await tester.pump();
      expect(sdk.calls, isEmpty);
      expect(tester.getSize(find.byType(AdBanner)), Size.zero);
      expect(gameAds.privacyOptions, isFalse);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('po zakupie baner znika od razu, a po zwrocie wraca', (tester) async {
      await gameAds.init();
      await tester.pumpWidget(const PaperSquareFightersApp());
      await tester.pump();
      expect(tester.getSize(find.byType(AdBanner)).height, greaterThan(0));
      gameAds.setRemoved(true);
      await tester.pump();
      expect(tester.getSize(find.byType(AdBanner)), Size.zero);
      expect(sdk.count('disposeAd'), sdk.count('loadBannerAd'));
      gameAds.setRemoved(false);
      await tester.pumpAndSettle();
      expect(gameAds.status, AdsStatus.ready);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('zakup w trakcie zbierania zgody: formularz się nie pokazuje, SDK nie startuje', (tester) async {
      sdk
        ..formRequired = true
        ..formLoading = Completer<void>();
      await tester.pumpWidget(const PaperSquareFightersApp());
      final init = gameAds.init();
      await tester.pump();
      gameAds.setRemoved(true);
      sdk.formLoading!.complete();
      await tester.pumpAndSettle();
      await init;
      expect([sdk.count('ConsentForm#show'), sdk.count('MobileAds#initialize')], [0, 0]);
      expect(gameAds.status, AdsStatus.off);
      await tester.pumpWidget(const SizedBox());
    });

    test('uprawnienie przeżywa restart aplikacji', () async {
      await gameSettings.setAdsRemoved(true);
      final restarted = GameSettings();
      await restarted.load();
      expect(restarted.adsRemoved, isTrue);
    });
  });

  group('sklep', () {
    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
          theme: gameThemeData(gameSettings.cosmetics.theme),
          home: ShopScreen(profile: FakeProfile(), cosmetics: FakeCosmetics(fail: true))));
      await tester.pumpAndSettle();
    }

    testWidgets('cena, kupowanie i przywracanie; cele dotyku mają 48 dp', (tester) async {
      await start(tester);
      await open(tester);
      final buy = find.widgetWithText(InkButton, 'Buy · 14,99 zł');
      final restore = find.widgetWithText(TextButton, 'Restore purchases');
      for (final target in [buy, restore]) {
        expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
      }
      await tester.tap(buy);
      await tester.pump();
      expect(play.bought, 1);
      expect(find.text('Waiting for Google Play…'), findsOneWidget);
      play.send(purchase('t1'));
      await tester.pumpAndSettle();
      expect(find.text('Owned. Thank you!'), findsOneWidget);
      expect(buy, findsNothing);
    });

    testWidgets('każdy stan ma swój tekst', (tester) async {
      server.fail = true;
      await start(tester);
      await open(tester);
      expect(find.textContaining('No connection'), findsNWidgets(2), reason: '„Bez reklam” i pakiet awatarów');
      server
        ..fail = false
        ..available = false;
      await shopPurchases.refresh();
      await tester.pump();
      expect(find.widgetWithText(Column, 'Coming soon'), findsWidgets);
      server.available = true;
      await shopPurchases.refresh();
      play.send(purchase('t1', status: PurchaseStatus.pending));
      await tester.pump();
      expect(find.textContaining('Payment pending'), findsOneWidget);
    });

    for (final theme in GameTheme.values) {
      testWidgets('mieści się w motywie ${theme.name} przy dużym tekście', (tester) async {
        await gameSettings.setCosmetics(Cosmetics(theme: theme));
        await start(tester);
        await tester.pumpWidget(const SizedBox());
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await open(tester);
        expect(tester.element(find.text('Remove ads')).palette.theme, theme);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('sieć', () {
    test('zgłoszenie wysyła tylko produkt, token i prośbę o przeniesienie', () async {
      final api = _Api({'removeAds': true});
      await NakamaPurchases(api).claimPermanent(removeAdsProduct, 't1', restore: true);
      expect(api.sent, {'product': 'remove_ads', 'token': 't1', 'restore': true});
    });

    test('odmowy serwera; nieznana znaczy „spróbuj później”', () async {
      for (final (wire, error) in [
        for (final e in PurchaseError.values) (e.wire, e),
        ('nowa', PurchaseError.later),
      ]) {
        await expectLater(NakamaPurchases(_Api({'error': wire})).claimPermanent(removeAdsProduct, 't1', restore: false),
            throwsA(isA<PurchaseRefused>().having((e) => e.error, 'error', error)));
      }
    });
  });
}
