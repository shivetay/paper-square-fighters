// Energia (ADR 0017): odczyt odpowiedzi serwera, znacznik w menu i kartka ze stanem.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/menu_screen.dart';
import 'package:paper_square_fighters/net/account.dart';
import 'package:paper_square_fighters/net/energy.dart';
import 'package:paper_square_fighters/net/groups.dart';
import 'package:paper_square_fighters/net/nakama_service.dart' show GameMode;
import 'package:paper_square_fighters/net/ranking.dart';
import 'package:paper_square_fighters/online_screen.dart';
import 'package:paper_square_fighters/ui/energy.dart';

import 'fake_cosmetics.dart';
import 'fake_friends.dart';
import 'fake_purchases.dart';
import 'fake_rooms.dart';

class _Energy implements EnergySource {
  _Energy(this.answer);

  Energy? Function() answer;
  int loads = 0;

  @override
  Future<Energy?> load() async {
    loads++;
    return answer();
  }
}

class _Ranking implements RankingSource {
  @override
  String? get userId => 'me';

  @override
  Future<RankingPage> load(GameMode mode) => throw UnimplementedError();

  @override
  Future<int> myPoints(GameMode mode) async => 12345;

  @override
  Future<Map<GameMode, List<Champion>>> hallOfFame() => throw UnimplementedError();
}

Widget _menu(EnergySource energy) {
  final api = NakamaApi('', () async => '');
  return MaterialApp(
    home: MenuScreen(sources: (_) => (_Ranking(), NakamaProfile(api), NakamaGroups(api), energy, FakeCosmetics(fail: true), FakeFriends(), FakePurchases(available: false), FakeRooms())),
  );
}

Energy _regenerating(int value) => Energy(value: value, nextAt: DateTime.now().add(const Duration(minutes: 14, seconds: 20)));

void main() {
  // Prawdziwy font: testowy ma kwadratowe litery, więc fałszywie rozpychałby wąski pasek menu.
  setUpAll(() => (FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'))).load());

  final now = DateTime(2026, 12, 22, 12);

  test('odpowiedź serwera: stan i czas do następnej energii', () {
    final e = Energy.fromJson({'enabled': true, 'energy': 12, 'max': 25, 'nextInMs': 860000}, now)!;
    expect((e.value, e.max, e.empty), (12, 25, false));
    expect(energyClock(e.leftAt(now)!), '14:20');
    expect(e.leftAt(now.add(const Duration(hours: 1))), Duration.zero);
    expect(Energy.fromJson({'enabled': true, 'energy': 25, 'max': 25, 'nextInMs': 0}, now)!.leftAt(now), isNull);
    expect(Energy.fromJson({'enabled': false}, now), isNull, reason: 'serwer bez limitu');
  });

  test('zegar zaokrągla w górę', () {
    expect(energyClock(const Duration(minutes: 20)), '20:00');
    expect(energyClock(const Duration(milliseconds: 1)), '0:01');
  });

  testWidgets('znacznik przy awatarze pokazuje 25/25, a dotknięcie otwiera kartkę', (tester) async {
    await tester.pumpWidget(_menu(_Energy(() => const Energy(value: 25))));
    await tester.pumpAndSettle();
    expect(find.text('25/25'), findsOneWidget);
    expect(tester.getSize(find.byType(EnergyBadge)).height, greaterThanOrEqualTo(48));
    await tester.tap(find.byIcon(Icons.add_circle_outline));
    await tester.pumpAndSettle();
    expect(find.text('Energy'), findsOneWidget);
    expect(find.text('Full'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Full'), findsNothing);
  });

  testWidgets('kartka odlicza czas do następnej energii', (tester) async {
    await tester.pumpWidget(_menu(_Energy(() => _regenerating(12))));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(EnergyBadge));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Next in 14:20'), findsOneWidget);
    expect(find.text('12/25'), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('bez energii „Quick match” otwiera kartkę zamiast szukania rywala', (tester) async {
    await tester.pumpWidget(_menu(_Energy(() => _regenerating(0))));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Quick match'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Out of energy'), findsOneWidget);
    expect(find.byType(OnlineScreen), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('znacznik sam się odświeża, gdy energia wróci', (tester) async {
    final src = _Energy(() => _regenerating(24));
    await tester.pumpWidget(_menu(src));
    await tester.pumpAndSettle();
    expect(find.text('24/25'), findsOneWidget);
    src.answer = () => const Energy(value: 25);
    await tester.pump(const Duration(minutes: 14, seconds: 22));
    await tester.pumpAndSettle();
    expect(find.text('25/25'), findsOneWidget);
    expect(src.loads, 2);
  });

  testWidgets('bez połączenia znacznik pokazuje —/25, a serwer bez limitu go chowa', (tester) async {
    await tester.pumpWidget(_menu(_Energy(() => throw StateError('offline'))));
    await tester.pumpAndSettle();
    expect(find.text('—/25'), findsOneWidget);
    await tester.tap(find.byType(EnergyBadge));
    await tester.pumpAndSettle();
    expect(find.textContaining('No connection'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_menu(_Energy(() => null)));
    await tester.pumpAndSettle();
    expect(find.byType(EnergyBadge), findsNothing);
  });

  for (final (width, scale) in [(320.0, 1.0), (320.0, 1.3), (360.0, 1.0), (412.0, 1.0), (412.0, 1.3)]) {
    testWidgets('pasek menu i kartka mieszczą się: $width dp, tekst x$scale', (tester) async {
      tester.view.physicalSize = Size(width, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(_menu(_Energy(() => const Energy(value: 25))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(EnergyBadge));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
