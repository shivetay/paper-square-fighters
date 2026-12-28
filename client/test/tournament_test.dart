// Turniej w grupie (ADR 0015): poczekalnia, drabinka, samo wejście do meczu i przerwane turnieje.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/net/groups.dart';
import 'package:paper_square_fighters/net/nakama_service.dart' show GameMode;
import 'package:paper_square_fighters/net/tournament.dart';
import 'package:paper_square_fighters/tournament_screen.dart';

import 'groups_test.dart' show FakeGroups;

const nicks = {'me': 'Nick_me', 'ala': 'Nick_ala', 'olek': 'Nick_olek', 'iga': 'Nick_iga'};

Tournaments all({Tournament? current, Tournament? last}) => Tournaments(current: current, last: last, nicks: nicks);

Tournament cup({
  List<String> players = const ['me', 'ala', 'olek', 'iga'],
  List<List<TournamentPair>> rounds = const [],
  String creator = 'me',
  String? champion,
  GameMode mode = GameMode.frenzy,
}) =>
    Tournament(
        id: 't1',
        mode: mode,
        creator: creator,
        players: players,
        rounds: rounds,
        expiresInMs: 540000,
        champion: champion,
        bonus: champion != null);

class FakeTournaments extends FakeGroups {
  FakeTournaments(this.state);

  Tournaments state;

  @override
  Future<Tournaments> tournament(String id, {TournamentAction? action, GameMode mode = GameMode.moment}) async {
    if (action != null) calls.add('${action.name}:${mode.name}');
    final e = this.fail;
    if (e != null) throw e;
    return state;
  }
}

const semi = [
  TournamentPair(a: 'me', b: 'ala', matchId: 'm-1'),
  TournamentPair(a: 'olek', b: 'iga'),
];

