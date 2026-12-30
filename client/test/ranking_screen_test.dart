// Ranking punktowy (ADR 0011): ekran rankingu, pasek w menu i punkty z RESULT.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/hall_of_fame_screen.dart';
import 'package:paper_square_fighters/menu_screen.dart';
import 'package:paper_square_fighters/net/nakama_service.dart';
import 'package:paper_square_fighters/net/account.dart';
import 'package:paper_square_fighters/net/energy.dart';
import 'package:paper_square_fighters/net/groups.dart';
import 'package:paper_square_fighters/net/ranking.dart';
import 'package:paper_square_fighters/ranking_screen.dart';
import 'package:paper_square_fighters/ui/holo_card.dart';
import 'package:paper_square_fighters/ui/match_hud.dart';

import 'fake_cosmetics.dart';
import 'fake_friends.dart';
import 'fake_purchases.dart';
import 'fake_rooms.dart';

/// Atrapa tablic: osobne strony dla trybów, opcjonalnie błąd połączenia.
class FakeRanking implements RankingSource {
  FakeRanking({this.pages = const {}, this.fail = false, this.hall = const {}});

  final Map<GameMode, RankingPage> pages;
  final bool fail;
  final Map<GameMode, List<Champion>> hall;
  final loaded = <GameMode>[];

  @override
  String? get userId => 'me';

  @override
  Future<RankingPage> load(GameMode mode) async {
    loaded.add(mode);
    if (fail) throw StateError('offline');
    return pages[mode] ?? const RankingPage(top: [], around: [], me: null);
  }

  @override
  Future<int> myPoints(GameMode mode) async {
    if (fail) throw StateError('offline');
    return pages[mode]?.me?.points ?? 0;
  }

  @override
  Future<Map<GameMode, List<Champion>>> hallOfFame() async {
    if (fail) throw StateError('offline');
    return hall;
  }
}

RankingEntry entry(int rank, String id, int points, int wins) =>
    RankingEntry(rank: rank, userId: id, name: 'player_$id', points: points, wins: wins);

final momentPage = RankingPage(
  top: [entry(1, 'ala', 42, 14), entry(2, 'me', 30, 9), entry(3, 'olek', 1, 0)],
  around: [entry(1, 'ala', 42, 14), entry(2, 'me', 30, 9), entry(3, 'olek', 1, 0)],
  me: entry(2, 'me', 30, 9),
);
final frenzyPage = RankingPage(top: [entry(1, 'zenek', 9, 3)], around: const [], me: null);

Widget app(Widget home) => MaterialApp(home: home);

