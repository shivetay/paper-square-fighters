// Materiał, z którego jest zrobiony motyw: z czego są okna, przyciski i awatary i jaki ślad zostawia kreska.
// Tło ekranu jest w surface.dart. Widgety i paintery biorą materiał z `palette.material` i nie pytają o motyw.
//
// Faktury powstają raz, ze stałego ziarna, i wracają jako ImageShader. Rysowanie nie losuje nic w klatce.

import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../net/cosmetics.dart';
import 'palette.dart';
import 'surface.dart';

/// Pióro jednego rysunku. Rysunek może zmieniać grubość [line]; każdy przebieg dostaje świeże pióro.
class Pen {
  Pen(this.line, this.fill, this.erase);

  final Paint line;
  final Paint fill;

  /// Zamazuje to, co już narysowane, jakby zostało samo podłoże.
  final Paint erase;
}

abstract class ThemeMaterial {
  const ThemeMaterial(this.palette);

  final GamePalette palette;

  /// Okno na całym [size]: kartka, deska albo tabliczka. Treść okna zaczyna się ok. 24 dp od góry.
  void panel(Canvas canvas, Size size, int seed);

  /// Podkład awatara.
  void disc(Canvas canvas, Offset center, double radius);

  /// Wypełnienie przycisku, dymka albo pola. [seed] przesuwa fakturę, żeby sąsiednie pola nie były takie same.
  void fill(Canvas canvas, Path shape, Color color, {int seed = 0}) => canvas.drawPath(shape, Paint()..color = color);

  /// Pogrubienie kartonika (nie przycisku) w pasie 3 dp wokół ramki. Zwraca false, gdy kartonik ma zwykły cień.
  bool cardEdge(Canvas canvas, Size size) => false;

  /// Faktura na już pomalowanym kształcie (przycisk TAP).
  void texture(Canvas canvas, Path shape) {}

  /// Rysunek w kolorze [ink]. [draw] może zostać wywołane więcej niż raz. [scale]: skala płótna, żeby ślad kreski
  /// był tej samej wielkości na małym i dużym rysunku. [erases]: obszar rysunku, który używa [Pen.erase].
  void sketch(Canvas canvas, Color ink, void Function(Pen pen) draw, {double scale = 1, Rect? erases}) =>
      draw(_pen(ink, Paint()..color = palette.paper));

  /// Duży napis (od ok. 26 dp). Mniejszy tekst jest zawsze gładki, bo faktura psuje jego czytelność.
  TextStyle big(TextStyle style) => style;

  /// Ikona Material śladem tego materiału.
  Widget icon(IconData icon, Color color, double? size) => Icon(icon, color: color, size: size);
}

Pen _pen(Color ink, Paint erase, [ui.Shader? shader]) => Pen(
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = ink
      ..shader = shader,
    Paint()
      ..color = ink
      ..shader = shader,
    erase);

extension PaletteMaterial on GamePalette {
  ThemeMaterial get material => _materials[theme]!;
}

final _materials = {
  for (final t in GameTheme.values)
    t: switch (t) {
      GameTheme.notebook => _Paper(paletteOf(t)),
      GameTheme.wood => _Wood(paletteOf(t)),
      GameTheme.chalkboard || GameTheme.brick => _Slate(paletteOf(t)),
    },
};

/// Kartka w kratkę wydarta z zeszytu i gładki długopis.
class _Paper extends ThemeMaterial {
  const _Paper(super.palette);

  Path _outline(Size size, int seed) {
    final rng = Random(seed);
    const top = 14.0;
    final path = Path()..moveTo(0, size.height);
    path.lineTo(0, top + rng.nextDouble() * 6);
    // Poszarpana krawędź: drobne, nieregularne ząbki.
    for (var x = 0.0; x < size.width; x += 5 + rng.nextDouble() * 6) {
      path.lineTo(x, top - 6 + rng.nextDouble() * 12);
    }
    path
      ..lineTo(size.width, top + rng.nextDouble() * 6)
      ..lineTo(size.width, size.height)
      ..close();
    return path;
  }

  @override
  void panel(Canvas canvas, Size size, int seed) {
    final outline = _outline(size, seed);
    canvas.drawShadow(outline, Colors.black, 6, false);
    canvas.drawPath(outline, Paint()..color = palette.paper);
    canvas.save();
    canvas.clipPath(outline);
    paintRuling(canvas, size, palette);
    canvas.restore();
    // Lekko szara linia wzdłuż rozdarcia, jak włókna papieru.
    canvas.drawPath(
        outline,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.black12);
  }

  @override
  void disc(Canvas canvas, Offset center, double radius) =>
      canvas.drawCircle(center, radius, Paint()..color = palette.paper);
}

/// Deski: okna i przyciski ze słojami, a rysunek wyryty, czyli ciemny rowek z jasną krawędzią z prawej u dołu.
class _Wood extends ThemeMaterial {
  const _Wood(super.palette);

