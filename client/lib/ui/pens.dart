// Style rysowania kratek (ADR 0023). Kolor zawsze należy do gracza, styl zmienia tylko kształt i ślad narzędzia.
// Każda kratka ma być czytelna jako zajęta, a rysunek mieści się w jej granicach.

import 'dart:math';

import 'package:flutter/material.dart';

import '../net/cosmetics.dart';
import 'notebook.dart';

/// Rysunek jednej kratki: kreski [stroke] o grubości [width] i zamalowane kształty [fill].
class CellDoodle {
  const CellDoodle(this.center, {this.stroke, this.fill, this.width = 0, this.alpha = 0.85, this.cap = StrokeCap.round});

  final Offset center;
  final Path? stroke;
  final Path? fill;
  final double width;
  final double alpha;
  final StrokeCap cap;

  /// [progress] < 1: kratka się dopisuje, kreska po kresce, a plamy rosną od środka.
  void paint(Canvas canvas, Color ink, {double opacity = 1, double progress = 1}) {
    final color = ink.withValues(alpha: alpha * opacity);
    if (fill case final shape?) {
      final paint = Paint()..color = color;
      if (progress < 1) {
        canvas
          ..save()
          ..translate(center.dx, center.dy)
          ..scale(progress)
          ..translate(-center.dx, -center.dy)
          ..drawPath(shape, paint)
          ..restore();
      } else {
        canvas.drawPath(shape, paint);
      }
    }
    if (stroke case final lines?) {
      canvas.drawPath(
          progress < 1 ? partialPath(lines, progress) : lines,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = width
            ..strokeCap = cap
            ..strokeJoin = StrokeJoin.round);
    }
  }
}

/// Rysunki kratek liczone raz dla danego rozmiaru pola, a nie co klatkę.
class DoodleCache {
  Rect? _field;
  final Map<(CellPen, int), CellDoodle> _doodles = {};

  CellDoodle cell(CellPen pen, Rect field, double cell, int x, int y, int w) {
    if (field != _field) {
      _field = field;
      _doodles.clear();
    }
    return _doodles.putIfAbsent((pen, y * w + x),
        () => cellDoodle(pen, Rect.fromLTWH(field.left + x * cell, field.top + y * cell, cell, cell), x * 131 + y * 17));
  }
}

/// Rysunek kratki [r]. Ten sam [seed] daje zawsze ten sam kształt.
CellDoodle cellDoodle(CellPen pen, Rect r, int seed) {
  final cell = r.width;
  final rnd = Random(seed + 7);
  final thin = max(1.4, cell * 0.085);
  // Krzywy kwadrat wokół wzoru, żeby kratka czytała się jako kwadrat, a nie luźny znak.
  Path outline() => wobblyRect(r.deflate(cell * 0.09), seed, amp: max(0.6, cell * 0.03));
  return switch (pen) {
    CellPen.hatch => CellDoodle(r.center,
        stroke: outline()..addPath(hatchPath(r.deflate(cell * 0.16), rnd, cell), Offset.zero), width: thin),
    CellPen.splat => CellDoodle(r.center, fill: _splat(r, rnd)),
    CellPen.highlighter => CellDoodle(r.center,
        stroke: _highlighter(r, rnd), width: cell * 0.34, alpha: 0.5, cap: StrokeCap.butt),
    CellPen.crayon => CellDoodle(r.center, stroke: _crayon(r.deflate(cell * 0.13), rnd), width: cell * 0.12, alpha: 0.7),
    CellPen.dots => CellDoodle(r.center, stroke: outline(), fill: _dots(r, rnd), width: thin),
    CellPen.crosses => CellDoodle(r.center,
        stroke: outline()..addPath(_cross(r.deflate(cell * 0.27), rnd), Offset.zero), width: max(1.6, cell * 0.11)),
    CellPen.spiral => CellDoodle(r.center, stroke: _spiral(r, rnd), width: max(1.6, cell * 0.1)),
  };
}

/// Zygzak ukośnych kresek przez prostokąt [r], jak zamalowywanie długopisem jednym pociągnięciem.
Path hatchPath(Rect r, Random rnd, double cell) {
  final step = max(3.0, cell / 4.2);
  double j() => (rnd.nextDouble() - 0.5) * cell * 0.08;
  final path = Path();
  var first = true;
  var up = true;
  for (var d = step * (0.3 + rnd.nextDouble() * 0.4); d < r.width + r.height; d += step) {
    final (a, b) = _diagonal(r, d);
    final from = up ? a : b;
    final to = up ? b : a;
    if (first) {
      path.moveTo(from.dx + j(), from.dy + j());
      first = false;
    } else {
      path.lineTo(from.dx + j(), from.dy + j());
    }
    path.lineTo(to.dx + j(), to.dy + j());
    up = !up;
  }
  return path;
}

