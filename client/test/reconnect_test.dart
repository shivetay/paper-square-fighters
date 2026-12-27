// Powrót do meczu na ekranie (ADR 0031): napisy, odtworzenie stanu ze SNAPSHOT i kartka po nieudanym powrocie.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/feedback/settings.dart';
import 'package:paper_square_fighters/game/board.dart';
import 'package:paper_square_fighters/net/nakama_service.dart';
import 'package:paper_square_fighters/online_screen.dart';
import 'package:paper_square_fighters/ui/board_view.dart';
import 'package:paper_square_fighters/ui/countdown.dart';
import 'package:paper_square_fighters/ui/match_hud.dart';
import 'package:paper_square_fighters/ui/tap_button.dart';

/// Serwer w teście: ekran dostaje podane wiadomości, a wysłane tapy trafiają na listę.
class FakeNet implements NakamaService {
  final _messages = StreamController<MatchMessage>.broadcast();
  final _links = StreamController<MatchLink>.broadcast();
  final taps = <int>[];
  final batches = <int>[];

  @override
  int clockOffsetMs = 0;
  @override
  String get userId => 'me';
  @override
  int get serverNow => DateTime.now().millisecondsSinceEpoch;
  @override
  Stream<MatchMessage> get messages => _messages.stream;
  @override
  Stream<MatchLink> get links => _links.stream;
  @override
  Future<void> connect() async {}
  @override
  Future<bool> findMatch({GameMode mode = GameMode.moment, Duration wait = Duration.zero}) async => false;
  @override
  Future<void> joinExisting(String id) async {}
  @override
  void tap(int momentId, int localMs) => taps.add(momentId);
  @override
  void frenzyTaps(int n) => batches.add(n);
  @override
  Future<void> leave() async {}
  @override
  Future<void> close() async {}
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);

  void send(int op, Map<String, dynamic> body) => _messages.add(MatchMessage(op, body));
  void link(MatchLink l) => _links.add(l);
}

const _sides = {
  'sides': {'me': 2, 'rival': 1},
  'avatars': {'me': 0, 'rival': 1},
  'pens': {'me': 'hatch', 'rival': 'hatch'},
};

/// Stan po powrocie w połowie walki: gracz (B, góra) ma dwa górne rzędy, rywal dolny.
Map<String, dynamic> _snapshot({GameMode mode = GameMode.moment, Map<String, dynamic>? moment, bool rivalAway = false, Map<String, int>? combo}) {
  final (w, h) = mode == GameMode.combo ? (19, 26) : (13, 18);
  return {
    'phase': 'fight',
    'seconds': 30,
    'leftMs': 12000,
    ..._sides,
    'cells': '2' * (2 * w) + '0' * (w * (h - 3)) + '1' * w,
    'scores': [w, 2 * w],
    'moment': moment,
    'rivalAway': rivalAway,
    if (combo != null) 'combo': combo,
  };
}

Map<String, dynamic> _moment({required bool tapped}) {
  final now = DateTime.now().millisecondsSinceEpoch;
  return {'id': 4, 'startAt': now - 300, 'perfectAt': now + 900, 'durationMs': 1200, 'power': 1, 'tapped': tapped};
}

