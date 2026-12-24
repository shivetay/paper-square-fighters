// Motywy gry: czytelność kolorów i przerysowanie wszystkich ekranów po zmianie motywu.

import 'dart:math';
import 'dart:ui' show PictureRecorder;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/feedback/settings.dart';
import 'package:paper_square_fighters/group_screen.dart';
import 'package:paper_square_fighters/main.dart';
import 'package:paper_square_fighters/net/cosmetics.dart';
import 'package:paper_square_fighters/settings_screen.dart';
import 'package:paper_square_fighters/ui/avatars.dart';
import 'package:paper_square_fighters/ui/countdown.dart';
import 'package:paper_square_fighters/ui/match_hud.dart';
import 'package:paper_square_fighters/ui/materials.dart';
import 'package:paper_square_fighters/ui/notebook.dart';
import 'package:paper_square_fighters/ui/palette.dart';
import 'package:paper_square_fighters/ui/pens.dart';
import 'package:paper_square_fighters/ui/surface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_friends.dart';
import 'groups_test.dart' show FakeGroups;

double _contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

/// Kolor napisu, także pisanego kredą (wtedy jest w pędzlu).
Color _inkOf(WidgetTester tester, Finder text) {
  final style = tester.widget<Text>(text).style;
  // Pędzel trzyma kolor z mniejszą dokładnością, więc porównuje się zapis ARGB.
  return Color((style!.color ?? style.foreground!.color).toARGB32());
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
        for (final (name, color) in [
          ('inkA', p.inkA),
          ('inkB', p.inkB),
          ('danger', p.danger),
          ('pencil', p.pencil),
          ('text', p.text),
        ]) {
          expect(_contrast(Color.alphaBlend(color, bg), bg), greaterThanOrEqualTo(min), reason: '$name na $bg');
        }
      }
    });

    test('${theme.label}: napisy na markerze, zakreśleniu i kartoniku Combo są czytelne', () {
      final row = Color.alphaBlend(p.highlight, p.paper);
      for (final (name, color, bg) in [
        ('przycisk', p.onMarker, p.marker),
        ('wyróżnienie na karteczce', p.noteRed, p.marker),
        ('własny wiersz', p.inkA, row),
        ('miejsce w tabeli', p.pencil, row),
        ('Combo ×4', p.combo4.ink, p.combo4.fill),
        ('Combo ×8', p.combo8.ink, p.combo8.fill),
        ('podpis Combo', p.pencil, p.combo8.fill),
      ]) {
        expect(_contrast(color, bg), greaterThanOrEqualTo(4.5), reason: name);
      }
    });

    testWidgets('${theme.label}: tekst w oknie, na przycisku i kartoniku ma 4,5:1 także na słojach i smugach', (tester) async {
      await tester.runAsync(() async {
        final all = Path()..addRect(const Rect.fromLTWH(0, 0, 400, 300));
        for (final (name, color, inks) in [
          ('okno', p.paper, [p.inkA, p.inkB, p.pencil, p.text]),
          ('główny przycisk i karteczka', p.marker, [p.onMarker, p.noteRed]),
          ('Combo ×4', p.combo4.fill, [p.combo4.ink, p.pencil]),
          ('Combo ×8', p.combo8.fill, [p.combo8.ink, p.pencil]),
        ]) {
          final px = await _pixels(400, 300, (c) => p.material.fill(c, all, color, seed: 5));
          final colors = {for (var i = 0; i < px.length; i += 4) Color.fromARGB(255, px[i], px[i + 1], px[i + 2])}.toList()
            ..sort((a, b) => a.computeLuminance().compareTo(b.computeLuminance()));
          for (final bg in [colors.first, colors.last]) {
            for (final ink in inks) {
              expect(_contrast(Color.alphaBlend(ink, bg), bg), greaterThanOrEqualTo(4.5), reason: '$name: $ink na $bg');
            }
          }
        }
      });
    });

    testWidgets('${theme.label}: każde malowanie daje ten sam obraz', (tester) async {
      await tester.runAsync(() async {
        void scene(Canvas c) {
          p.material
            ..panel(c, const Size(200, 160), 5)
            ..disc(c, const Offset(60, 90), 30)
            ..fill(c, Path()..addRect(const Rect.fromLTWH(100, 40, 80, 40)), p.marker, seed: 3)
            ..sketch(c, p.inkA, (pen) => c.drawCircle(const Offset(60, 90), 24, pen.line..strokeWidth = 4));
        }

        final first = await _pixels(200, 160, scene);
        for (var i = 0; i < 3; i++) {
          expect(await _pixels(200, 160, scene), first);
        }
      });
    });

    final yellow = theme == GameTheme.brick;
    test('${theme.label}: gracz jest niebieski, rywal ${yellow ? 'żółty' : 'czerwony'} i wyraźnie inny', () {
      expect(p.inkA.b - p.inkA.r, greaterThan(0.3));
      expect(p.inkB.r - p.inkB.b, greaterThan(0.3));
      // Żółty to czerwień z zielenią, czerwony prawie bez zieleni.
      expect(p.inkB.r - p.inkB.g, yellow ? inInclusiveRange(0, 0.2) : greaterThan(0.3));
    });

    test('${theme.label}: usuwanie ma kolor ${yellow ? 'pomarańczowy, inny niż żółty rywal' : 'rywala'}', () {
      if (!yellow) return expect(p.danger, p.inkB);
      expect(p.danger.r - p.danger.g, greaterThan(0.3));
      expect(p.danger.g - p.danger.b, greaterThan(0.2), reason: 'pomarańczowy, nie różowy');
      expect(p.inkB.g - p.danger.g, greaterThan(0.2));
    });
  }

  test('szczeliny między deskami są cienkie i rzadkie', () {
    expect(seamWidth, lessThanOrEqualTo(1.5));
    final seams = plankSeams(844);
    expect(seams.length, inInclusiveRange(7, 9));
  });

  testWidgets('cegły: przycisk, własny wiersz i margines nie udają żółtego rywala', (tester) async {
    final p = paletteOf(GameTheme.brick);
    expect(p.marker.r - p.marker.b, lessThan(0.15), reason: 'główny przycisk jest kremowy');
    expect(p.highlight.b - p.highlight.r, greaterThan(0.3), reason: 'własny wiersz jest niebieskawy');
    expect(p.combo8.ink.r - p.combo8.ink.g, greaterThan(0.3), reason: 'Combo ×8 jest pomarańczowe');
    final wall = (await tester.runAsync(() => _background(p)))!.surface;
    for (final bg in [wall.first, wall.last]) {
      final row = Color.alphaBlend(p.highlight, bg);
      for (final ink in [p.inkA, p.pencil]) {
        expect(_contrast(ink, row), greaterThanOrEqualTo(4.5), reason: 'własny wiersz wprost na cegle $bg');
      }
    }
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

    Color title(String text) => _inkOf(tester, find.text(text, skipOffstage: false));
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

  testWidgets('cegły: usuwanie konta i gracza z grupy jest pomarańczowe', (tester) async {
    final p = paletteOf(GameTheme.brick);
    Future<void> open(Widget screen) async {
      await tester.pumpWidget(MaterialApp(theme: gameThemeData(GameTheme.brick), home: screen));
      await tester.pumpAndSettle();
    }

    await open(SettingsScreen(host: TextEditingController(), profile: () => throw UnimplementedError()));
    expect(_inkOf(tester, find.text('Delete account', skipOffstage: false)), p.danger);

    await open(GroupScreen(source: FakeGroups(), friends: FakeFriends(), id: 'g1', match: (id, mode) => const SizedBox()));
    final kick = find.descendant(of: find.byTooltip('Remove Nick_ala'), matching: find.byType(InkIcon));
    await tester.scrollUntilVisible(kick, 100, scrollable: find.byType(Scrollable).first);
    expect(tester.widget<InkIcon>(kick).color, p.danger);
  });

  testWidgets('kartka z komunikatem też ma kolory motywu', (tester) async {
    await gameSettings.setCosmetics(const Cosmetics(owned: {'theme:chalkboard'}, theme: GameTheme.chalkboard));
    await tester.pumpWidget(const PaperSquareFightersApp());
    showNote(tester.element(find.byType(GameTitle)), title: 'Hello', message: 'Text');
    await tester.pump();
    final page = tester.widgetList<CustomPaint>(find.byType(CustomPaint)).map((c) => c.painter).whereType<PanelPainter>();
    expect(page.single.palette, paletteOf(GameTheme.chalkboard));
    expect(_inkOf(tester, find.text('Hello')), paletteOf(GameTheme.chalkboard).inkB);
  });

  testWidgets('okno, przyciski i napisy stoją w każdym motywie w tym samym miejscu', (tester) async {
    Future<List<Rect>> layout(GameTheme theme) async {
      await gameSettings.setCosmetics(Cosmetics(owned: {'theme:${theme.name}'}, theme: theme));
      await tester.pumpWidget(PaperSquareFightersApp(key: UniqueKey()));
      final rects = <Rect>[];
      void collect() {
        for (final type in [Text, InkButton, DoodleAvatar, BotAvatar, Icon, CustomPaint]) {
          rects.addAll([for (final e in find.byType(type).evaluate()) tester.getRect(find.byElementPredicate((x) => x == e))]);
        }
      }

      collect();
      showNote(tester.element(find.byType(GameTitle)), title: 'Hello', message: 'Some longer text of the message');
      await tester.pumpAndSettle();
      collect();
      return rects;
    }

    final notebook = await layout(GameTheme.notebook);
    expect(notebook.length, greaterThan(20));
    for (final theme in GameTheme.values.skip(1)) {
      expect(await layout(theme), notebook, reason: theme.label);
    }
  });

  testWidgets('wynik meczu ma kolory graczy w każdym motywie, także pisany kredą', (tester) async {
    for (final theme in GameTheme.values) {
      final p = paletteOf(theme);
      await tester.pumpWidget(MaterialApp(
          theme: gameThemeData(theme),
          home: const Material(
              child: MatchTopBar(myScore: 15, theirScore: 68, label: '0:18', rivalAvatar: SizedBox(), rivalName: 'Bot'))));
      await tester.pumpAndSettle();
      final colors = <String, int>{};
      // Styl po złożeniu z rodzicem, bo to on trafia na ekran: pędzel wygrywa z kolorem.
      void collect(InlineSpan span, TextStyle? parent) {
        if (span is! TextSpan) return;
        final style = parent?.merge(span.style) ?? span.style;
        if (span.text != null) colors[span.text!] = (style!.foreground?.color ?? style.color!).toARGB32();
        for (final child in span.children ?? const <InlineSpan>[]) {
          collect(child, style);
        }
      }

      for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
        collect(text.text, null);
      }
      expect(colors['15'], p.inkA.toARGB32(), reason: theme.label);
      expect(colors['68'], p.inkB.toARGB32(), reason: theme.label);
    }
  });

  testWidgets('odliczanie rysuje się w każdym motywie', (tester) async {
    for (final theme in GameTheme.values) {
      for (final left in [2900, 2400, 1500, 200]) {
        await tester.pumpWidget(MaterialApp(theme: gameThemeData(theme), home: DoodleCountdown(leftMs: left)));
        expect(tester.takeException(), isNull);
      }
    }
  });
}
