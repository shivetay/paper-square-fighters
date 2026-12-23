// Kartki planszy (ADR 0022): papier i linie pod kratkami. Kolory graczy i rozmiar pola są zawsze te same.

import 'dart:math';

import 'package:flutter/material.dart';

import '../net/cosmetics.dart';
import 'notebook.dart';
import 'painters.dart';

/// Kolor papieru. Zawsze jasny, żeby czerwony i niebieski długopis były czytelne.
Color paperColor(BoardPaper p) => p == BoardPaper.cardboard ? const Color(0xFFF5ECDA) : paper;

/// Rysuje kartkę na całym [size]. Linie o kroku [step] (> 0) przechodzą przez [origin], czyli róg pola gry [field].
void paintBoardPaper(Canvas canvas, Size size, BoardPaper kind, Offset origin, double step, {Rect? field}) {
  final all = Offset.zero & size;
  canvas.drawRect(all, Paint()..color = paperColor(kind));
  void lines(Rect r, double every, Color color, {bool vertical = true, bool horizontal = true, double width = 1}) {
    final pen = Paint()
      ..color = color
      ..strokeWidth = width;
    if (vertical) {
      for (var x = origin.dx + ((r.left - origin.dx) / every).ceil() * every; x <= r.right; x += every) {
        canvas.drawLine(Offset(x, r.top), Offset(x, r.bottom), pen);
      }
    }
    if (horizontal) {
      for (var y = origin.dy + ((r.top - origin.dy) / every).ceil() * every; y <= r.bottom; y += every) {
        canvas.drawLine(Offset(r.left, y), Offset(r.right, y), pen);
      }
    }
  }

  switch (kind) {
    case BoardPaper.grid:
      lines(all, step, gridLine);
    case BoardPaper.lined:
      // Pionowe linie tylko w polu gry i bledsze: bez nich nie widać kratek do zdobycia.
      if (field != null) lines(field, step, gridLine.withValues(alpha: 0.55), horizontal: false);
      lines(all, step, const Color(0xFF9CC0E2), vertical: false, width: 1.3);
    case BoardPaper.millimeter:
      lines(all, step / 5, const Color(0xFFDDEEE4), width: 0.7);
      lines(all, step, const Color(0xFF8CC3A4));
    case BoardPaper.cardboard:
      // Włókna tektury: krótkie kreski, zawsze w tych samych miejscach.
      final rnd = Random(12);
      final fibre = Paint()
        ..color = const Color(0xFFDCC8A2)
        ..strokeWidth = 1.2;
      for (var k = 0; k < size.width * size.height / 900; k++) {
        final p = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
        canvas.drawLine(p, p + Offset(2 + rnd.nextDouble() * 5, rnd.nextDouble() * 3 - 1.5), fibre);
      }
      lines(all, step, const Color(0xFFCDB68C));
  }
}
