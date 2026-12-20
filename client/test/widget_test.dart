import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/main.dart';

void main() {
  testWidgets('menu pokazuje tryby gry', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    expect(find.text('Szybki mecz'), findsOneWidget);
    expect(find.text('Trening z botem'), findsOneWidget);
  });
}