/// Końce przekątnej x + y = [d] (w układzie prostokąta, od lewego dolnego do prawego górnego rogu):
/// na lewej lub dolnej krawędzi i na górnej lub prawej.
(Offset, Offset) _diagonal(Rect r, double d) => (
      Offset(r.left + max(0, d - r.height), r.bottom - min(d, r.height)),
      Offset(r.left + min(d, r.width), r.bottom - max(0, d - r.width)),
    );

/// Plama farby z wypustkami i kropelkami w dwóch rogach.
Path _splat(Rect r, Random rnd) {
  final s = r.width;
  const lobes = 7;
  final turn = rnd.nextDouble() * 2 * pi;
  final points = [
    for (var k = 0; k < lobes * 2; k++)
      r.center +
          Offset.fromDirection(
              turn + k * pi / lobes, s * (k.isEven ? 0.47 + rnd.nextDouble() * 0.05 : 0.33 + rnd.nextDouble() * 0.05)),
  ];
  // Punkty są punktami kontrolnymi, a krzywa idzie przez środki boków, więc brzeg jest gładki.
  Offset mid(int k) => (points[k % points.length] + points[(k + 1) % points.length]) / 2;
  final path = Path()..moveTo(mid(0).dx, mid(0).dy);
  for (var k = 1; k <= points.length; k++) {
    final c = points[k % points.length];
    path.quadraticBezierTo(c.dx, c.dy, mid(k).dx, mid(k).dy);
  }
  final corner = rnd.nextInt(4);
  for (final (i, size) in const [(0, 0.075), (2, 0.05)]) {
    final a = pi / 4 + (corner + i) * pi / 2;
    path.addOval(Rect.fromCircle(center: r.center + Offset(cos(a).sign, sin(a).sign) * s * 0.41, radius: s * size));
  }
  return path;
}

/// Dwa szerokie pociągnięcia zakreślacza, jedno pod drugim.
Path _highlighter(Rect r, Random rnd) {
  final s = r.width;
  final path = Path();
  for (final y in const [0.3, 0.7]) {
    double j() => rnd.nextDouble() * s * 0.05;
    path
      ..moveTo(r.left + s * 0.06 + j(), r.top + s * y + j())
      ..lineTo(r.right - s * 0.06 - j(), r.top + s * y - j());
  }
  return path;
}

/// Gęste ukośne kreski z przerwami, w których prześwituje papier, jak wosk na chropowatej kartce.
Path _crayon(Rect r, Random rnd) {
  final step = r.width / 4.6;
  final path = Path();
  for (var d = step * 0.5; d < r.width + r.height; d += step) {
    final (a, b) = _diagonal(r, d);
    final length = (b - a).distance;
    var at = 0.0;
    while (at < length) {
      final end = min(length, at + r.width * (0.25 + rnd.nextDouble() * 0.45));
      final from = Offset.lerp(a, b, at / length)!, to = Offset.lerp(a, b, end / length)!;
      path
        ..moveTo(from.dx, from.dy)
        ..lineTo(to.dx, to.dy);
      at = end + r.width * 0.2;
    }
  }
  return path;
}

/// Pięć kropek jak na kostce do gry.
Path _dots(Rect r, Random rnd) {
  final s = r.width;
  final path = Path();
  for (final (x, y) in const [(0.0, 0.0), (-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)]) {
    double j() => (rnd.nextDouble() - 0.5) * s * 0.04;
    path.addOval(Rect.fromCircle(center: r.center + Offset(x * s * 0.2 + j(), y * s * 0.2 + j()), radius: s * 0.095));
  }
  return path;
}

Path _cross(Rect r, Random rnd) {
  double j() => (rnd.nextDouble() - 0.5) * r.width * 0.15;
  return Path()
    ..moveTo(r.left + j(), r.top + j())
    ..lineTo(r.right + j(), r.bottom + j())
    ..moveTo(r.right + j(), r.top + j())
    ..lineTo(r.left + j(), r.bottom + j());
}

/// Spirala od środka do brzegu kratki.
Path _spiral(Rect r, Random rnd) {
  const turns = 2.6, perTurn = 14;
  final start = rnd.nextDouble() * 2 * pi;
  final path = Path()..moveTo(r.center.dx, r.center.dy);
  const steps = turns * perTurn;
  for (var i = 1; i <= steps; i++) {
    final p = r.center + Offset.fromDirection(start + i / perTurn * 2 * pi, r.width * 0.44 * i / steps);
    path.lineTo(p.dx, p.dy);
  }
  return path;
}
