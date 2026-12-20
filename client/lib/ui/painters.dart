// Wspólne rysowanie: plansza w kratkę i zaciskający się okrąg Momentu.

import 'dart:math';

import 'package:flutter/material.dart';

import '../game/board.dart';

const inkA = Color(0xFF1E4FD8); // niebieski długopis
const inkB = Color(0xFFD62828); // czerwony długopis
const paper = Color(0xFFFDFBF3);

/// Okrąg „ołówkiem”, który zaciska się na przycisku. Idealny tap: gdy dotknie obwódki.
class MomentRingPainter extends CustomPainter {
  MomentRingPainter({required this.progress, required this.power, this.faint = false});

  final double? progress;
  final int power;

  /// Zapowiedź: blady okrąg, jeszcze się nie zaciska.
  final bool faint;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress;
    if (p == null) return;
    final c = size.center(Offset.zero);
    const buttonR = 45.0;
    final maxR = size.width / 2;
    final r = maxR - (maxR - buttonR) * p;
    final pencil = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = power > 1 ? 5 : 3
      ..color = (power > 1 ? const Color(0xFFB8860B) : Colors.black54).withValues(alpha: faint ? 0.3 : 1);
    canvas.drawCircle(c, r, pencil);
  }

  @override
  bool shouldRepaint(MomentRingPainter old) => old.progress != progress || old.faint != faint;
}

class BoardPainter extends CustomPainter {
  BoardPainter(this.board, {this.me = playerA});

  final Board board;

  /// Strona gracza: jego kratki są niebieskie, a jego baza zawsze na dole (plansza obrócona o 180° dla B).
  final int me;

  @override
  void paint(Canvas canvas, Size size) {
    final cw = size.width / board.w;
    final ch = size.height / board.h;
    final grid = Paint()
      ..color = const Color(0xFF9CC3E6)
      ..strokeWidth = 1;

    for (var y = 0; y < board.h; y++) {
      for (var x = 0; x < board.w; x++) {
        final owner = board.cells[y * board.w + x];
        if (owner == empty) continue;
        final flip = me == playerB;
        final sx = flip ? board.w - 1 - x : x;
        final sy = flip ? board.h - 1 - y : y;
        final rect = Rect.fromLTWH(sx * cw + 2, sy * ch + 2, cw - 4, ch - 4);
        final isBase = board.bases.values.contains(Point(x, y));
        final color = owner == me ? inkA : inkB;
        canvas.drawRect(rect, Paint()..color = color.withValues(alpha: isBase ? 1 : 0.75));
      }
    }
    for (var x = 0; x <= board.w; x++) {
      canvas.drawLine(Offset(x * cw, 0), Offset(x * cw, size.height), grid);
    }
    for (var y = 0; y <= board.h; y++) {
      canvas.drawLine(Offset(0, y * ch), Offset(size.width, y * ch), grid);
    }
  }

  @override
  bool shouldRepaint(BoardPainter old) => true;
}