void main() {
  setUpAll(() async {
    final font = FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'));
    await font.load();
  });

  test('punkty z RESULT: tylko własne, tylko poprawne liczby', () {
    final body = {
      'winner': 'me',
      'reason': 'ko',
      'points': {
        'me': {'gained': 3, 'total': 42},
        'rival': {'gained': 0, 'total': 7},
      },
    };
    expect(matchPoints(body, 'me'), (gained: 3, total: 42, blocked: null));
    expect(matchPoints(body, 'rival'), (gained: 0, total: 7, blocked: null));
    expect(
        matchPoints({
          'points': {
            'me': {'gained': 0, 'total': 9, 'blocked': 'pair_limit'},
          },
        }, 'me'),
        (gained: 0, total: 9, blocked: PointsBlock.pairLimit));
    expect(
        matchPoints({
          'points': {
            'me': {'gained': 0, 'total': 9, 'blocked': 'flagged'},
          },
        }, 'me'),
        (gained: 0, total: 9, blocked: PointsBlock.flagged));
    expect(
        matchPoints({
          'points': {
            'me': {'gained': 0, 'total': 9, 'blocked': 'cokolwiek'},
          },
        }, 'me'),
        (gained: 0, total: 9, blocked: null),
        reason: 'nieznany powód pomijamy');
    expect(matchPoints(body, 'obcy'), isNull);
    expect(matchPoints({'winner': 'me', 'reason': 'ko'}, 'me'), isNull, reason: 'mecz z botem albo wyzwanie');
    expect(
        matchPoints({
          'points': {
            'me': {'gained': '3', 'total': 42},
          },
        }, 'me'),
        isNull);
  });

  test('napisy punktów', () {
    expect(pointsLine(3, 42), '+3 · 42 pts');
    expect(pointsLine(0, 1), '+0 · 1 pt');
    expect(pointsLine(0, 9, PointsBlock.pairLimit), '+0 · 9 pts (pair limit)');
    expect(pointsLine(0, 9, PointsBlock.flagged), '+0 · 9 pts (under review)');
    expect(leaderboardFor(GameMode.moment), 'moment_points');
    expect(leaderboardFor(GameMode.frenzy), 'frenzy_points');
    expect(leaderboardFor(GameMode.combo), 'combo_points');
  });

  testWidgets('ranking: rok, zakładka z menu, top i własny wiersz z dopiskiem „you”', (tester) async {
    final src = FakeRanking(pages: {GameMode.moment: momentPage, GameMode.frenzy: frenzyPage});
    await tester.pumpWidget(app(RankingScreen(source: src, year: 2026)));
    await tester.pumpAndSettle();
    expect(find.text('2026'), findsOneWidget);
    expect(tester.getSemantics(find.bySemanticsLabel('Moment')), isSemantics(isSelected: true));
    expect(find.text('Your position'), findsOneWidget);
    expect(find.text('Top 100'), findsOneWidget);
    expect(find.text('42 pts'), findsNWidgets(2), reason: 'lider w „Your position” i w top');
    expect(find.text('1 pt'), findsNWidgets(2));
    // Własny wiersz: nie tylko kolor, także dopisek i etykieta dla czytnika.
    expect(find.text('player_me (you)'), findsNWidgets(2));
    expect(find.bySemanticsLabel('You, place 2, player_me, 30 pts, 9 wins'), findsNWidgets(2));
    expect(find.bySemanticsLabel('place 1, player_ala, 42 pts, 14 wins'), findsNWidgets(2));
  });

  testWidgets('ranking: zakładka Frenzy ładuje tablicę Szału; gracz bez punktów widzi podpowiedź', (tester) async {
    final src = FakeRanking(pages: {GameMode.moment: momentPage, GameMode.frenzy: frenzyPage});
    await tester.pumpWidget(app(RankingScreen(source: src, mode: GameMode.frenzy, year: 2026)));
    await tester.pumpAndSettle();
    expect(src.loaded, [GameMode.frenzy]);
    expect(find.textContaining('No points yet this year'), findsOneWidget);
    expect(find.text('player_zenek'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Moment'));
    await tester.pumpAndSettle();
    expect(src.loaded, [GameMode.frenzy, GameMode.moment]);
    expect(find.text('player_zenek'), findsNothing);
    expect(find.text('player_ala'), findsNWidgets(2));
  });

  testWidgets('ranking: zakładka Combo ładuje tablicę Combo', (tester) async {
    final src = FakeRanking(pages: {GameMode.combo: frenzyPage});
    await tester.pumpWidget(app(RankingScreen(source: src, year: 2026)));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Combo'));
    await tester.pumpAndSettle();
    expect(src.loaded, [GameMode.moment, GameMode.combo]);
    expect(find.text('player_zenek'), findsOneWidget);
  });

  testWidgets('ranking: pusta tablica ma pusty stan', (tester) async {
    await tester.pumpWidget(app(RankingScreen(source: FakeRanking(), year: 2027)));
    await tester.pumpAndSettle();
    expect(find.text('2027'), findsOneWidget);
    expect(find.textContaining('Nobody has scored yet'), findsOneWidget);
  });

  testWidgets('ranking bez serwera: kartka „No connection” i powrót', (tester) async {
    await tester.pumpWidget(app(Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.push(context,
            MaterialPageRoute<void>(builder: (_) => RankingScreen(source: FakeRanking(fail: true), year: 2026))),
        child: const Text('open'),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('No connection'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('OK'));
    await tester.pumpAndSettle();
    expect(find.byType(RankingScreen), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('ranking mieści się na małym telefonie przy dużym tekście', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(size: Size(320, 568), textScaler: TextScaler.linear(1.3)),
      child: app(RankingScreen(source: FakeRanking(pages: {GameMode.moment: momentPage}), year: 2026)),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('pasek w menu: punkty trybu z przełącznika, tap otwiera ranking na tym trybie', (tester) async {
    final src = FakeRanking(pages: {
      GameMode.moment: momentPage,
      GameMode.frenzy: RankingPage(top: const [], around: const [], me: entry(5, 'me', 1, 0)),
    });
    await tester.pumpWidget(app(MenuScreen(sources: (_) => (src, _NoProfile(), NakamaGroups(NakamaApi('', () async => '')), _NoEnergy(), FakeCosmetics(fail: true), FakeFriends(), FakePurchases(available: false), FakeRooms()))));
    await tester.pumpAndSettle();
    expect(find.text('30 pts'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Frenzy'));
    await tester.pumpAndSettle();
    expect(find.text('1 pt'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('^Ranking: 1 pt in Frenzy')));
    await tester.pumpAndSettle();
    expect(find.byType(RankingScreen), findsOneWidget);
    expect(src.loaded, [GameMode.frenzy]);
  });

  testWidgets('pasek w menu bez serwera pokazuje „—”', (tester) async {
    await tester.pumpWidget(app(MenuScreen(sources: (_) => (FakeRanking(fail: true), _NoProfile(), NakamaGroups(NakamaApi('', () async => '')), _NoEnergy(), FakeCosmetics(fail: true), FakeFriends(), FakePurchases(available: false), FakeRooms()))));
    await tester.pumpAndSettle();
    expect(find.text('—'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Ranking: unknown in Moment')), findsOneWidget);
  });

  testWidgets('gracz bez rekordu ma w pasku 0 pkt', (tester) async {
    await tester.pumpWidget(app(MenuScreen(sources: (_) => (FakeRanking(), _NoProfile(), NakamaGroups(NakamaApi('', () async => '')), _NoEnergy(), FakeCosmetics(fail: true), FakeFriends(), FakePurchases(available: false), FakeRooms()))));
    expect(find.text('—'), findsOneWidget, reason: 'zanim przyjdzie odpowiedź');
    await tester.pumpAndSettle();
    expect(find.text('0 pts'), findsOneWidget);
  });

  testWidgets('kartka wyniku meczu rankingowego pokazuje „+3 · 42 pts”, mecz bez rankingu nie', (tester) async {
    Future<void> open(String? points) async {
      await tester.pumpWidget(app(Builder(
        builder: (context) => TextButton(
          onPressed: () => showMatchResult(context,
              outcome: MatchOutcome.win,
              how: 'by knockout',
              myScore: 120,
              theirScore: 30,
              myAvatar: const SizedBox(width: 44),
              rivalAvatar: const SizedBox(width: 44),
              points: points),
          child: const Text('end'),
        ),
      )));
      await tester.tap(find.text('end'));
      await tester.pumpAndSettle();
    }

    await open(pointsLine(3, 42));
    expect(find.text('+3 · 42 pts'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Menu'));
    await tester.pumpAndSettle();
    await open(null);
    expect(find.text('Victory!'), findsOneWidget);
    expect(find.textContaining('pts'), findsNothing);
  });

  test('Hall of Fame z RPC: tryby osobno, brak trybu to pusta lista', () {
    final hall = parseHallOfFame({
      'moment': [
        {'year': 2027, 'nick': 'Ala', 'mine': true},
        {'year': 2026, 'nick': 'Olek', 'mine': false},
      ],
      'frenzy': <dynamic>[],
    });
    expect(hall[GameMode.moment]!.map((c) => (c.year, c.nick, c.mine)), [(2027, 'Ala', true), (2026, 'Olek', false)]);
    expect(hall[GameMode.frenzy], isEmpty);
    expect(hall[GameMode.combo], isEmpty);
  });

  // Karty mienią się bez końca, więc pumpAndSettle by się nie skończył.
  Future<void> frames(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  const hall = {
    GameMode.moment: [Champion(year: 2027, nick: 'Ala', mine: true), Champion(year: 2026, nick: 'Olek')],
    GameMode.frenzy: [Champion(year: 2026, nick: 'Zenek')],
  };

  testWidgets('Hall of Fame: wejście z rankingu na tym samym trybie, własna karta z „(you)”, pusty tryb', (tester) async {
    await tester.pumpWidget(app(RankingScreen(source: FakeRanking(hall: hall), mode: GameMode.frenzy, year: 2028)));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Hall of Fame'));
    await frames(tester);
    expect(find.byType(HallOfFameScreen), findsOneWidget);
    expect(find.bySemanticsLabel('Zenek, champion of 2026'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Moment'));
    await frames(tester);
    expect(find.text('Ala (you)'), findsOneWidget);
    expect(find.bySemanticsLabel('You, Ala, champion of 2027'), findsOneWidget);
    expect(tester.getTopLeft(find.text('2027')).dy, lessThan(tester.getTopLeft(find.text('2026')).dy));
    expect(find.text('Zenek'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Combo'));
    await frames(tester);
    expect(find.textContaining('No champions yet'), findsOneWidget);
  });

  /// Obrót pierwszej karty: 0, gdy karta leży płasko.
  double tilt(WidgetTester tester) => tester
      .widget<Transform>(find.descendant(of: find.byType(HoloCard).first, matching: find.byType(Transform)).first)
      .transform
      .entry(0, 2)
      .abs();

  testWidgets('Hall of Fame: karta przechyla się pod palcem i wraca', (tester) async {
    await tester.pumpWidget(app(HallOfFameScreen(source: FakeRanking(hall: hall))));
    await frames(tester);
    final finger = await tester.startGesture(tester.getTopLeft(find.byType(HoloCard).first) + const Offset(10, 10));
    await frames(tester);
    expect(tilt(tester), greaterThan(0.05));
    await finger.up();
    await frames(tester);
    expect(tilt(tester), 0);
  });

  testWidgets('Hall of Fame: przy wyłączonych animacjach karty stoją, także pod palcem', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: HallOfFameScreen(source: FakeRanking(hall: hall)),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Olek'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
    final finger = await tester.startGesture(tester.getTopLeft(find.byType(HoloCard).first) + const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(tilt(tester), 0);
    await finger.up();
  });

  testWidgets('Hall of Fame bez serwera: kartka „No connection” i powrót', (tester) async {
    await tester.pumpWidget(app(Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.push(
            context, MaterialPageRoute<void>(builder: (_) => HallOfFameScreen(source: FakeRanking(fail: true)))),
        child: const Text('open'),
      ),
    )));
    await tester.tap(find.text('open'));
    await frames(tester);
    expect(find.text('No connection'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('OK'));
    await frames(tester);
    expect(find.byType(HallOfFameScreen), findsNothing);
  });

  testWidgets('Hall of Fame mieści się na małym telefonie przy dużym tekście', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const long = {
      GameMode.moment: [Champion(year: 2026, nick: 'WWWWWWWWWWWWWWWW', mine: true)],
    };
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(size: Size(320, 568), textScaler: TextScaler.linear(1.6)),
      child: app(HallOfFameScreen(source: FakeRanking(hall: long))),
    ));
    await frames(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('2026'), findsOneWidget);
  });
}

class _NoEnergy implements EnergySource {
  @override
  Future<Energy?> load() async => null;
}

class _NoProfile extends Fake implements ProfileSource {}
