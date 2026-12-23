// Materiał, na którym rysuje się gra: kartka zeszytu albo szkolna tablica. Same proste kształty, bez rozmycia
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
  }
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