  static const _light = Color(0xFFFFF4DA);
  static const _side = Color(0xFFB58650);
  static const _cut = Color(0xFF8F6335);
  static const _depth = 0.9;

  @override
  void panel(Canvas canvas, Size size, int seed) {
    // Lico deski, a pod nim jej grubość.
    final face = RRect.fromLTRBR(0, 8, size.width, size.height - 4, const Radius.circular(5));
    final side = face.shift(const Offset(0, 4));
    canvas
      ..drawShadow(Path()..addRRect(side), Colors.black, 6, false)
      ..drawRRect(side, Paint()..color = _side);
    fill(canvas, Path()..addRRect(face), palette.paper, seed: seed);
    canvas.drawRRect(
        face.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = _cut.withValues(alpha: 0.7));
    for (final x in [12.0, size.width - 12]) {
      _screw(canvas, Offset(x, 19), seed + x.toInt());
    }
  }

  void _screw(Canvas canvas, Offset at, int seed) {
    final slot = Offset.fromDirection(seed * 0.7, 2.4);
    canvas
      ..drawCircle(at + const Offset(0.6, 0.8), 3.8, Paint()..color = _cut)
      ..drawCircle(at, 3.4, Paint()..color = const Color(0xFFC9C2B6))
      ..drawLine(
          at - slot,
          at + slot,
          Paint()
            ..strokeWidth = 1.2
            ..color = const Color(0xFF5D5346));
  }

  @override
  void disc(Canvas canvas, Offset center, double radius) {
    canvas
      ..drawCircle(center + const Offset(1.5, 2), radius, Paint()..color = _side)
      ..drawCircle(center, radius, _board(palette.paper));
  }

  @override
  void fill(Canvas canvas, Path shape, Color color, {int seed = 0}) {
    final shift = Offset(seed * 47 % 280, seed * 31 % 170);
    canvas
      ..save()
      ..translate(-shift.dx, -shift.dy)
      ..drawPath(shape.shift(shift), _board(color))
      ..restore();
  }

  @override
  void texture(Canvas canvas, Path shape) => canvas.drawPath(shape, _board(const Color(0x00000000)));

  @override
  void sketch(Canvas canvas, Color ink, void Function(Pen pen) draw, {double scale = 1, Rect? erases}) {
    canvas
      ..save()
      ..translate(_depth / scale, _depth / scale);
    draw(_pen(_light.withValues(alpha: ink.a * 0.9), Paint()..color = Colors.transparent));
    canvas.restore();
    draw(_pen(ink, _board(palette.paper)));
  }

  @override
  TextStyle big(TextStyle style) =>
      style.copyWith(shadows: const [Shadow(color: _light, offset: Offset(_depth, _depth))]);

  @override
  Widget icon(IconData icon, Color color, double? size) => Icon(icon,
      color: color, size: size, shadows: const [Shadow(color: _light, offset: Offset(_depth, _depth))]);

  Paint _board(Color base) => Paint()..shader = _textures.of('board', base, 1, _paintBoard, const Size(340, 220));

  /// Deska w kolorze [base], także pomalowana: słoje są o stopień ciemniejsze od farby.
  static void _paintBoard(Canvas canvas, Size size, Color base) {
    canvas.drawRect(Offset.zero & size, Paint()..color = base);
    final rnd = Random(21);
    const brown = Color(0xFF8A5520);
    final tones = [Color.lerp(base, brown, 0.1)!, Color.lerp(base, brown, 0.17)!];
    for (var y = 0.0; y < size.height; y += 110) {
      paintGrain(canvas, Rect.fromLTWH(0, y, size.width, 110), rnd, knot: y > 0, tones: tones);
    }
  }
}

/// Tabliczka szkolna w drewnianej ramce i kreda: ziarnista kreska, bez podkładu pod rysunkiem.
class _Slate extends ThemeMaterial {
  const _Slate(super.palette);

  @override
  void panel(Canvas canvas, Size size, int seed) {
    final all = Rect.fromLTRB(0, 8, size.width, size.height);
    canvas.drawShadow(Path()..addRRect(RRect.fromRectAndRadius(all, const Radius.circular(3))), Colors.black, 6, false);
    canvas.drawRect(all.deflate(2), Paint()..color = palette.paper);
    paintWoodFrame(canvas, all, 6);
  }

  /// Rysunek leży wprost na tablicy albo murze; [Pen.erase] odsłania tło.
  @override
  void disc(Canvas canvas, Offset center, double radius) {}

  @override
  void fill(Canvas canvas, Path shape, Color color, {int seed = 0}) => canvas.drawPath(
      shape,
      color == palette.paper
          ? (Paint()..color = color)
          : (Paint()..shader = _textures.of('rubbed', color, 1, _paintRubbed, const Size(420, 100))));

  @override
  bool cardEdge(Canvas canvas, Size size) {
    paintWoodFrame(canvas, Offset.zero & size, 3.5);
    return true;
  }

