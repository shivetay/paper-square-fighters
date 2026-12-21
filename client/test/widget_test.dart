import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/main.dart';
import 'package:paper_square_fighters/ui/avatars.dart';

void main() {
  testWidgets('menu pokazuje tryby gry i pasek gracza', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    expect(find.text('Szybki mecz'), findsOneWidget);
    expect(find.text('Gra z botem'), findsOneWidget);
    expect(find.text('Trening offline'), findsOneWidget);
    expect(find.text('Ranking'), findsOneWidget);
    expect(find.byTooltip('Ustawienia'), findsOneWidget);
  });

  testWidgets('wybór awatara zmienia awatar w pasku', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    await tester.tap(find.bySemanticsLabel('Profil: zmień awatar'));
    await tester.pumpAndSettle();
    expect(find.text('Twój awatar'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Awatar: robot'));
    await tester.pumpAndSettle();
    final bar = tester.widget<DoodleAvatar>(find.byType(DoodleAvatar));
    expect(bar.index, avatarNames.indexOf('robot'));
  });

  testWidgets('poziom bota zaznacza się owalem', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    await tester.tap(find.text('trudny'));
    await tester.pump();
    expect(tester.getSemantics(find.bySemanticsLabel('trudny')), isSemantics(isSelected: true));
    expect(tester.getSemantics(find.bySemanticsLabel('normalny')), isSemantics(isSelected: false));
  });

  testWidgets('cele dotyku w menu mają co najmniej 48×48', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });
}