void main() {
  setUpAll(gameSettings.skipTutorial);
  setUpAll(() async {
    final font = FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'));
    await font.load();
  });

  late FakeNet net;

  /// Ekran w trakcie walki, otwarty z menu, żeby było dokąd wrócić.
  Future<void> openFight(WidgetTester tester, {GameMode mode = GameMode.moment, String? tournamentMatch}) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    net = FakeNet();
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('menu'))));
    tester.state<NavigatorState>(find.byType(Navigator)).push(MaterialPageRoute<void>(
        builder: (_) => OnlineScreen(host: '127.0.0.1', mode: mode, tournamentMatch: tournamentMatch, net: net)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    net.send(Op.phase, {'phase': 'fight', 'seconds': 30, ..._sides});
    await tester.pump();
    await tester.pump();
  }

  /// Zdarzenie dochodzi do ekranu, a ekran się przerysowuje.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  Future<void> tapButton(WidgetTester tester) async =>
      (await tester.startGesture(tester.getCenter(find.byType(DoodleTapButton)))).up();

  Board board(WidgetTester tester) => tester.widget<BoardView>(find.byType(BoardView)).board;
  DoodleTapButton button(WidgetTester tester) => tester.widget<DoodleTapButton>(find.byType(DoodleTapButton));

  testWidgets('przerwa: „Reconnecting…”, TAP nieaktywny, a po powrocie stan z serwera i otwarty Moment', (tester) async {
    await openFight(tester);
    net.send(Op.moment, _moment(tapped: false));
    net.send(Op.stateDelta, {
      'changes': [
        [6, 9, 1],
      ],
      'scores': [2, 1],
    });
    await settle(tester);
    expect(button(tester).active, isTrue);

    net.link(MatchLink.reconnecting);
    await settle(tester);
    expect(find.text('Reconnecting…'), findsOneWidget);
    expect(button(tester).active, isFalse);
    await tapButton(tester);
    expect(net.taps, isEmpty);

    net.send(Op.snapshot, _snapshot(moment: _moment(tapped: false)));
    net.link(MatchLink.online);
    await settle(tester);
    expect(find.text('Reconnecting…'), findsNothing);
    expect(board(tester).cells.join(), '2' * 26 + '0' * (13 * 15) + '1' * 13, reason: 'kratka sprzed przerwy znika');
    expect(find.bySemanticsLabel('Score: you 26, Opponent 13'), findsOneWidget);
    expect(find.text('0:12'), findsOneWidget);
    expect(tester.widget<DoodleCountdown>(find.byType(DoodleCountdown)).sinceStartMs, greaterThan(17000), reason: 'bez napisu START');
    expect(button(tester).active, isTrue);
    await tapButton(tester);
    await tapButton(tester);
    expect(net.taps, [4]);
    await close(tester);
  });

  testWidgets('po powrocie Moment, w którym gracz już tapnął, nie przyjmuje drugiego tapu', (tester) async {
    await openFight(tester);
    net.link(MatchLink.reconnecting);
    net.send(Op.snapshot, _snapshot(moment: _moment(tapped: true)));
    net.link(MatchLink.online);
    await settle(tester);
    expect(button(tester).active, isFalse);
    await tapButton(tester);
    expect(net.taps, isEmpty);
    await close(tester);
  });

  testWidgets('Szał: tapy z przerwy nie idą do serwera, a po powrocie paczki ruszają także bez PHASE fight', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    await openFight(tester, mode: GameMode.frenzy);
    await tapButton(tester);
    net.link(MatchLink.reconnecting);
    await settle(tester);
    await tapButton(tester);
    await tester.pump(const Duration(milliseconds: 200));
    expect(net.batches, isEmpty);
    net.send(Op.snapshot, _snapshot(mode: GameMode.frenzy));
    net.link(MatchLink.online);
    await settle(tester);
    await tapButton(tester);
    await tester.pump(const Duration(milliseconds: 200));
    expect(net.batches, [1]);
    await close(tester);
  });

  testWidgets('Szał: powrót z odliczania prosto do walki uruchamia paczki', (tester) async {
    await openFight(tester, mode: GameMode.frenzy);
    await tester.pumpWidget(const SizedBox());
    net = FakeNet();
    await tester.pumpWidget(MaterialApp(home: OnlineScreen(host: '127.0.0.1', mode: GameMode.frenzy, net: net)));
    await tester.pump();
    net.send(Op.phase, {'phase': 'countdown', 'seconds': 3, ..._sides});
    net.link(MatchLink.reconnecting);
    net.send(Op.snapshot, _snapshot(mode: GameMode.frenzy));
    net.link(MatchLink.online);
    await settle(tester);
    await tapButton(tester);
    await tester.pump(const Duration(milliseconds: 200));
    expect(net.batches, [1]);
    await close(tester);
  });

  testWidgets('Combo: plansza 19×26 i mnożniki z serwera', (tester) async {
    await openFight(tester, mode: GameMode.combo);
    net.link(MatchLink.reconnecting);
    net.send(Op.snapshot, _snapshot(mode: GameMode.combo, combo: {'A': 4, 'B': 2}));
    net.link(MatchLink.online);
    await settle(tester);
    expect(board(tester).cells.join(), '2' * 38 + '0' * (19 * 23) + '1' * 19);
    expect(button(tester).combo, 2);
    expect(tester.widget<MatchTopBar>(find.byType(MatchTopBar)).rivalCombo, 4);
    await close(tester);
  });

  testWidgets('„Opponent lost connection” znika po powrocie rywala; wracający widzi go też ze SNAPSHOT', (tester) async {
    await openFight(tester);
    net.send(Op.rival, {'away': true});
    await settle(tester);
    expect(find.text('Opponent lost connection'), findsOneWidget);
    net.send(Op.rival, {'away': false});
    await settle(tester);
    expect(find.text('Opponent lost connection'), findsNothing);
    net.send(Op.snapshot, _snapshot(rivalAway: true));
    await settle(tester);
    expect(find.text('Opponent lost connection'), findsOneWidget);
    await close(tester);
  });

  testWidgets('nieudany powrót: kartka bez wyniku i menu', (tester) async {
    await openFight(tester);
    net.link(MatchLink.reconnecting);
    net.link(MatchLink.lost);
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Connection lost'), findsOneWidget);
    expect(find.text('The match ended without you.'), findsOneWidget);
    expect(find.text('Defeat'), findsNothing);
    await tester.tap(find.text('OK'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('menu'), findsOneWidget);
    expect(find.byType(OnlineScreen), findsNothing);
  });

  testWidgets('nieudany powrót w turnieju: kartka sama wraca do drabinki', (tester) async {
    await openFight(tester, tournamentMatch: 'm-1');
    net.link(MatchLink.lost);
    await settle(tester);
    expect(find.text('Connection lost'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(OnlineScreen), findsNothing);
    expect(find.text('menu'), findsOneWidget);
  });
}
