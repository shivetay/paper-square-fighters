// Wyzwanie przez link (ADR 0029): ekran pokoju, menu, linki i rewanż.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/crash/crash_place.dart';
import 'package:paper_square_fighters/feedback/settings.dart';
import 'package:paper_square_fighters/main.dart';
import 'package:paper_square_fighters/menu_gate.dart';
import 'package:paper_square_fighters/menu_screen.dart';
import 'package:paper_square_fighters/net/account.dart';
import 'package:paper_square_fighters/net/codes.dart';
import 'package:paper_square_fighters/net/energy.dart';
import 'package:paper_square_fighters/net/groups.dart';
import 'package:paper_square_fighters/net/nakama_service.dart';
import 'package:paper_square_fighters/net/ranking.dart';
import 'package:paper_square_fighters/net/rooms.dart';
import 'package:paper_square_fighters/online_screen.dart';
import 'package:paper_square_fighters/room_links.dart';
import 'package:paper_square_fighters/room_screen.dart';
import 'package:paper_square_fighters/ui/match_hud.dart';
import 'package:paper_square_fighters/ui/notebook.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_cosmetics.dart';
import 'fake_friends.dart';
import 'fake_purchases.dart';
import 'fake_rooms.dart';
import 'reconnect_test.dart' show FakeNet;

/// Serwer, który zapamiętuje, do jakiego meczu wszedł gracz, i może odmówić.
class _RoomNet extends FakeNet {
  _RoomNet({this.refuse});

  final Object? refuse;
  final joined = <String>[];

  @override
  Future<void> joinExisting(String id) async {
    joined.add(id);
    if (refuse case final e?) throw e;
  }
}

