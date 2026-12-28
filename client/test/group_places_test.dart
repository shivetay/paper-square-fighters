// Zakup 6 miejsc w grupie (ADR 0034): do której grupy trafia, kiedy jest zużyty w Google Play i co widzi gracz.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart' show PurchaseDetails, PurchaseStatus;
import 'package:paper_square_fighters/feedback/settings.dart';
import 'package:paper_square_fighters/group_screen.dart';
import 'package:paper_square_fighters/net/cosmetics.dart';
import 'package:paper_square_fighters/net/purchases.dart';
import 'package:paper_square_fighters/purchases/group_places.dart';
import 'package:paper_square_fighters/purchases/remove_ads.dart';
import 'package:paper_square_fighters/purchases/shop_purchases.dart';
import 'package:paper_square_fighters/purchases/store_item.dart';
import 'package:paper_square_fighters/ui/notebook.dart';
import 'package:paper_square_fighters/ui/palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_friends.dart';
import 'fake_purchases.dart';
import 'groups_test.dart' as groups show group;
import 'groups_test.dart' show FakeApi, FakeGroups;

PurchaseDetails places(String token, {PurchaseStatus status = PurchaseStatus.purchased}) =>
    purchase(token, status: status, id: groupPlacesProduct);

/// Zakup bez produktu: tak wtyczka zgłasza zamknięte okno i błąd sklepu.
PurchaseDetails nameless(PurchaseStatus status) => purchase('', id: '', status: status);

RemoveAds get removeAds => shopPurchases.removeAds;