  @override
  void sketch(Canvas canvas, Color ink, void Function(Pen pen) draw, {double scale = 1, Rect? erases}) {
    final erase = Paint()..color = palette.paper;
    if (erases != null) {
      // Osobna warstwa tylko dla awatarów, bo tylko one coś wymazują.
      canvas.saveLayer(erases, Paint());
      erase.blendMode = BlendMode.clear;
    }
    // Na małym rysunku ziarno też jest trochę drobniejsze: cienka kreska nie może się rwać.
    draw(_pen(ink, erase, _chalk(ink, sqrt(scale))));
    if (erases != null) canvas.restore();
  }

  static final _bigInk = <Color, Paint>{};

  /// Ten sam obiekt dla tego samego koloru: nowy przy każdym build() wymuszałby układanie tekstu od nowa.
  @override
  TextStyle big(TextStyle style) {
    final color = style.color!;
    return style.copyWith(foreground: _bigInk[color] ??= Paint()
      ..color = color
      ..shader = _chalk(color, 1));
  }

  @override
  Widget icon(IconData icon, Color color, double? size) => ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (_) => _chalk(Colors.white, 1),
      child: Icon(icon, color: color, size: size));

  static ui.Shader _chalk(Color ink, double scale) =>
      _textures.of('chalk', ink.withValues(alpha: 1), scale, _paintChalk, const Size(96, 96));

  /// Kreda w kolorze [ink] z drobnymi dziurkami, przez które widać tablicę.
  static void _paintChalk(Canvas canvas, Size size, Color ink) {
    canvas.drawRect(Offset.zero & size, Paint()..color = ink);
    final rnd = Random(8);
    for (final (alpha, count, width) in const [(0.35, 1500, 1.3), (0.6, 1100, 0.9), (0.9, 500, 0.8)]) {
      canvas.drawPoints(
          ui.PointMode.points,
          [for (var i = 0; i < count; i++) Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height)],
          Paint()
            ..blendMode = BlendMode.dstOut
            ..color = Colors.black.withValues(alpha: alpha)
            ..strokeCap = StrokeCap.round
            ..strokeWidth = width);
    }
  }

  /// Pole zamalowane bokiem kredy: ukośne pociągnięcia w dwóch odcieniach, kryjące, żeby napis był czytelny.
  static void _paintRubbed(Canvas canvas, Size size, Color color) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    final rnd = Random(6);
    for (var x = -size.height; x < size.width; x += 2 + rnd.nextDouble() * 5) {
      canvas.drawLine(
          Offset(x, size.height),
          Offset(x + size.height, 0),
          Paint()
            ..strokeWidth = 0.8 + rnd.nextDouble() * 1.6
            ..color = Color.lerp(color, rnd.nextBool() ? Colors.white : const Color(0xFF5A4A20), 0.1)!);
    }
  }
}

final _textures = _Textures();

/// Gotowe faktury: obraz na kolor, shader na kolor i skalę. Kolorów i rozmiarów jest kilkanaście, więc nic nie wypada.
class _Textures {
  static const _density = 2.0;
  final _images = <(String, Color), ui.Image>{};
  final _shaders = <(String, Color, double), ui.Shader>{};

  ui.Shader of(String kind, Color color, double scale, void Function(Canvas, Size, Color) paint, Size size) =>
      _shaders[(kind, color, scale)] ??= ui.ImageShader(
          _images[(kind, color)] ??= _draw(color, paint, size),
          TileMode.mirror,
          TileMode.mirror,
          Matrix4.diagonal3Values(1 / _density / scale, 1 / _density / scale, 1).storage,
          filterQuality: FilterQuality.medium);

  static ui.Image _draw(Color color, void Function(Canvas, Size, Color) paint, Size size) {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder)..scale(_density), size, color);
    final picture = recorder.endRecording();
    final image = picture.toImageSync((size.width * _density).toInt(), (size.height * _density).toInt());
    picture.dispose();
    return image;
  }
}

/// Okno z materiału motywu; to samo miejsce na treść w każdym motywie.
class PanelPainter extends CustomPainter {
  const PanelPainter({required this.seed, required this.palette});

  final int seed;
  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) => palette.material.panel(canvas, size, seed);

  @override
  bool shouldRepaint(PanelPainter old) => old.seed != seed || old.palette != palette;
}

/// Prostokątne pole z materiału motywu, np. para w drabince.
class FillPainter extends CustomPainter {
  const FillPainter({required this.seed, required this.palette});

  final int seed;
  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) =>
      palette.material.fill(canvas, Path()..addRect(Offset.zero & size), palette.paper, seed: seed);

  @override
  bool shouldRepaint(FillPainter old) => old.seed != seed || old.palette != palette;
}

/// Ikona Material śladem materiału motywu.
class InkIcon extends StatelessWidget {
  const InkIcon(this.icon, {super.key, required this.color, this.size});

  final IconData icon;
  final Color color;
  final double? size;

  @override
  Widget build(BuildContext context) => context.palette.material.icon(icon, color, size);
}