void _phone(WidgetTester tester, [Size size = const Size(375, 812), double scale = 1]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _lifecycle(WidgetTester tester, List<AppLifecycleState> states) async {
  for (final s in states) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
  await tester.pump();
}

const _toBackground = [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused];
const _toFront = [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed];

void main() {
  setUpAll(gameSettings.skipTutorial);
  setUpAll(() => (FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'))).load());
  setUp(() => roomLinks.take());

  late FakeRooms rooms;
  late List<String> matches;
  late List<String> shared;

  /// Ekran pokoju otwarty z menu. Mecz to napis „match”; zamyka go [endMatch].
  Future<void> openRoom(WidgetTester tester, {String? link, Size size = const Size(375, 812), double scale = 1}) async {
    _phone(tester, size, scale);
    matches = [];
    shared = [];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) => TextButton(
        onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => RoomScreen(
              source: rooms,
              code: link,
              share: (text) async => shared.add(text),
              match: (id, mode) {
                matches.add('$id ${mode.name}');
                return const Scaffold(body: Text('match'));
              },
              botMatch: (mode) => Scaffold(body: Text('bot ${mode.name}')),
            ))),
        child: const Text('menu'))))));
    await tester.tap(find.text('menu'));
    await tester.pumpAndSettle();
  }

  Future<void> endMatch(WidgetTester tester, AfterMatch? choice) async {
    tester.state<NavigatorState>(find.byType(Navigator)).pop(choice);
    await tester.pumpAndSettle();
  }

  group('kod i link', () {
    test('kod wpisany ręcznie: wielkość liter, spacje i myślnik bez znaczenia', () {
      expect(parseCode(' k7qx-2mpa '), code);
      for (final bad in ['', 'K7QX', 'K7QX2MP0', 'K7QX2MPAA', 'K7QX2MPI']) {
        expect(parseCode(bad), isNull, reason: bad);
      }
    });

    test('link: tylko własna domena i ścieżka /c/<kod>', () {
      for (final ok in ['https://paperfighters.com/c/$code', 'https://paperfighters.com/c/k7qx-2mpa/', '/c/$code', '/c/$code?utm=x']) {
        expect(roomCodeFromLink(Uri.parse(ok)), code, reason: ok);
      }
      for (final bad in [
        '/', '', '/c/', '/c/zly', '/c/$code/x', '/x/$code', 'https://evil.com/c/$code', 'http://paperfighters.com/c/$code',
        'https://paperfighters.com.evil.com/c/$code', '/c/%FF', '/c/..%2F..',
      ]) {
        expect(roomCodeFromLink(Uri.parse(bad)), isNull, reason: bad);
      }
    });

    test('wiadomość', () {
      expect(roomMessage(code), 'Think you can beat me? 40 seconds, one tap: https://paperfighters.com/c/$code');
    });

    test('odpowiedzi serwera', () async {
      Map<String, dynamic> reply = {'error': 'not_found'};
      final source = NakamaRooms(_Api(() => reply));
      Matcher refused(RoomError e) => throwsA(isA<RoomRefused>().having((r) => r.error, 'error', e));
      await expectLater(source.enter(code), refused(RoomError.notFound));
      reply = {'state': 'taken'};
      await expectLater(source.enter(code), refused(RoomError.taken));
      reply = {'error': 'limit'};
      await expectLater(source.create(GameMode.combo), refused(RoomError.limit));
      reply = {'state': 'match', 'host': false, 'mode': 'combo', 'expiresInMs': 1000, 'nick': 'Ola', 'matchId': 'm1'};
      final s = await source.enter(code);
      expect((s.host, s.mode, s.expiresIn, s.nick, s.matchId), (false, GameMode.combo, const Duration(seconds: 1), 'Ola', 'm1'));
      reply = {'room': null};
      expect(await source.load(), isNull);
      reply = {'room': {'code': code, 'mode': 'frenzy', 'expiresInMs': 5000, 'waiting': 'Ola'}};
      expect((await source.load())!.waiting, 'Ola');
    });
  });

  group('ekran pokoju', () {
    testWidgets('autor: wybór trybu, wysłanie linku, kod na ekranie i odpytywanie co 2 s', (tester) async {
      rooms = FakeRooms();
      await openRoom(tester);
      expect(rooms.calls, ['load']);
      await tester.tap(find.text('Combo'));
      await tester.tap(find.text('Send link'));
      await tester.pumpAndSettle();
      expect(rooms.calls[1], 'create:combo');
      expect(shared, [roomMessage(code)]);
      expect(find.text('K7QX-2MPA'), findsOneWidget);
      expect(find.text('Waiting for your friend…'), findsOneWidget);
      rooms.calls.clear();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(rooms.calls, ['enter:$code', 'enter:$code']);
    });

    testWidgets('aktywny pokój: ponowne wysłanie tego samego linku albo nowy', (tester) async {
      rooms = FakeRooms(own: room(), room: state(host: true, nick: null));
      await openRoom(tester);
      expect(find.text('K7QX-2MPA'), findsOneWidget);
      await tester.tap(find.text('Send link'));
      await tester.pump();
      expect(shared, hasLength(1));
      expect(rooms.calls.where((c) => c.startsWith('create')), isEmpty);
      expect(find.text('Have a code?'), findsOneWidget, reason: 'z własnym pokojem też można wejść do cudzego');
      await tester.tap(find.text('New link'));
      await tester.pump();
      expect(find.text('Your old link will stop working.'), findsOneWidget);
      await tester.tap(find.text('Send link'));
      await tester.pump();
      expect(rooms.calls, contains('create:moment'));
    });

    testWidgets('mecz rusza sam, „Rematch” wraca do pokoju z done, a Menu wychodzi', (tester) async {
      rooms = FakeRooms(room: state(matchId: 'm1'));
      rooms.answer = (done) => state(matchId: done == 'm1' ? null : 'm1');
      await openRoom(tester, link: code);
      expect(matches, ['m1 moment']);
      await tester.pump(const Duration(seconds: 6));
      expect(rooms.calls, ['enter:$code'], reason: 'w meczu ekran nie pyta');
      await endMatch(tester, AfterMatch.next);
      expect(rooms.calls.last, 'enter:$code:m1');
      expect(find.text('Waiting for Ola…'), findsOneWidget);
      rooms.answer = (done) => state(matchId: 'm2');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(matches.last, 'm2 moment');
      await endMatch(tester, AfterMatch.menu);
      expect(find.text('menu'), findsOneWidget);
    });

    testWidgets('wyjście z meczu bez wyboru nie zgłasza rewanżu', (tester) async {
      rooms = FakeRooms(room: state(matchId: 'm1'));
      await openRoom(tester, link: code);
      await endMatch(tester, null);
      expect(find.text('menu'), findsOneWidget);
      expect(rooms.calls, ['enter:$code']);
    });

    testWidgets('brak sieci przy wejściu do meczu: ten sam mecz bez done', (tester) async {
      rooms = FakeRooms(room: state(matchId: 'm1'));
      await openRoom(tester, link: code);
      await endMatch(tester, AfterMatch.retry);
      expect(rooms.calls.last, 'enter:$code');
      expect(matches.last, 'm1 moment');
      await endMatch(tester, AfterMatch.menu);
    });

    testWidgets('gość czeka i może zagrać z botem; w tym czasie nie ma go w pokoju', (tester) async {
      rooms = FakeRooms(room: state(mode: GameMode.frenzy));
      await openRoom(tester, link: code);
      expect(find.text('Waiting for Ola…'), findsOneWidget);
      await tester.tap(find.text('Play vs bot'));
      await tester.pumpAndSettle();
      expect(find.text('bot frenzy'), findsOneWidget);
      final before = rooms.calls.length;
      await tester.pump(const Duration(seconds: 6));
      expect(rooms.calls, hasLength(before));
      await endMatch(tester, null);
      expect(rooms.calls, hasLength(before + 1));
    });

    testWidgets('w tle nie pyta, po powrocie od razu', (tester) async {
      rooms = FakeRooms();
      await openRoom(tester, link: code);
      await _lifecycle(tester, _toBackground);
      final before = rooms.calls.length;
      await tester.pump(const Duration(seconds: 10));
      expect(rooms.calls, hasLength(before));
      await _lifecycle(tester, _toFront);
      expect(rooms.calls, hasLength(before + 1));
    });

    testWidgets('zajęty i nieważny pokój: powód i własne wyzwanie', (tester) async {
      for (final (error, text) in [(RoomError.taken, 'is taken'), (RoomError.notFound, 'no longer works')]) {
        rooms = FakeRooms();
        rooms.answer = (_) => throw RoomRefused(error);
        await openRoom(tester, link: code);
        await tester.pump(const Duration(seconds: 2));
        await tester.pump();
        expect(find.textContaining(text), findsOneWidget);
        expect(find.text('Send link'), findsOneWidget);
        expect(rooms.calls.where((c) => c.startsWith('enter')), hasLength(1), reason: 'nie pyta o nieważny kod');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('brak sieci: napis i dalsze próby', (tester) async {
      rooms = FakeRooms()..fail = Exception('sieć');
      await openRoom(tester, link: code);
      expect(find.textContaining('No connection'), findsOneWidget);
      rooms.fail = null;
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.textContaining('No connection'), findsNothing);
      expect(find.text('Waiting for Ola…'), findsOneWidget);
    });

    testWidgets('limit nowych linków', (tester) async {
      rooms = FakeRooms();
      await openRoom(tester);
      rooms.fail = const RoomRefused(RoomError.limit);
      await tester.tap(find.text('Send link'));
      await tester.pump();
      expect(find.text('Too many new links. Try again in an hour.'), findsOneWidget);
      expect(shared, isEmpty);
    });

    testWidgets('kod wpisany ręcznie: zły zostaje w okienku, dobry wchodzi do pokoju', (tester) async {
      rooms = FakeRooms();
      await openRoom(tester);
      await tester.tap(find.text('Have a code?'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'abc');
      await tester.tap(find.text('Enter'));
      await tester.pumpAndSettle();
      expect(find.textContaining('A code has 8 letters'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'k7qx-2mpa');
      await tester.tap(find.text('Enter'));
      await tester.pumpAndSettle();
      expect(rooms.calls.last, 'enter:$code');
    });

    testWidgets('nowy gracz czyta karteczki, zanim pokój zobaczy go jako obecnego', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await gameSettings.load();
      addTearDown(gameSettings.skipTutorial);
      rooms = FakeRooms(room: state(mode: GameMode.frenzy));
      await openRoom(tester, link: code);
      await tester.pump(const Duration(seconds: 4));
      expect(rooms.calls, ['look:$code']);
      await tester.tap(find.text('Let’s go'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      expect(rooms.calls[1], 'enter:$code');
    });

    for (final size in [const Size(320, 568), const Size(812, 375)]) {
      testWidgets('mały ekran $size i duży tekst bez przepełnień', (tester) async {
        for (final (source, link) in [
          (FakeRooms(), null),
          (FakeRooms(own: room(), room: state(host: true, nick: 'W' * 16)), null),
          (FakeRooms(room: state(nick: 'W' * 16)), code),
        ]) {
          rooms = source;
          await openRoom(tester, link: link, size: size, scale: 2);
          expect(tester.takeException(), isNull);
          for (final b in find.byType(InkButton).evaluate()) {
            expect(b.size!.height, greaterThanOrEqualTo(48));
          }
          await tester.pumpWidget(const SizedBox());
        }
      });
    }
  });

  group('mecz z pokoju', () {
    Future<(_RoomNet, List<AfterMatch?>)> openMatch(WidgetTester tester, {Object? refuse}) async {
      _phone(tester);
      final net = _RoomNet(refuse: refuse);
      final results = <AfterMatch?>[];
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('menu'))));
      unawaited(tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(MaterialPageRoute<AfterMatch>(builder: (_) => OnlineScreen(host: '127.0.0.1', roomMatch: 'm1', net: net)))
          .then(results.add));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      return (net, results);
    }

    Future<void> run(WidgetTester tester) async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('wchodzi do podanego meczu, a po wyniku proponuje rewanż', (tester) async {
      final (net, results) = await openMatch(tester);
      expect(net.joined, ['m1']);
      net.send(Op.result, {'winner': 'me', 'reason': 'cells'});
      await run(tester);
      expect(find.text('Next match'), findsNothing);
      await tester.tap(find.text('Rematch'));
      await run(tester);
      expect(results, [AfterMatch.next]);
    });

    testWidgets('mecz przepadł albo serwer odmówił: powrót do pokoju', (tester) async {
      final (net, results) = await openMatch(tester);
      net.send(Op.phase, {'phase': 'dropped', 'requeue': <String>[]});
      await run(tester);
      expect(results, [AfterMatch.next]);
      final (_, refused) = await openMatch(tester, refuse: const JoinRefused());
      await run(tester);
      expect(refused, [AfterMatch.next]);
    });

    testWidgets('brak sieci: kartka i ponowna próba z pokoju', (tester) async {
      final (_, results) = await openMatch(tester, refuse: Exception('sieć'));
      expect(find.text('No connection'), findsOneWidget);
      await tester.tap(find.byType(InkButton).last);
      await run(tester);
      expect(results, [AfterMatch.retry]);
    });
  });

  group('menu i linki', () {
    final link = Uri.parse('https://paperfighters.com/c/$code');

    Future<void> openMenu(WidgetTester tester) async {
      _phone(tester);
      final api = NakamaApi('', () async => '');
      await tester.pumpWidget(MaterialApp(
        navigatorObservers: [menuGate],
        home: MenuScreen(
            sources: (_) => (
                  NakamaRanking(api),
                  NakamaProfile(api),
                  NakamaGroups(api),
                  NakamaEnergy(api),
                  FakeCosmetics(fail: true),
                  FakeFriends(),
                  FakePurchases(available: false),
                  rooms,
                )),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> leave(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 11));
    }

    testWidgets('menu pokazuje czekającego i pyta co 5 s tylko przy aktywnym pokoju', (tester) async {
      rooms = FakeRooms();
      await openMenu(tester);
      expect(find.text('Challenge a friend'), findsOneWidget);
      await tester.pump(const Duration(seconds: 20));
      expect(rooms.calls, ['load']);

      rooms.own = room();
      await _lifecycle(tester, _toBackground);
      await _lifecycle(tester, _toFront);
      expect(rooms.calls, hasLength(2));
      rooms.own = room(waiting: 'Ola');
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(find.text('Challenge · Ola is waiting'), findsOneWidget);
      expect(rooms.calls, everyElement('load'), reason: 'menu nie zgłasza obecności');

      await _lifecycle(tester, _toBackground);
      final before = rooms.calls.length;
      await tester.pump(const Duration(seconds: 20));
      expect(rooms.calls, hasLength(before));
      await _lifecycle(tester, _toFront);
      await leave(tester);
    });

    testWidgets('link przy działającej grze zamyka inne ekrany i otwiera pokój', (tester) async {
      rooms = FakeRooms();
      await openMenu(tester);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(await roomLinks.didPushRouteInformation(RouteInformation(uri: link)), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(RoomScreen), findsOneWidget);
      expect(rooms.calls, contains('enter:$code'));
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Quick match'), findsOneWidget);
      await leave(tester);
    });

    testWidgets('link w trakcie meczu czeka do jego końca', (tester) async {
      rooms = FakeRooms();
      await openMenu(tester);
      unawaited(menuGate.navigator!.push(MaterialPageRoute<void>(
          settings: const CrashPlace(CrashScreen.online, GameMode.moment), builder: (_) => const Scaffold(body: Text('match')))));
      await tester.pumpAndSettle();
      roomLinks.open(link);
      await tester.pumpAndSettle();
      expect(find.text('match'), findsOneWidget);
      menuGate.navigator!.pop();
      await tester.pumpAndSettle();
      expect(find.byType(RoomScreen), findsOneWidget);
      await leave(tester);
    });

    testWidgets('link przerywa szukanie rywala, ale nie rozpoczęty mecz', (tester) async {
      rooms = FakeRooms();
      for (final started in [false, true]) {
        await openMenu(tester);
        final net = FakeNet();
        unawaited(menuGate.navigator!.push(MaterialPageRoute<void>(
            settings: const CrashPlace(CrashScreen.online, GameMode.moment),
            builder: (_) => OnlineScreen(host: '127.0.0.1', net: net))));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        if (started) net.send(Op.phase, {'phase': 'countdown', 'seconds': 3, 'sides': {'me': 1, 'rival': 2}});
        await tester.pump();
        roomLinks.open(link);
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.byType(OnlineScreen), started ? findsOneWidget : findsNothing);
        expect(find.byType(RoomScreen), started ? findsNothing : findsOneWidget);
        roomLinks.take();
        await leave(tester);
      }
    });

    testWidgets('start z linku: jedno menu pod spodem, zły link bez wyjątku', (tester) async {
      addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
      for (final (address, opens) in [('$link', true), ('/c/$code', true), ('/c/zly', false), ('/%zz', false)]) {
        _phone(tester);
        tester.platformDispatcher.defaultRouteNameTestValue = address;
        roomLinks.start();
        await tester.pumpWidget(const PaperSquareFightersApp());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull, reason: address);
        expect(find.byType(RoomScreen), opens ? findsOneWidget : findsNothing, reason: address);
        if (opens) {
          await tester.tap(find.byTooltip('Back'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
        }
        expect(find.byType(MenuScreen), findsOneWidget);
        expect(menuGate.navigator!.canPop(), isFalse, reason: address);
        tester.binding.removeObserver(roomLinks);
        await leave(tester);
      }
    });
  });
}

class _Api implements NakamaApi {
  _Api(this.reply);

  final Map<String, dynamic> Function() reply;

  @override
  Future<Map<String, dynamic>> rpc(String id, [Map<String, dynamic> payload = const {}]) async => reply();

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
