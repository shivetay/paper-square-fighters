// Pakiety stylistyczne (ADR 0036): co zawierają, co widzi gracz w sklepie i że wszystkie zakupy sprawdzamy naraz.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart' show PurchaseDetails, PurchaseStatus;
import 'package:paper_square_fighters/ads/game_ads.dart';
import 'package:paper_square_fighters/feedback/settings.dart';
import 'package:paper_square_fighters/net/cosmetics.dart';
import 'package:paper_square_fighters/net/purchases.dart';
import 'package:paper_square_fighters/purchases/shop_purchases.dart';
import 'package:paper_square_fighters/purchases/store_item.dart';
import 'package:paper_square_fighters/purchases/style_pack.dart';
import 'package:paper_square_fighters/shop_screen.dart';
import 'package:paper_square_fighters/theme_preview_screen.dart';
import 'package:paper_square_fighters/ui/notebook.dart';
import 'package:paper_square_fighters/ui/palette.dart';
import 'package:paper_square_fighters/ui/store_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_ads_sdk.dart';
import 'fake_cosmetics.dart';
import 'fake_purchases.dart';
import 'groups_test.dart' show FakeApi;
import 'profile_test.dart' show FakeProfile;

/// Serwer kosmetyków, który zna kupione pakiety, tak jak prawdziwy.
class _Cosmetics extends FakeCosmetics {
  _Cosmetics(this.purchases);

  final FakePurchases purchases;
  int loads = 0;

  @override
  Future<Cosmetics> load() async {
    loads++;
    final now = await super.load();
    return now.withOwned({...now.owned, for (final p in purchases.packs) ...StylePack.packContents[p]!});
  }

  @override
  Future<void> save(Cosmetics choice) async {
    stored = await load();
    await super.save(choice);
  }
}

PurchaseDetails restored(String id, {bool acknowledged = false}) =>
    purchase('t-$id', id: id, status: PurchaseStatus.restored, acknowledged: acknowledged);

PurchaseDetails nameless(PurchaseStatus status) => purchase('', id: '', status: status);

