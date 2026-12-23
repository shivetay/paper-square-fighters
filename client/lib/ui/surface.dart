// Materiał, na którym rysuje się gra: kartka zeszytu, szkolna tablica, deski albo mur. Same proste kształty, bez rozmycia
// i obrazków; rysuje się raz na rozmiar ekranu.

import 'dart:math';

import 'package:flutter/material.dart';

import '../net/cosmetics.dart';
import 'palette.dart';

/// Odstęp kratki tła i położenie marginesu (w dp).
const gridStep = 24.0;
const marginX = 40.0;

/// Kratka co [gridStep] i podwójna linia marginesu.
void paintRuling(Canvas canvas, Size size, GamePalette palette) {
  final grid = Paint()
    ..color = palette.gridLine
    ..strokeWidth = 1;
  for (var x = gridStep; x < size.width; x += gridStep) {
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
  }
  for (var y = gridStep; y < size.height; y += gridStep) {
    canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
  }
  final margin = Paint()
    ..color = palette.marginLine
    ..strokeWidth = 1.5;
  canvas.drawLine(const Offset(marginX, 0), Offset(marginX, size.height), margin);
  canvas.drawLine(const Offset(marginX + 3, 0), Offset(marginX + 3, size.height), margin);
}

/// Tło ekranu bez linii. [paper] to kolor kartki, gdy w motywie jest inna niż zwykła.
void paintSurface(Canvas canvas, Size size, GamePalette palette, {Color? paper}) {
  final all = Offset.zero & size;
  canvas.drawRect(all, Paint()..color = paper ?? palette.paper);
  switch (palette.theme) {
    case GameTheme.notebook:
      break;
    case GameTheme.chalkboard:
      _chalkDust(canvas, size);
      paintWoodFrame(canvas, all, palette.frame);
    case GameTheme.wood:
      _planks(canvas, size);
    case GameTheme.brick:
      _bricks(canvas, size);
      _chalkDust(canvas, size, strength: 1.2);
  }
}

/// Pole gry na murze: ciemna farba, jak zamalowana pod tablicę plama. Fugi ledwo spod niej widać, więc nie mylą się
/// z kratkami. W innych motywach nic nie rysuje.
void paintField(Canvas canvas, Rect field, GamePalette palette) {
  if (palette.theme == GameTheme.brick) canvas.drawRect(field, Paint()..color = palette.paper.withValues(alpha: 0.72));
}

/// Tło małej próbki planszy: kolor motywu, a w deskach i na murze także materiał, bo sam kolor nic nie mówi.
void paintSwatch(Canvas canvas, Size size, GamePalette palette) {
  canvas.drawRect(Offset.zero & size, Paint()..color = palette.paper);
  if (palette.theme == GameTheme.wood) _planks(canvas, size);
  if (palette.theme == GameTheme.brick) _bricks(canvas, size);
}

/// Smugi startej kredy. Stałe ziarno: zawsze w tych samych miejscach. Są blade, żeby nie psuć kontrastu tekstu.
void _chalkDust(Canvas canvas, Size size, {double strength = 1}) {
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
            ..color = Colors.white.withValues(alpha: (0.012 + rnd.nextDouble() * 0.012) * strength)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 3 + rnd.nextDouble() * 3)
      ..restore();
  }
}

/// Drewniana rama wzdłuż brzegu [all]: przy krawędzi ekranu i wokół małej tabliczki.
void paintWoodFrame(Canvas canvas, Rect all, double width) {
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
    paintGrain(canvas, plank, rnd, knot: k.isOdd);
    canvas.restore();
  }
  for (final y in seams) {
    canvas.drawRect(Rect.fromLTWH(0, y, size.width, seamWidth), Paint()..color = const Color(0xFFC79A63));
  }
}

/// Słoje jednej deski: faliste linie, które opływają sęk.
void paintGrain(Canvas canvas, Rect plank, Random rnd, {required bool knot, List<Color> tones = _grainTones}) {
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
          ..color = tones[rnd.nextInt(2)]
          ..strokeWidth = 0.8 + rnd.nextDouble() * 1.6);
  }
  if (!knot) return;
  // Sęk: spłaszczone kręgi, ciemniejszy środek.
  final center = Rect.fromCenter(center: at, width: 20, height: 11);
  canvas.drawOval(center, Paint()..color = tones[0]);
  for (final grow in const [0.0, 3.5]) {
    canvas.drawOval(
        center.inflate(grow),
        pen
          ..color = tones[1]
          ..strokeWidth = 1.4);
  }
}

const _brickSize = Size(64, 24);

/// Szerokość fugi.
const _joint = 2.5;

/// Mur w zwykłym wiązaniu: co drugi rząd przesunięty o pół cegły. Stałe ziarno: zawsze te same odcienie i odpryski.
/// Fugi są ciemne, a kreda jasna, więc fugi nie udają kratki.
void _bricks(Canvas canvas, Size size) {
  const tones = [Color(0xFF5A3229), Color(0xFF532D27), Color(0xFF5B352A), Color(0xFF502F26), Color(0xFF57342B)];
  const joint = Color(0xFF3B2520);
  final rnd = Random(3);
  final Size(width: w, height: h) = _brickSize;
  canvas
    ..save()
    ..clipRect(Offset.zero & size)
    ..drawRect(Offset.zero & size, Paint()..color = joint);
  // Pół rzędu w górę: linie zeszytu co 24 dp idą wtedy środkiem cegieł, a nie po fugach.
  for (var row = 0; row * h - h / 2 < size.height; row++) {
    for (var x = row.isEven ? 0.0 : -w / 2; x < size.width; x += w) {
      final brick = Rect.fromLTWH(x, row * h - h / 2, w, h).deflate(_joint / 2);
      canvas.drawRRect(
          RRect.fromRectAndRadius(brick, const Radius.circular(1.5)), Paint()..color = tones[rnd.nextInt(tones.length)]);
      if (rnd.nextInt(7) == 0) _chip(canvas, brick, rnd, joint);
    }
  }
  canvas.restore();
}

/// Odprysk na dolnej albo górnej krawędzi cegły.
void _chip(Canvas canvas, Rect brick, Random rnd, Color color) {
  final top = rnd.nextBool();
  final y = top ? brick.top : brick.bottom;
  final x = brick.left + 6 + rnd.nextDouble() * (brick.width - 20);
  final deep = (3 + rnd.nextDouble() * 3) * (top ? 1 : -1);
  canvas.drawPath(
      Path()
        ..moveTo(x, y)
        ..lineTo(x + 2, y + deep * 0.7)
        ..lineTo(x + 5, y + deep)
        ..lineTo(x + 8, y + deep * 0.4)
        ..lineTo(x + 10, y)
        ..close(),
      Paint()..color = color);
}
