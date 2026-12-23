// Materiał, na którym rysuje się gra: kartka zeszytu, szkolna tablica albo deski. Same proste kształty, bez rozmycia
// i obrazków; rysuje się raz na rozmiar ekranu.

import 'dart:math';

import 'package:flutter/material.dart';

import '../net/cosmetics.dart';
import 'palette.dart';

/// Tło ekranu bez linii. [paper] to kolor kartki, gdy w motywie jest inna niż zwykła.
void paintSurface(Canvas canvas, Size size, GamePalette palette, {Color? paper}) {
  final all = Offset.zero & size;
  canvas.drawRect(all, Paint()..color = paper ?? palette.paper);
  switch (palette.theme) {
    case GameTheme.notebook:
      break;
    case GameTheme.chalkboard:
      _chalkDust(canvas, size);
      _woodFrame(canvas, all, palette.frame);
    case GameTheme.wood:
      _planks(canvas, size);
  }
}

/// Tło małej próbki planszy: kolor motywu, a w deskach także słoje, bo sam beż wygląda jak papier.
void paintSwatch(Canvas canvas, Size size, GamePalette palette) {
  canvas.drawRect(Offset.zero & size, Paint()..color = palette.paper);
  if (palette.theme == GameTheme.wood) _planks(canvas, size);
}

/// Smugi startej kredy. Stałe ziarno: zawsze w tych samych miejscach. Są blade, żeby nie psuć kontrastu tekstu.
void _chalkDust(Canvas canvas, Size size) {
  final rnd = Random(4);
  for (var k = 0; k < 9; k++) {
    // Jedno pociągnięcie gąbką: pas równoległych, nierównych kresek, trochę ukośny.
    final length = size.width * (0.45 + rnd.nextDouble() * 0.5);
    final center = Offset(rnd.nextDouble() * size.width, (k + rnd.nextDouble()) / 9 * size.height);
    final sweep = Path();
    for (var i = 0; i < 12; i++) {
      final y = (i - 6) * 5.0;
      final from = -length / 2 + rnd.nextDouble() * length * 0.25;
      final to = length / 2 - rnd.nextDouble() * length * 0.25;
      sweep
        ..moveTo(from, y)
        ..quadraticBezierTo(0, y - 10, to, y);
    }
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(-0.35 + rnd.nextDouble() * 0.3)
      ..drawPath(
          sweep,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.012 + rnd.nextDouble() * 0.012)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 3 + rnd.nextDouble() * 3)
      ..restore();
  }
}

/// Drewniana rama przy krawędzi ekranu, pod całą treścią.
void _woodFrame(Canvas canvas, Rect all, double width) {
  final inner = all.deflate(width);
  canvas.drawDRRect(RRect.fromRectAndRadius(all, Radius.zero), RRect.fromRectAndRadius(inner, const Radius.circular(3)),
      Paint()..color = const Color(0xFF9A6B42));
  void line(double at, Color color) => canvas.drawRect(
      all.deflate(at),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1);
  line(1.5, const Color(0xFFB98A5C)); // słój
  line(width - 0.5, const Color(0xFF5E3F25)); // cień przy tablicy
}

const _plankHeight = 100.0;
const _firstSeam = 62.0; // pierwsza deska jest ucięta, jakby stół ciągnął się dalej

/// Grubość szczeliny między deskami.
const seamWidth = 1.2;

/// Górne krawędzie szczelin między deskami.
List<double> plankSeams(double height) => [for (var y = _firstSeam; y < height; y += _plankHeight) y];

const _grainTones = [Color(0xFFD9B27B), Color(0xFFD4AA70)];

/// Poziome deski ze słojami i sękami. Stałe ziarno: zawsze te same. Słoje są tylko trochę ciemniejsze od deski,
/// żeby nie psuć kontrastu tekstu ani nie mylić się z kratką, i kryjące: tam, gdzie się stykają, tło nie ciemnieje.
void _planks(Canvas canvas, Size size) {
  const tones = [Color(0xFFE2BD88), Color(0xFFE7C595), Color(0xFFDFB981), Color(0xFFE9C99B)];
  final rnd = Random(9);
  final seams = plankSeams(size.height);
  for (var k = 0; k <= seams.length; k++) {
    final top = k == 0 ? _firstSeam - _plankHeight : seams[k - 1];
    final plank = Rect.fromLTWH(0, top, size.width, _plankHeight);
    canvas
      ..save()
      ..clipRect(plank)
      ..drawRect(plank, Paint()..color = tones[k % tones.length]);
    _grain(canvas, plank, rnd, knot: k.isOdd);
    canvas.restore();
  }
  for (final y in seams) {
    canvas.drawRect(Rect.fromLTWH(0, y, size.width, seamWidth), Paint()..color = const Color(0xFFC79A63));
  }
}

/// Słoje jednej deski: faliste linie, które opływają sęk.
void _grain(Canvas canvas, Rect plank, Random rnd, {required bool knot}) {
  final at = Offset(plank.width * (0.15 + rnd.nextDouble() * 0.7), plank.top + plank.height * (0.35 + rnd.nextDouble() * 0.3));
  final phase = rnd.nextDouble() * 2 * pi;
  final length = 90 + rnd.nextDouble() * 60;
  final pen = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  for (var y = plank.top + 4; y < plank.bottom; y += 5 + rnd.nextDouble() * 6) {
    final away = y - at.dy;
    final push = knot ? away.sign * 13 * exp(-away.abs() / 22) : 0.0;
    final line = Path();
    for (var x = -10.0; x <= plank.width + 10; x += 10) {
      final near = (x - at.dx) / 34;
      final dy = 2.4 * sin(x / length * 2 * pi + phase + y / 40) + push * exp(-near * near);
      x < 0 ? line.moveTo(x, y + dy) : line.lineTo(x, y + dy);
    }
    canvas.drawPath(
        line,
        pen
          ..color = _grainTones[rnd.nextInt(2)]
          ..strokeWidth = 0.8 + rnd.nextDouble() * 1.6);
  }
  if (!knot) return;
  // Sęk: spłaszczone kręgi, ciemniejszy środek.
  final center = Rect.fromCenter(center: at, width: 20, height: 11);
  canvas.drawOval(center, Paint()..color = _grainTones[0]);
  for (final grow in const [0.0, 3.5]) {
    canvas.drawOval(
        center.inflate(grow),
        pen
          ..color = _grainTones[1]
          ..strokeWidth = 1.4);
  }
}