void main() {
  final opened = <String>[];
  final awake = <bool>[]; // przełączenia blokady wygaszania ekranu

  Future<void> open(WidgetTester tester, FakeTournaments source) async {
    opened.clear();
    awake.clear();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 1200);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: TournamentScreen(
        source: source,
        groupId: 'g1',
        initial: source.state,
        keepScreenOn: (on) async => awake.add(on),
        match: (id, mode) {
          if (!opened.contains('$id:${mode.name}')) opened.add('$id:${mode.name}');
          return Builder(
              builder: (context) => TextButton(onPressed: () => Navigator.pop(context), child: const Text('match')));
        },
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> refresh(WidgetTester tester) async {
    await tester.pump(TournamentScreen.refreshEvery);
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) => tester.pumpWidget(const SizedBox());

  Future<void> tapLabel(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets('nowy turniej w wybranym trybie', (tester) async {
    final s = FakeTournaments(all());
    await open(tester, s);
    await tapLabel(tester, 'Frenzy');
    await tapLabel(tester, 'New tournament');
    await tapLabel(tester, 'Combo');
    await tapLabel(tester, 'New tournament');
    expect(s.calls, ['create:frenzy', 'create:combo']);
    await close(tester);
  });

  testWidgets('turniej Combo: nazwa trybu w poczekalni, a mecz otwiera się w trybie Combo', (tester) async {
    final s = FakeTournaments(all(current: cup(mode: GameMode.combo)));
    await open(tester, s);
    expect(find.textContaining('Combo · 4/'), findsOneWidget);
    s.state = all(current: cup(mode: GameMode.combo, rounds: [semi]));
    await refresh(tester);
    expect(opened, ['m-1:combo']);
    await close(tester);
  });

  testWidgets('poczekalnia: Join dla obcego, Start tylko dla zakładającego i od 3 graczy', (tester) async {
    final s = FakeTournaments(all(current: cup(players: ['ala', 'olek'], creator: 'ala')));
    await open(tester, s);
    expect(find.text('Waiting for 1 more.'), findsOneWidget);
    expect(find.text('Start'), findsNothing);
    await tapLabel(tester, 'Join');
    expect(s.calls, ['join:moment']);
    s.state = all(current: cup(players: ['ala', 'olek', 'me'], creator: 'ala'));
    await refresh(tester);
    expect(find.text('Join'), findsNothing);
    expect(find.text('Start'), findsNothing);
    expect(find.text('Nick_ala starts the tournament.'), findsOneWidget);
    s.state = all(current: cup(players: ['me', 'olek', 'iga']));
    await refresh(tester);
    await tapLabel(tester, 'Start');
    expect(s.calls.last, 'start:moment');
    await close(tester);
  });

  testWidgets('turniej ma 10 miejsc także w większej grupie: obcy nie dołączy do pełnego', (tester) async {
    final s = FakeTournaments(all(current: cup(players: [for (var i = 0; i < 9; i++) 'p$i'], creator: 'p0')));
    await open(tester, s);
    expect(find.text('Frenzy · 9/10'), findsOneWidget);
    s.fail = const GroupRefused(GroupError.full); // ktoś zajął ostatnie miejsce chwilę wcześniej
    await tapLabel(tester, 'Join');
    expect(find.text('This tournament is full (10 players).'), findsOneWidget);
    await tapLabel(tester, 'OK');
    s
      ..fail = null
      ..state = all(current: cup(players: [for (var i = 0; i < 10; i++) 'p$i'], creator: 'p0'));
    await refresh(tester);
    expect(find.text('Join'), findsNothing);
    expect(find.text('This tournament is full.'), findsOneWidget);
    await close(tester);
  });

  testWidgets('ekran nie gaśnie tylko graczowi, który czeka albo jeszcze gra', (tester) async {
    final s = FakeTournaments(all(current: cup(creator: 'ala', players: ['ala', 'olek', 'iga'])));
    await open(tester, s);
    expect(awake, isEmpty, reason: 'gracz jeszcze nie dołączył');
    s.state = all(current: cup());
    await refresh(tester);
    expect(awake, [true]);
    const lost = [
      TournamentPair(a: 'me', b: 'ala', winner: 'ala', end: PairEnd.match, score: (1, 2)),
      TournamentPair(a: 'olek', b: 'iga'),
    ];
    s.state = all(current: cup(rounds: [lost]));
    await refresh(tester);
    expect(awake, [true, false], reason: 'odpadł');
    await close(tester);
    expect(awake, [true, false]);
    await open(tester, FakeTournaments(all(current: cup())));
    await close(tester);
    expect(awake, [true, false], reason: 'wyjście z ekranu zwalnia blokadę');
  });

  testWidgets('do swojego meczu wchodzi samo raz, po wyjściu zostaje przycisk', (tester) async {
    final s = FakeTournaments(all(current: cup()));
    await open(tester, s);
    s.state = all(current: cup(rounds: [semi]));
    await refresh(tester);
    expect(opened, ['m-1:frenzy']);
    await tester.tap(find.text('match'));
    await tester.pumpAndSettle();
    await refresh(tester);
    expect(find.text('match'), findsNothing, reason: 'nie wchodzi drugi raz samo');
    await tapLabel(tester, 'Enter match');
    expect(find.text('match'), findsOneWidget);
    await close(tester);
  });

  testWidgets('drabinka: wyniki, wolny los, nieobecny i zwycięzca', (tester) async {
    final s = FakeTournaments(all(
      last: cup(champion: 'ala', rounds: [
        const [
          TournamentPair(a: 'me', b: 'ala', winner: 'ala', end: PairEnd.match, score: (40, 61)),
          TournamentPair(a: 'olek', b: 'gone-3', winner: 'olek', end: PairEnd.noShow),
          TournamentPair(a: 'iga', winner: 'iga', end: PairEnd.bye),
        ],
        const [TournamentPair(a: 'ala', b: 'olek', winner: 'ala', end: PairEnd.lots, score: (50, 50))],
      ]),
    ));
    await open(tester, s);
    expect(find.text('Nick_ala won! +3 pts'), findsOneWidget);
    expect(find.bySemanticsLabel('Nick_me against Nick_ala, Nick_ala won, 40 : 61'), findsOneWidget);
    expect(find.bySemanticsLabel('Nick_olek against Former player, Nick_olek won, the opponent did not come'),
        findsOneWidget);
expect(find.bySemanticsLabel('Nick_ala against Nick_olek, Nick_ala won, 50 : 50, decided by lot'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('straight to')), findsNothing, reason: 'wolny los od razu w drugiej rundzie');
    expect(find.text('Final'), findsOneWidget);
    expect(opened, isEmpty);
    await close(tester);
  });

  testWidgets('drabinka: przyszłe mecze są pustymi polami, a gracze kolejnej rundy stoją między swoimi parami', (tester) async {
    final ten = [
      const TournamentPair(a: 'me', b: 'ala', winner: 'me', end: PairEnd.match, score: (9, 8)),
      const TournamentPair(a: 'olek', b: 'iga'),
      for (var i = 0; i < 6; i++) TournamentPair(a: 'p$i', winner: 'p$i', end: PairEnd.bye),
    ];
    final s = FakeTournaments(all(current: cup(creator: 'ala', rounds: [ten])));
    await open(tester, s);
    expect(find.bySemanticsLabel(RegExp('^Match to come')), findsNWidgets(4 + 2 + 1));
    expect(find.bySemanticsLabel('Match to come: Nick_me'), findsOneWidget);
    expect(find.bySemanticsLabel('Match to come: Former player and Former player'), findsNWidgets(3), reason: 'wolny los widać od razu');
    for (final title in ['First round', 'Quarterfinals', 'Semifinals', 'Final']) {
      expect(find.text(title), findsOneWidget);
    }
    // Druga runda: para bez zwycięzcy odpada, więc kolejni przesuwają się i nic na siebie nie nachodzi.
    s.state = all(current: cup(creator: 'ala', rounds: [
      [ten[0], const TournamentPair(a: 'olek', b: 'iga', end: PairEnd.noShow), ...ten.skip(2)],
      const [
        TournamentPair(a: 'me', b: 'p0'),
        TournamentPair(a: 'p1', b: 'p2'),
        TournamentPair(a: 'p3', b: 'p4'),
        TournamentPair(a: 'p5', winner: 'p5', end: PairEnd.bye),
      ],
    ]));
    await refresh(tester);
    final boxes = [
      find.bySemanticsLabel(RegExp('^Nick_me against Former')),
      find.bySemanticsLabel(RegExp('^Former player against')).first,
      find.bySemanticsLabel(RegExp('^Former player against')).last,
      find.bySemanticsLabel(RegExp('straight to')),
    ].map(tester.getRect).toList();
    for (var i = 1; i < boxes.length; i++) {
      expect(boxes[i].top, greaterThan(boxes[i - 1].bottom));
      expect(boxes[i].left, boxes[0].left);
    }
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('3 graczy: mecz i wolny los to półfinały', (tester) async {
    const round = [TournamentPair(a: 'me', b: 'ala'), TournamentPair(a: 'olek', winner: 'olek', end: PairEnd.bye)];
    await open(tester, FakeTournaments(all(current: cup(rounds: const [round]))));
    expect(find.text('Semifinals'), findsOneWidget);
    expect(find.text('Quarterfinals'), findsNothing);
    await close(tester);
  });

  testWidgets('przerwany turniej i brak sieci są opisane, po powrocie sieci napis znika', (tester) async {
    final s = FakeTournaments(all(current: cup(creator: 'ala', players: ['ala', 'olek', 'iga'], rounds: [
      const [TournamentPair(a: 'ala', b: 'olek'), TournamentPair(a: 'iga', winner: 'iga', end: PairEnd.bye)]
    ])));
    await open(tester, s);
    s.fail = Exception('offline');
    await refresh(tester);
    expect(find.text('No connection. Trying again…'), findsOneWidget);
    s.fail = null;
    s.state = all();
    await refresh(tester);
    expect(find.text('No connection. Trying again…'), findsNothing);
    expect(find.textContaining('was interrupted'), findsOneWidget);
    await close(tester);
  });

  testWidgets('odmowa serwera jest wyjaśniona', (tester) async {
    final s = FakeTournaments(all());
    await open(tester, s);
    s.fail = const GroupRefused(GroupError.busy);
    await tapLabel(tester, 'New tournament');
    expect(find.text('This group already has a tournament.'), findsOneWidget);
    await close(tester);
  });

  test('odczyt odpowiedzi serwera', () {
    final t = Tournaments.parse({
      'current': null,
      'last': {
        'id': 't', 'mode': 'moment', 'creator': 'a', 'players': ['a', 'b', 'c'], 'expiresInMs': 0, 'champion': 'a', 'bonus': true,
        'rounds': [
          [
            {'a': 'a', 'b': 'b', 'winner': null, 'end': 'no_show', 'score': null, 'matchId': null},
            {'a': 'c', 'b': null, 'winner': 'c', 'end': 'bye', 'score': [1, 2], 'matchId': 'm'},
          ]
        ],
      },
    }, const {'a': 'Ala'});
    expect(t.current, isNull);
    expect(t.last!.rounds.first.first.end, PairEnd.noShow);
    expect(t.last!.rounds.first.last.score, (1, 2));
    expect(t.nick('a'), 'Ala');
    expect(t.nick('b'), 'Former player');
  });
}