void main() {
  late FakePurchases server;
  late FakeBilling play;

  setUpAll(() async {
    final font = FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'));
    await font.load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await gameSettings.load();
    server = FakePurchases();
    play = FakeBilling();
    shopPurchases = ShopPurchases(billing: play);
    groupPlacesPack = GroupPlacesPack(billing: play);
  });

  tearDown(() async {
    await gameSettings.setAdsRemoved(false);
    await gameSettings.setCosmetics(null);
    shopPurchases = ShopPurchases();
    groupPlacesPack = GroupPlacesPack();
  });

  /// Start aplikacji i wejście na ekran grupy.
  Future<void> ready() async {
    groupPlacesPack.start(() => server);
    await groupPlacesPack.refresh();
  }

  /// Restart aplikacji: zostaje tylko to, co zapisane na telefonie, i zakupy na koncie Google Play.
  Future<void> restart() async {
    groupPlacesPack.dispose();
    await gameSettings.load();
    groupPlacesPack = GroupPlacesPack(billing: play)..start(() => server);
    await pumpEventQueue();
  }

  Future<void> pay(String groupId, String token) async {
    await groupPlacesPack.buyFor(groupId);
    play.onAccount = [places(token)];
    play.send(play.onAccount.single);
    await pumpEventQueue();
  }

  group('zakup', () {
    test('zużywa zakup dopiero po zgodzie serwera, potem można kupić następny', () async {
      await ready();
      expect([groupPlacesPack.state, groupPlacesPack.price], [StoreState.ready, '4,99 zł']);
      server.claiming = Completer();
      await pay('g1', 't1');
      expect([server.claims, play.consumed, groupPlacesPack.state], [['g1:t1'], isEmpty, StoreState.busy]);
      server.claiming!.complete();
      await pumpEventQueue();
      expect([play.consumed, play.completed, groupPlacesPack.state], [['t1'], isEmpty, StoreState.ready]);
      expect([groupPlacesPack.added, gameSettings.placesGroup], [1, null]);
      await pay('g2', 't2');
      expect([server.claims.last, play.consumed], ['g2:t2', ['t1', 't2']]);
    });

    test('grupa jest zapisana, zanim otworzy się okno; anulowanie ją zapomina', () async {
      await ready();
      await groupPlacesPack.buyFor('g1');
      expect((await SharedPreferences.getInstance()).getString('group_places_for'), 'g1');
      play.send(nameless(PurchaseStatus.canceled));
      await pumpEventQueue();
      expect([groupPlacesPack.state, groupPlacesPack.message, gameSettings.placesGroup], [StoreState.ready, null, null]);
    });

    test('czekająca płatność: bez miejsc i bez zużycia; po zapłacie trafiają do wybranej grupy', () async {
      await ready();
      await groupPlacesPack.buyFor('g1');
      play.send(places('t1', status: PurchaseStatus.pending));
      expect([groupPlacesPack.state, server.claims], [StoreState.pending, isEmpty]);
      server.refuse = PurchaseError.pending;
      play.onAccount = [places('t1', status: PurchaseStatus.restored)];
      await restart();
      expect([groupPlacesPack.state, play.consumed], [StoreState.pending, isEmpty]);
      server.refuse = null;
      play.send(places('t1'));
      await pumpEventQueue();
      expect([server.claims.last, play.consumed], ['g1:t1', ['t1']]);
    });

    test('okno się nie otworzyło albo sklep zgłosił błąd: można spróbować znowu', () async {
      await ready();
      play.opens = false;
      await groupPlacesPack.buyFor('g1');
      await pumpEventQueue();
      expect([groupPlacesPack.state, groupPlacesPack.message, gameSettings.placesGroup],
          [StoreState.ready, contains('did not go through'), null]);
      play.opens = true;
      await groupPlacesPack.buyFor('g1');
      play.send(nameless(PurchaseStatus.error));
      await pumpEventQueue();
      expect([groupPlacesPack.state, groupPlacesPack.message], [StoreState.ready, contains('did not go through')]);
    });

    test('sklep odmawia, bo poprzedni zakup nie jest zużyty: gra go dokańcza zamiast brać pieniądze drugi raz', () async {
      await ready();
      play
        ..opens = false
        ..onAccount = [places('stary', status: PurchaseStatus.restored)];
      await groupPlacesPack.buyFor('g1');
      await pumpEventQueue();
      expect([server.claims, play.consumed, groupPlacesPack.state], [['g1:stary'], ['stary'], StoreState.ready]);
    });
  });

  group('zerwany zakup', () {
    test('bez odpowiedzi serwera nie jest zużyty, a restart dokańcza go dla tej samej grupy', () async {
      await ready();
      server.fail = true;
      await pay('g1', 't1');
      expect([play.consumed, groupPlacesPack.state, groupPlacesPack.message],
          [isEmpty, StoreState.owned, contains('Try again')]);
      server.fail = false;
      await restart();
      expect([server.claims, play.consumed, groupPlacesPack.state], [['g1:t1', 'g1:t1'], ['t1'], StoreState.ready]);
    });

    test('nieudane zużycie ponawia się dla tej samej grupy, a serwer niczego nie dodaje drugi raz', () async {
      await ready();
      play.consumes = false;
      await pay('g1', 't1');
      expect([groupPlacesPack.added, gameSettings.placesGroup], [1, 'g1']);
      play.consumes = true;
      server.refuse = PurchaseError.used; // gracz zdążył wyjść z grupy
      await restart();
      expect([play.consumed, groupPlacesPack.state, gameSettings.placesGroup], [['t1'], StoreState.ready, null]);
      expect(groupPlacesPack.added, 0);
    });

    test('bez zapamiętanej grupy start nie rusza sklepu, a zakup sam się nie przypisuje', () async {
      play.onAccount = [places('t1', status: PurchaseStatus.restored)];
      await restart();
      expect([play.calls, server.claims], [0, isEmpty]);
      await groupPlacesPack.refresh();
      expect([groupPlacesPack.state, server.claims, play.consumed], [StoreState.owned, isEmpty, isEmpty]);
      await groupPlacesPack.useFor('g2');
      expect([server.claims, play.consumed, groupPlacesPack.state], [['g2:t1'], ['t1'], StoreState.ready]);
    });

    for (final error in [PurchaseError.notFound, PurchaseError.limit]) {
      test('odmowa ${error.name}: zakup nie jest zużyty i działa w innej grupie bez drugiej płatności', () async {
        await ready();
        server.refuse = error;
        await pay('g1', 't1');
        expect([play.consumed, play.completed, groupPlacesPack.state], [isEmpty, isEmpty, StoreState.owned]);
        expect([groupPlacesPack.message, gameSettings.placesGroup], [isNotNull, null]);
        server.refuse = null;
        await restart();
        expect(server.claims, ['g1:t1'], reason: 'bez decyzji gracza nic się nie dzieje');
        await groupPlacesPack.refresh();
        await groupPlacesPack.useFor('g2');
        expect([server.claims.last, play.consumed, play.bought], ['g2:t1', ['t1'], 1]);
      });
    }

    test('Google nie potwierdza zakupu: gracz wie, że następny kupi dopiero po zwrocie', () async {
      await ready();
      server.refuse = PurchaseError.invalid;
      await pay('g1', 't1');
      expect(groupPlacesPack.message, contains('buy more after Google refunds it, within 3 days'));
    });

    for (final error in [PurchaseError.refunded, PurchaseError.invalid]) {
      test('odmowa ${error.name}: bez zużycia, z powodem', () async {
        await ready();
        server.refuse = error;
        await pay('g1', 't1');
        expect([play.consumed, groupPlacesPack.state, groupPlacesPack.message], [isEmpty, StoreState.ready, isNotNull]);
      });
    }

    test('po zmianie profilu spóźniona odpowiedź nie zużywa zakupu, a zapamiętana grupa znika', () async {
      await ready();
      server.claiming = Completer();
      await pay('g1', 't1');
      groupPlacesPack.profileChanged();
      server.claiming!.complete();
      await pumpEventQueue();
      expect([play.consumed, groupPlacesPack.state, gameSettings.placesGroup], [isEmpty, StoreState.owned, null]);
    });

    test('dwa sprawdzenia naraz zgłaszają zakup raz', () async {
      await ready();
      server.claiming = Completer();
      await pay('g1', 't1');
      await groupPlacesPack.refresh();
      expect(server.claims, ['g1:t1']);
      server.claiming!.complete();
      await pumpEventQueue();
      expect([play.consumed, groupPlacesPack.added], [['t1'], 1]);
    });
  });

  group('dwa produkty w jednym strumieniu', () {
    setUp(() async {
      shopPurchases.start(() => server);
      await ready();
    });

    test('zakup miejsc nie rusza „Remove ads”', () async {
      await groupPlacesPack.buyFor('g1');
      for (final p in [
        places('t1', status: PurchaseStatus.pending),
        nameless(PurchaseStatus.error),
        nameless(PurchaseStatus.canceled),
        places('t1'),
      ]) {
        play.send(p);
        await pumpEventQueue();
        expect([removeAds.state, removeAds.message, gameSettings.adsRemoved], [StoreState.ready, null, false]);
      }
      expect(play.completed, isEmpty);
    });

    test('„Remove ads” nie rusza zakupu miejsc', () async {
      await removeAds.buy();
      for (final p in [
        purchase('a1', status: PurchaseStatus.pending),
        nameless(PurchaseStatus.error),
        nameless(PurchaseStatus.canceled),
        purchase('a1'),
      ]) {
        play.send(p);
        await pumpEventQueue();
        expect([groupPlacesPack.state, groupPlacesPack.message], [StoreState.ready, null]);
      }
      expect([server.claims, play.consumed, play.completed, removeAds.state], [['a1'], isEmpty, ['a1'], StoreState.owned]);
    });

    test('niedokończone zakupy obu produktów: każdy dokańcza swój', () async {
      await gameSettings.setPlacesGroup('g1');
      play.onAccount = [purchase('a1', status: PurchaseStatus.restored), places('t1', status: PurchaseStatus.restored)];
      await shopPurchases.refresh();
      expect([server.claims, play.completed, play.consumed], [['a1'], ['a1'], isEmpty]);
      await groupPlacesPack.refresh();
      expect([server.claims.last, play.completed, play.consumed], ['g1:t1', ['a1'], ['t1']]);
    });
  });

  group('ekran grupy', () {
    Future<void> open(WidgetTester tester, FakeGroups source, {Size size = const Size(400, 1300)}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      groupPlacesPack.start(() => server);
      await tester.pumpWidget(MaterialApp(
          theme: gameThemeData(gameSettings.cosmetics.theme),
          home: GroupScreen(source: source, friends: FakeFriends(), id: 'g1', match: (id, mode) => const SizedBox())));
      await tester.pumpAndSettle();
    }

    Future<void> tapButton(WidgetTester tester, String label) async {
      final button = find.widgetWithText(InkButton, label);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    testWidgets('kartka przed zakupem mówi, do kogo należą miejsca; po zakupie widać nowy limit', (tester) async {
      final source = FakeGroups(details: groups.group(owner: 'ala'));
      await open(tester, source);
      await tapButton(tester, '+6 places · 4,99 zł');
      final terms = tester.widget<Text>(find.textContaining('belong to the group')).data!;
      for (final part in ['Klasa 3B', '6 more places for good', '4,99 zł', 'stay if you leave', 'gone if the group is deleted']) {
        expect(terms, contains(part));
      }
      await tapButton(tester, 'Cancel');
      expect(play.bought, 0);
      await tapButton(tester, '+6 places · 4,99 zł');
      await tapButton(tester, 'Buy');
      expect([play.bought, gameSettings.placesGroup], [1, 'g1']);
      expect(find.text('Waiting for Google Play…'), findsOneWidget);
      source.details = groups.group(owner: 'ala', limit: 16);
      play.send(places('t1'));
      await tester.pumpAndSettle();
      expect(server.claims, ['g1:t1']);
      expect(find.text('Players 3/16'), findsOneWidget);
    });

    testWidgets('nieużyty zakup: przycisk dodania zamiast kupowania', (tester) async {
      play.onAccount = [places('t1', status: PurchaseStatus.restored)];
      await open(tester, FakeGroups());
      expect(find.textContaining('+6 places'), findsNothing);
      expect(find.textContaining('after 3 days'), findsOneWidget);
      await tapButton(tester, 'Add 6 places here');
      expect(server.claims, isEmpty);
      await tapButton(tester, 'Add');
      expect([server.claims, play.consumed], [['g1:t1'], ['t1']]);
      expect(find.textContaining('+6 places'), findsOneWidget);
    });

    testWidgets('przy 100 miejscach nie ma przycisku, przy 94 jeszcze jest', (tester) async {
      await open(tester, FakeGroups(details: groups.group(limit: 94)));
      expect(find.textContaining('+6 places'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await open(tester, FakeGroups(details: groups.group(limit: 100)));
      expect(find.text('Players 3/100'), findsOneWidget);
      expect(find.textContaining('places'), findsNothing);
    });

    testWidgets('każdy stan ma swój tekst', (tester) async {
      server.available = false;
      await open(tester, FakeGroups());
      expect(find.text('More places: coming soon'), findsOneWidget);
      expect(play.calls, 0);
      server
        ..available = true
        ..fail = true;
      await groupPlacesPack.refresh();
      await tester.pump();
      expect(find.textContaining('No connection'), findsOneWidget);
      server.fail = false;
      await groupPlacesPack.refresh();
      play.send(places('t1', status: PurchaseStatus.pending));
      await tester.pump();
      expect(find.textContaining('Payment pending'), findsOneWidget);
    });

    for (final theme in GameTheme.values) {
      testWidgets('mieści się w motywie ${theme.name} na małym ekranie przy dużym tekście', (tester) async {
        await gameSettings.setCosmetics(Cosmetics(theme: theme));
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await open(tester, FakeGroups(details: groups.group(name: 'W' * 20)), size: const Size(320, 640));
        final button = find.widgetWithText(InkButton, '+6 places · 4,99 zł');
        await tester.scrollUntilVisible(button, 100);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.widgetWithText(InkButton, 'Buy'), findsOneWidget);
      });
    }

    testWidgets('100 graczy: lista się przewija bez błędów', (tester) async {
      final all = ['me', for (var i = 1; i < 100; i++) 'g$i'];
      await open(tester, FakeGroups(details: groups.group(limit: 100, members: all)), size: const Size(360, 640));
      await tester.scrollUntilVisible(find.text('Leave group'), 600);
      expect(find.text('Nick_g99'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('sieć', () {
    test('zgłoszenie wysyła tylko produkt, token i grupę; odmowa ma powód', () async {
      final api = _Api();
      await NakamaPurchases(api).claimGroupPlaces('t1', 'g1');
      expect(api.sent, {'product': 'group_places_6', 'token': 't1', 'groupId': 'g1'});
      await expectLater(NakamaPurchases(FakeApi({'error': 'used'})).claimGroupPlaces('t1', 'g1'),
          throwsA(isA<PurchaseRefused>().having((e) => e.error, 'error', PurchaseError.used)));
    });
  });
}

class _Api extends FakeApi {
  _Api() : super(const {'limit': 16});

  Map<String, dynamic>? sent;

  @override
  Future<Map<String, dynamic>> rpc(String id, [Map<String, dynamic> payload = const {}]) {
    sent = payload;
    return super.rpc(id, payload);
  }
}
