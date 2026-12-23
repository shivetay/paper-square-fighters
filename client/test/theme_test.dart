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
import 'package:paper_square_fighters/ui/pens.dart';
import 'package:paper_square_fighters/ui/surface.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

/// Obraz jako RGBA.
Future<Uint8List> _pixels(int w, int h, void Function(Canvas) paint) async {
  final rec = PictureRecorder();
  paint(Canvas(rec));
  final image = await rec.endRecording().toImage(w, h);
  return (await image.toByteData())!.buffer.asUint8List();
}

/// Tło motywu na ekranie 390×844 bez ramy: osobno kolory powierzchni i szczelin między deskami.
/// [field]: tło pola gry zamiast zwykłego ekranu.
Future<({List<Color> surface, List<Color> seams})> _background(GamePalette p, {bool field = false}) async {
  const size = Size(390, 844);
  final px = await _pixels(390, 844, (c) {
    paintSurface(c, size, p);
    if (field) paintField(c, Offset.zero & size, p);
  });
  final seamRows = p.theme == GameTheme.wood
      ? {for (final y in plankSeams(size.height)) ...[y.floor(), (y + seamWidth).ceil() - 1]}
      : const <int>{};
  List<Color> sorted(bool Function(int y) row) {
    final colors = <Color>{
      for (var y = 8; y < 836; y++)
        if (row(y))
          for (var x = 8; x < 382; x++)
            Color.fromARGB(255, px[(y * 390 + x) * 4], px[(y * 390 + x) * 4 + 1], px[(y * 390 + x) * 4 + 2]),
    };
    return colors.toList()..sort((a, b) => a.computeLuminance().compareTo(b.computeLuminance()));
  }

  return (surface: sorted((y) => !seamRows.contains(y)), seams: sorted(seamRows.contains));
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
      final bg = (await tester.runAsync(() => _background(p)))!;
      // Szczelina między deskami jest cieńsza niż kreska litery, więc wystarcza na niej 3:1 (próg grafiki w WCAG).
      for (final (bg, min) in [
        (bg.surface.first, 4.5),
        (bg.surface.last, 4.5),
        (p.paper, 4.5),
        if (bg.seams.isNotEmpty) (bg.seams.first, 3.0),
      ]) {
        for (final (name, color) in [('inkA', p.inkA), ('inkB', p.inkB), ('pencil', p.pencil), ('text', p.text)]) {
          expect(_contrast(Color.alphaBlend(color, bg), bg), greaterThanOrEqualTo(min), reason: '$name na $bg');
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

  test('szczeliny między deskami są cienkie i rzadkie', () {
    expect(seamWidth, lessThanOrEqualTo(1.5));
    final seams = plankSeams(844);
    expect(seams.length, inInclusiveRange(7, 9));
  });

  testWidgets('cegły: fugi są ciemne i dużo słabsze niż kredowa kratka', (tester) async {
    await tester.runAsync(() async {
      final p = paletteOf(GameTheme.brick);
      // Zwykły ekran i pole gry: ile najwyżej odstaje najciemniejsza fuga od najjaśniejszej cegły, a ile kratka.
      for (final (field, times) in [(false, 1.2), (true, 2.5)]) {
        final wall = (await _background(p, field: field)).surface;
        final joints = _contrast(wall.first, wall.last) - 1;
        final grid = _contrast(Color.alphaBlend(p.gridLine, wall.last), wall.last) - 1;
        expect(grid, greaterThan(joints * times), reason: field ? 'pole gry' : 'ekran');
      }
    });
  });

  for (final (theme, field) in [(GameTheme.wood, false), (GameTheme.brick, true)]) {
    testWidgets('${theme.label}: każdy styl kratki obu graczy odcina się od najjaśniejszego i najciemniejszego miejsca', (tester) async {
      await tester.runAsync(() async {
        final p = paletteOf(theme);
        final surface = (await _background(p, field: field)).surface;
        for (final bg in [surface.first, surface.last]) {
          for (final pen in CellPen.values) {
            // Średni kolor kratki: tak widać ją z daleka, przy szybkiej grze.
            Future<(double, double, double)> cell(Color ink) async {
              const r = Rect.fromLTWH(0, 0, 20, 20);
              final px = await _pixels(20, 20, (c) {
                c.drawRect(r, Paint()..color = bg);
                cellDoodle(pen, r, 3).paint(c, ink);
              });
              double avg(int channel) => [for (var i = channel; i < px.length; i += 4) px[i]].reduce((a, b) => a + b) / 400 / 255;
              return (avg(0), avg(1), avg(2));
            }

            final (mine, rival) = (await cell(p.inkA), await cell(p.inkB));
            for (final (name, c) in [('gracz', mine), ('rywal', rival)]) {
              final far = sqrt(pow(c.$1 - bg.r, 2) + pow(c.$2 - bg.g, 2) + pow(c.$3 - bg.b, 2));
              expect(far, greaterThan(0.2), reason: '$pen $name na $bg');
            }
            expect((mine.$3 - mine.$1) - (rival.$3 - rival.$1), greaterThan(0.2), reason: '$pen: gracz i rywal na $bg');
          }
        }
      });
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