void main() {
  late FakePurchases server;
  late FakeBilling play;
  late _Cosmetics cosmetics;

  setUpAll(() async {
    final font = FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'));
    await font.load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await gameSettings.load();
    FakeSdk().install();
    gameAds = GameAds();
    server = FakePurchases();
    play = FakeBilling();
    cosmetics = _Cosmetics(server);
    shopPurchases = ShopPurchases(billing: play);
  });

  tearDown(() async {
    await gameSettings.setAdsRemoved(false);
    await gameSettings.setCosmetics(null);
    shopPurchases = ShopPurchases();
  });

  Future<void> start() async {
    shopPurchases.start(() => server);
    await pumpEventQueue();
  }

  StoreState stateOf(String id) => shopPurchases.packs[id]!.state;

  group('zawartość', () {
    test('liczby z ADR 0036 i te same produkty co na serwerze', () {
      expect({for (final MapEntry(:key, :value) in StylePack.packContents.entries) key: value.length}, {
        'style_avatars': 14,
        'style_emotes': 6,
        'style_boards': 9,
        'style_pens': 6,
        'style_themes': 3,
        'theme_chalkboard': 1,
        'theme_wood': 1,
        'theme_brick': 1,
      });
      final src = File('../server/src/cosmetics.ts').readAsStringSync();
      final packs = RegExp(r'STYLE_PACKS[^=]*= \{([^;]*)\n\};').firstMatch(src.replaceAll('\r', ''))!.group(1)!;
      expect({for (final m in RegExp(r'^  (\w+):', multiLine: true).allMatches(packs)) m.group(1)},
          StylePack.packContents.keys.toSet());
    });
  });

  group('sprawdzenie', () {
    test('jedno zapytanie do serwera, o ceny i o zakupy dla wszystkich produktów', () async {
      await start();
      expect([server.loads, play.ownedCalls], [1, 1]);
      expect(play.asked, [
        {removeAdsProduct, ...StylePack.packContents.keys}
      ]);
      expect(shopPurchases.avatars.price, '6,99 zł');
      expect(shopPurchases.packs.values.map((p) => p.state).toSet(), {StoreState.ready});
    });

    test('serwer bez kluczy: „Coming soon” i nietknięty sklep; pakiet kupiony wcześniej zostaje', () async {
      server
        ..available = false
        ..packs.add(pensProduct);
      await start();
      expect([stateOf(emotesProduct), stateOf(pensProduct), play.calls], [StoreState.comingSoon, StoreState.owned, 0]);
      expect(shopPurchases.canRestore, isFalse);
    });

    test('produktu nie ma w sklepie: „Coming soon”', () async {
      play.inStore = false;
      await start();
      expect([stateOf(emotesProduct), shopPurchases.canRestore], [StoreState.comingSoon, false]);
    });

    test('bez sieci obowiązuje ostatnio znane posiadanie', () async {
      await gameSettings.setCosmetics(Cosmetics(owned: StylePack.packContents[pensProduct]!));
      server.fail = true;
      await start();
      expect([stateOf(pensProduct), stateOf(emotesProduct)], [StoreState.owned, StoreState.offline]);
    });

    test('przerwane zakupy dokańczają się przy starcie, każdy ze swoim produktem', () async {
      play.onAccount = [
        restored(pensProduct),
        restored(removeAdsProduct),
        restored(themeProduct('wood')),
        restored(emotesProduct, acknowledged: true), // może należeć do innego profilu
      ];
      await start();
      expect(server.packs, {pensProduct, 'theme_wood'});
      expect([server.removeAds, server.claims.length], [true, 3]);
      expect(play.completed, unorderedEquals(['t-remove_ads', 't-style_pens', 't-theme_wood']));
      expect([stateOf(pensProduct), stateOf(emotesProduct)], [StoreState.owned, StoreState.ready]);
    });

    test('zakup potwierdzony w trakcie sprawdzania nie zostawia innych produktów bez odpowiedzi', () async {
      await start();
      final check = shopPurchases.refresh();
      play.send(purchase('t1', id: pensProduct));
      await check;
      await pumpEventQueue();
      expect([stateOf(pensProduct), stateOf(emotesProduct)], [StoreState.owned, StoreState.ready]);
    });
  });

  group('zakup', () {
    test('potwierdza w Google Play dopiero po zgodzie serwera, a inne produkty zostają nietknięte', () async {
      await start();
      server.claiming = Completer();
      await shopPurchases.buy(shopPurchases.emotes);
      play.send(purchase('t1', id: emotesProduct));
      await pumpEventQueue();
      expect([server.claims, play.completed, stateOf(emotesProduct)], [['t1'], isEmpty, StoreState.busy]);
      server.claiming!.complete();
      await pumpEventQueue();
      expect([play.completed, server.packs, stateOf(emotesProduct)], [['t1'], {emotesProduct}, StoreState.owned]);
      expect([stateOf(pensProduct), shopPurchases.removeAds.state, gameSettings.adsRemoved],
          [StoreState.ready, StoreState.ready, false]);
    });

    test('anulowanie i błąd bez produktu dotyczą tylko ostatniego okna', () async {
      await start();
      for (final (status, message) in [(PurchaseStatus.canceled, isNull), (PurchaseStatus.error, isNotNull)]) {
        await shopPurchases.buy(shopPurchases.boards);
        expect(stateOf(boardsProduct), StoreState.busy);
        play.send(nameless(status));
        expect([stateOf(boardsProduct), shopPurchases.boards.message], [StoreState.ready, message]);
        for (final other in [shopPurchases.removeAds, ...shopPurchases.packs.values]) {
          if (other != shopPurchases.boards) expect(other.message, isNull, reason: other.id);
        }
      }
    });

    test('drugie okno nie otwiera się, dopóki trwa pierwszy zakup', () async {
      await start();
      await shopPurchases.buy(shopPurchases.boards);
      await shopPurchases.buy(shopPurchases.pens);
      expect([play.bought, play.lastOpened], [1, boardsProduct]);
    });

    test('czekająca płatność i in_use', () async {
      await start();
      play.send(purchase('t1', id: pensProduct, status: PurchaseStatus.pending));
      expect([stateOf(pensProduct), server.claims], [StoreState.pending, isEmpty]);
      server.refuse = PurchaseError.inUse;
      play.send(purchase('t2', id: emotesProduct));
      await pumpEventQueue();
      expect([play.completed, stateOf(emotesProduct), shopPurchases.emotes.message],
          [['t2'], StoreState.ready, contains('Restore purchases')]);
    });
  });

  group('przywracanie', () {
    test('jedno dla „Bez reklam” i wszystkich pakietów', () async {
      play.onAccount = [
        for (final id in [removeAdsProduct, avatarsProduct, themesProduct]) restored(id, acknowledged: true),
      ];
      await start();
      expect(server.claims, isEmpty);
      play.ownedCalls = 0;
      await shopPurchases.restore();
      expect(server.claims, ['restore:t-remove_ads', 'restore:t-style_avatars', 'restore:t-style_themes']);
      expect([play.ownedCalls, server.removeAds, server.packs], [1, true, {avatarsProduct, themesProduct}]);
      expect([shopPurchases.message, shopPurchases.canRestore], ['Purchases restored.', true]);
    });

    test('mówi, co się nie udało', () async {
      play.onAccount = [restored(pensProduct, acknowledged: true)];
      await start();
      for (final (error, text) in [
        (PurchaseError.refunded, 'refunded'),
        (PurchaseError.pending, 'waiting for the payment'),
        (PurchaseError.later, 'Could not restore'),
      ]) {
        server.refuse = error;
        await shopPurchases.restore();
        expect(shopPurchases.message, contains(text));
      }
    });

    test('zmiana profilu w trakcie: nowy profil niczego nie dostaje', () async {
      play.onAccount = [restored(pensProduct, acknowledged: true), restored(boardsProduct, acknowledged: true)];
      await start();
      server.claiming = Completer();
      final restoring = shopPurchases.restore();
      await pumpEventQueue();
      shopPurchases.profileDeleted();
      server.claiming!.complete();
      await restoring;
      expect([server.claims.length, shopPurchases.message, shopPurchases.restoring], [1, null, false]);
      expect([stateOf(pensProduct), stateOf(boardsProduct)], [StoreState.ready, StoreState.ready]);
    });
  });

  group('sklep', () {
    Future<void> open(WidgetTester tester, {Size size = const Size(400, 1400), double text = 1}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      shopPurchases.start(() => server);
      await tester.pump();
      await tester.pumpWidget(ListenableBuilder(
          listenable: gameSettings,
          builder: (context, home) => MaterialApp(theme: gameThemeData(gameSettings.cosmetics.theme), home: home),
          child: ShopScreen(profile: FakeProfile(), cosmetics: cosmetics)));
      await tester.pumpAndSettle();
    }

    Future<void> tab(WidgetTester tester, String name) async {
      await tester.ensureVisible(find.bySemanticsLabel(name));
      await tester.tap(find.bySemanticsLabel(name));
      await tester.pumpAndSettle();
    }

    Finder card(String title) => find.widgetWithText(StoreCard, title);

    Finder buy(String price) => find.widgetWithText(InkButton, 'Buy · $price');

    for (final (name, title, price, id) in [
      ('Avatars', 'All avatars', '6,99 zł', avatarsProduct),
      ('Emotes', 'All emotes', '2,99 zł', emotesProduct),
      ('Boards', 'All boards', '7,99 zł', boardsProduct),
      ('Pens', 'All pens', '14,98 zł', pensProduct),
    ]) {
      testWidgets('$title: jedna oferta z ceną, po zakupie rzeczy od razu odblokowane', (tester) async {
        await open(tester);
        await tab(tester, name);
        final count = StylePack.packContents[id]!.length;
        expect(find.descendant(of: card(title), matching: find.textContaining('$count more')), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('In the pack')), findsNWidgets(count));
        expect(tester.getSize(buy(price)).height, greaterThanOrEqualTo(48));
        await tester.tap(buy(price));
        await tester.pump();
        expect(play.lastOpened, id);
        final loads = cosmetics.loads;
        play.send(purchase('t1', id: id));
        await tester.pumpAndSettle();
        expect(cosmetics.loads, loads + 1);
        expect(find.bySemanticsLabel(RegExp('In the pack')), findsNothing);
        expect(find.descendant(of: card(title), matching: find.text('Owned. Thank you!')), findsOneWidget);
        expect(find.textContaining(price), findsNothing);
      });
    }

    testWidgets('kupiony awatar da się włączyć bez restartu', (tester) async {
      await open(tester);
      play.send(purchase('t1', id: avatarsProduct));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Avatar: ghost, Owned'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Avatar: ghost, In use'), findsOneWidget);
    });

    testWidgets('motyw kupuje się w podglądzie i od razu włącza; zestaw znika, bo gracz ma już jeden', (tester) async {
      await open(tester);
      await tab(tester, 'Themes');
      expect(card('All themes'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^Theme: .*\n9,99 zł')), findsNWidgets(3));
      await tester.tap(find.bySemanticsLabel(RegExp('^Theme: Wood')));
      await tester.pumpAndSettle();
      expect(find.text('Use this theme'), findsNothing);
      await tester.tap(buy('9,99 zł'));
      await tester.pump();
      expect([play.lastOpened, find.text('Waiting for Google Play…').evaluate().length], ['theme_wood', 1]);
      play.send(purchase('t1', id: 'theme_wood'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this theme'));
      await tester.pumpAndSettle();
      expect([cosmetics.stored.theme, gameSettings.cosmetics.theme], [GameTheme.wood, GameTheme.wood]);
      expect(card('All themes'), findsNothing);
      expect(find.bySemanticsLabel(RegExp(r'^Theme: .*\n9,99 zł')), findsNWidgets(2));
    });

    testWidgets('zestaw odblokowuje trzy motywy i zostaje jako posiadany', (tester) async {
      await open(tester);
      await tab(tester, 'Themes');
      await tester.tap(buy('19,99 zł'));
      play.send(purchase('t1', id: themesProduct));
      await tester.pumpAndSettle();
      expect(find.descendant(of: card('All themes'), matching: find.text('Owned. Thank you!')), findsOneWidget);
      expect(find.textContaining('9,99 zł'), findsNothing);
      expect(find.bySemanticsLabel(RegExp(r'^Theme: .*\nOwned')), findsNWidgets(3));
    });

    testWidgets('czekająca płatność za motyw albo zestaw nie daje zapłacić za to samo drugi raz', (tester) async {
      await open(tester);
      await tab(tester, 'Themes');
      play.send(purchase('t1', id: 'theme_brick', status: PurchaseStatus.pending));
      await tester.pumpAndSettle();
      expect(card('All themes'), findsNothing);
      expect(find.bySemanticsLabel(RegExp(r'^Theme: Brick wall.*\nPayment pending')), findsOneWidget);

      await shopPurchases.refresh(); // płatność przepadła
      play.send(purchase('t2', id: themesProduct, status: PurchaseStatus.pending));
      await tester.pumpAndSettle();
      expect(find.descendant(of: card('All themes'), matching: find.textContaining('Payment pending')), findsOneWidget);
      await tester.tap(find.bySemanticsLabel(RegExp('^Theme: Wood')));
      await tester.pumpAndSettle();
      expect(find.byType(ThemePreviewScreen), findsOneWidget);
      expect(find.textContaining('Buy'), findsNothing);
      expect(find.textContaining('Payment pending'), findsOneWidget);
    });

    testWidgets('serwer bez zakupów: same podpisy „Coming soon”, bez cen i przywracania', (tester) async {
      server.available = false;
      await open(tester);
      for (final name in ['Avatars', 'Emotes', 'Boards', 'Pens', 'Themes']) {
        await tab(tester, name);
        expect(find.textContaining('zł'), findsNothing);
        expect(find.textContaining('Buy'), findsNothing);
        expect(find.text('Restore purchases'), findsNothing);
        expect(find.textContaining('Coming soon'), findsWidgets);
      }
      expect(play.calls, 0);
    });

    testWidgets('przywracanie zostaje widoczne po zakupie „Bez reklam” i mówi, co zrobiło', (tester) async {
      server.removeAds = true;
      await open(tester);
      final restore = find.widgetWithText(TextButton, 'Restore purchases');
      expect(tester.getSize(restore).height, greaterThanOrEqualTo(48));
      await tester.tap(restore);
      await tester.pumpAndSettle();
      expect(find.textContaining('No purchase found'), findsOneWidget);
    });

    testWidgets('po zwrocie wybór i oferta wracają przy otwarciu sklepu', (tester) async {
      await gameSettings.setAvatar(9);
      await gameSettings.setCosmetics(Cosmetics(
          owned: {...StylePack.packContents[avatarsProduct]!, 'theme:wood'}, theme: GameTheme.wood));
      await open(tester);
      expect([gameSettings.cosmetics.theme, gameSettings.avatar], [GameTheme.notebook, null]);
      expect(buy('6,99 zł'), findsOneWidget);
    });

    for (final theme in GameTheme.values) {
      testWidgets('oferty mieszczą się na wąskim telefonie przy dużym tekście: ${theme.name}', (tester) async {
        await gameSettings.setCosmetics(Cosmetics(theme: theme, owned: {'theme:${theme.name}'}));
        cosmetics.stored = gameSettings.cosmetics;
        await open(tester, size: const Size(320, 640), text: 1.6);
        for (final name in ['Avatars', 'Emotes', 'Boards', 'Pens', 'Themes']) {
          await tab(tester, name);
          expect(tester.takeException(), isNull, reason: name);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        }
        await tester.pumpWidget(MaterialApp(
            home: ThemePreviewScreen(theme: theme == GameTheme.wood ? GameTheme.brick : GameTheme.wood)));
        await tester.pump();
        expect(buy('9,99 zł'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  test('sieć: pakiety z odpowiedzi serwera; starszy serwer ich nie podaje', () async {
    final now = await NakamaPurchases(FakeApi({'available': true, 'removeAds': false, 'packs': ['theme_wood']})).load();
    expect(now.packs, {'theme_wood'});
    expect((await NakamaPurchases(FakeApi({'available': true, 'removeAds': true})).load()).packs, isEmpty);
  });
}
