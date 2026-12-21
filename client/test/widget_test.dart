import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/main.dart';
import 'package:paper_square_fighters/menu_screen.dart';
import 'package:paper_square_fighters/training_screen.dart';
import 'package:paper_square_fighters/ui/avatars.dart';
import 'package:paper_square_fighters/ui/notebook.dart';

void main() {
  setUpAll(() async {
    registerFontLicenses();
    // Prawdziwy Patrick Hand zamiast fontu testowego, żeby szerokości tekstu były jak na telefonie.
    final font = FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'));
    await font.load();
  });

  testWidgets('menu pokazuje tryby gry i pasek gracza', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    expect(find.text('Szybki mecz'), findsOneWidget);
    expect(find.text('Gra z botem'), findsOneWidget);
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

  testWidgets('arkusz awatarów przewija się na niskim ekranie', (tester) async {
    tester.view.physicalSize = const Size(812, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const PaperSquareFightersApp());
    await tester.tap(find.bySemanticsLabel('Profil: zmień awatar'));
    await tester.pumpAndSettle();

    final last = find.bySemanticsLabel('Awatar: ${avatarNames.last}');
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    await tester.tap(last);
    await tester.pumpAndSettle();
    final bar = tester.widget<DoodleAvatar>(find.byType(DoodleAvatar));
    expect(bar.index, avatarCount - 1);
  });

  testWidgets('poziom bota trafia do gry offline z botem', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    await tester.tap(find.text('trudny'));
    await tester.pump();
    expect(tester.getSemantics(find.bySemanticsLabel('trudny')), isSemantics(isSelected: true));
    expect(tester.getSemantics(find.bySemanticsLabel('normalny')), isSemantics(isSelected: false));

    await tester.tap(find.text('Gra z botem'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<TrainingScreen>(find.byType(TrainingScreen)).botSigmaMs, botSigmaMs['hard']);
  });

  testWidgets('poziomy bota mieszczą się przy dużym tekście na wąskim ekranie', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const PaperSquareFightersApp());
    expect(tester.takeException(), isNull);
    expect(find.text('trudny'), findsOneWidget);
  });

  testWidgets('cele dotyku w menu mają co najmniej 48×48', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('cele dotyku w arkuszu awatarów i ustawieniach mają co najmniej 48×48', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    await tester.tap(find.bySemanticsLabel('Profil: zmień awatar'));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

    await tester.tapAt(const Offset(10, 10)); // zamknij arkusz
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ustawienia'));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('ustawienia pokazują licencje, a font Patrick Hand ma swoją', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    await tester.tap(find.byTooltip('Ustawienia'));
    await tester.pumpAndSettle();
    expect(find.text('Licencje'), findsOneWidget);

    final licenses = await tester.runAsync(() => LicenseRegistry.licenses.toList());
    final patrick = licenses!.where((l) => l.packages.contains('Patrick Hand'));
    expect(patrick, isNotEmpty);
    expect(patrick.first.paragraphs.map((p) => p.text).join('\n'), contains('SIL OPEN FONT LICENSE'));
  });

  // Rozmiary i skale z review #56: na niskim ekranie z dużym tekstem „OK” wychodziło poza ekran.
  for (final (size, scale) in [
    (const Size(375, 812), 1.0),
    (const Size(568, 320), 1.3),
    (const Size(812, 300), 1.3),
    (const Size(375, 480), 2.0),
    (const Size(812, 375), 2.0),
  ]) {
    testWidgets('kartka „Brak połączenia” mieści OK na ekranie ${size.width.toInt()}×${size.height.toInt()} '
        'przy skali tekstu $scale', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showTornNote(context,
                title: 'Brak połączenia', message: 'Nie udało się połączyć z serwerem. Spróbuj za chwilę.'),
            child: const Text('pokaż'),
          ),
        ),
      ));
      await tester.tap(find.text('pokaż'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull); // bez przepełnienia układu
      expect(find.text('Brak połączenia'), findsOneWidget);

      final ok = tester.getRect(find.bySemanticsLabel('OK'));
      expect(ok.top >= 0 && ok.bottom <= size.height && ok.left >= 0 && ok.right <= size.width, isTrue,
          reason: 'OK poza ekranem: $ok');
      expect(ok.width >= 48 && ok.height >= 48, isTrue);

      await tester.tap(find.bySemanticsLabel('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Brak połączenia'), findsNothing);
    });
  }
}
