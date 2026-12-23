// Motywy gry: czytelność kolorów i przerysowanie wszystkich ekranów po zmianie motywu.

import 'dart:math';
import 'dart:ui' show PictureRecorder;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/feedback/settings.dart';
import 'package:paper_square_fighters/main.dart';
import 'package:paper_square_fighters/net/cosmetics.dart';
import 'package:paper_square_fighters/settings_screen.dart';
import 'package:paper_square_fighters/ui/avatars.dart';
import 'package:paper_square_fighters/ui/notebook.dart';
import 'package:paper_square_fighters/ui/palette.dart';
import 'package:paper_square_fighters/ui/surface.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await gameSettings.load();
  });

  for (final theme in GameTheme.values) {
    final p = paletteOf(theme);

    testWidgets('${theme.label}: tekst ma kontrast 4,5:1 także na najjaśniejszej i najciemniejszej smudze tła',
        (tester) async {
      final backgrounds = await tester.runAsync(() async {
        const size = Size(390, 844);
        final rec = PictureRecorder();
        paintSurface(Canvas(rec), size, p);
        final image = await rec.endRecording().toImage(390, 844);
        final px = (await image.toByteData())!;
        final colors = <Color>{};
        for (var y = 8; y < 836; y++) {
          for (var x = 8; x < 382; x++) {
            final i = (y * 390 + x) * 4;
            colors.add(Color.fromARGB(255, px.getUint8(i), px.getUint8(i + 1), px.getUint8(i + 2)));
          }
        }
        final sorted = colors.toList()
          ..sort((a, b) => a.computeLuminance().compareTo(b.computeLuminance()));
        return [sorted.first, sorted.last, p.paper];
      });
      for (final bg in backgrounds!) {
        for (final (name, color) in [('inkA', p.inkA), ('inkB', p.inkB), ('pencil', p.pencil), ('text', p.text)]) {
          expect(_contrast(Color.alphaBlend(color, bg), bg), greaterThanOrEqualTo(4.5), reason: '$name na $bg');
        }
      }
    });

    test('${theme.label}: napisy na markerze, zakreśleniu i kartoniku Combo są czytelne', () {
      final row = Color.alphaBlend(p.highlight, p.paper);
      for (final (name, color, bg) in [
        ('przycisk', p.onMarker, p.marker),
        ('własny wiersz', p.inkA, row),
        ('miejsce w tabeli', p.pencil, row),
        ('Combo ×4', p.combo4.ink, p.combo4.fill),
        ('Combo ×8', p.combo8.ink, p.combo8.fill),
        ('podpis Combo', p.pencil, p.combo8.fill),
      ]) {
        expect(_contrast(color, bg), greaterThanOrEqualTo(4.5), reason: name);
      }
    });

    test('${theme.label}: gracz jest niebieski, rywal czerwony i wyraźnie inny', () {
      expect(p.inkA.b - p.inkA.r, greaterThan(0.3));
      expect(p.inkB.r - p.inkB.b, greaterThan(0.3));
    });
  }

  testWidgets('zmiana motywu przerysowuje otwarty ekran i menu pod nim, a powrót przywraca zeszyt', (tester) async {
    await tester.pumpWidget(const PaperSquareFightersApp());
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    Color? title(String text) => tester.widget<Text>(find.text(text, skipOffstage: false)).style?.color;
    void expectTheme(GameTheme theme) {
      final p = paletteOf(theme);
      expect(title('Settings'), p.inkA);
      expect(title('FIGHTERS'), p.inkB, reason: 'const widget na ekranie pod spodem');
      for (final screen in [SettingsScreen, GameTitle, DoodleAvatar]) {
        expect(tester.element(find.byType(screen, skipOffstage: false).first).palette, p);
      }
      final screen = tester.widget<ScreenSurface>(find.byType(ScreenSurface));
      expect(screen.painter.shouldRepaint(screen.painter), isFalse);
    }

    expectTheme(GameTheme.notebook);
    final before = tester.widget<ScreenSurface>(find.byType(ScreenSurface)).painter;
    await gameSettings.setCosmetics(const Cosmetics(owned: {'theme:chalkboard'}, theme: GameTheme.chalkboard));
    await tester.pump();
    expectTheme(GameTheme.chalkboard);
    expect(tester.widget<ScreenSurface>(find.byType(ScreenSurface)).painter.shouldRepaint(before), isTrue);
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.light, reason: 'jasne ikony na tablicy');

    await gameSettings.setCosmetics(const Cosmetics());
    await tester.pump();
    expectTheme(GameTheme.notebook);
    expect(SystemChrome.latestStyle?.statusBarIconBrightness, Brightness.dark);
  });

  testWidgets('kartka z komunikatem też ma kolory motywu', (tester) async {
    await gameSettings.setCosmetics(const Cosmetics(owned: {'theme:chalkboard'}, theme: GameTheme.chalkboard));
    await tester.pumpWidget(const PaperSquareFightersApp());
    showTornNote(tester.element(find.byType(GameTitle)), title: 'Hello', message: 'Text');
    await tester.pump();
    final page = tester.widgetList<CustomPaint>(find.byType(CustomPaint)).map((c) => c.painter).whereType<TornPagePainter>();
    expect(page.single.palette, paletteOf(GameTheme.chalkboard));
    expect(tester.widget<Text>(find.text('Hello')).style?.color, paletteOf(GameTheme.chalkboard).inkB);
  });
}
