// Rysunki emotek (ADR 0022). Lista, teksty i kategorie są w net/cosmetics.dart.

import 'dart:math';

import 'package:flutter/material.dart';

import '../net/cosmetics.dart';
import 'materials.dart';
import 'notebook.dart';
import 'palette.dart';

/// Mała ikonka-bazgroł emotki.
class EmoteIcon extends StatelessWidget {
  const EmoteIcon(this.emote, {super.key, required this.color, this.size = 22});

  final Emote emote;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _EmoteIconPainter(emote, color, context.palette));
}

class _EmoteIconPainter extends CustomPainter {
  const _EmoteIconPainter(this.emote, this.color, this.palette);

  final Emote emote;
  final Color color;
  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    // Rysunek w układzie 40×40.
    final s = size.width / 40;
    canvas.scale(s);
    palette.material.sketch(canvas, color, (pen) => _draw(canvas, pen), scale: s);
  }

  void _draw(Canvas canvas, Pen pen) {
    final ink = pen.line..strokeWidth = 2.6;
    final fill = pen.fill;
    switch (emote) {
      case Emote.hello:
        // Machająca dłoń: dłoń, cztery palce, kciuk i kreski ruchu.
        canvas.drawPath(wobblyRect(const Rect.fromLTWH(11, 18, 16, 15), 3, amp: 0.8), ink);
        for (final x in [12.5, 17.0, 21.5, 26.0]) {
          canvas.drawLine(Offset(x, 18), Offset(x, x == 12.5 || x == 26 ? 11 : 8), ink);
        }
        canvas.drawLine(const Offset(11, 26), const Offset(6, 21), ink);
        canvas.drawArc(const Rect.fromLTWH(28, 6, 8, 10), -1.2, 1.4, false, ink);
        canvas.drawArc(const Rect.fromLTWH(31, 3, 8, 14), -1.2, 1.4, false, ink);
      case Emote.niceMove:
        // Kciuk w górę.
        canvas.drawPath(wobblyRect(const Rect.fromLTWH(7, 19, 7, 15), 8, amp: 0.6), ink);
        canvas.drawPath(
            Path()
              ..moveTo(14, 20)
              ..lineTo(19, 13)
              ..lineTo(20, 5)
              ..quadraticBezierTo(25, 5, 24, 13)
              ..lineTo(23, 17)
              ..lineTo(32, 17)
              ..quadraticBezierTo(35, 18, 33, 22)
              ..lineTo(31, 32)
              ..quadraticBezierTo(30, 34, 27, 34)
              ..lineTo(14, 33),
            ink);
      case Emote.oops:
        // Kropla potu.
        canvas.drawPath(
            Path()
              ..moveTo(20, 5)
              ..quadraticBezierTo(31, 19, 30, 25)
              ..arcToPoint(const Offset(10, 25), radius: const Radius.circular(10))
              ..quadraticBezierTo(9, 19, 20, 5)
              ..close(),
            ink);
        canvas.drawArc(const Rect.fromLTWH(14, 20, 8, 8), 1.8, 1.2, false, ink..strokeWidth = 2);
      case Emote.haha:
        // Śmiejąca się buzia: zmrużone oczy i otwarte usta.
        canvas.drawPath(wobblyOval(const Rect.fromLTWH(4, 4, 32, 32), 9), ink);
        canvas.drawPath(
            Path()
              ..moveTo(11, 17)
              ..lineTo(15, 14)
              ..lineTo(18, 17)
              ..moveTo(22, 17)
              ..lineTo(25, 14)
              ..lineTo(29, 17),
            ink);
        canvas.drawPath(
            Path()
              ..moveTo(12, 22)
              ..lineTo(28, 22)
              ..quadraticBezierTo(27, 31, 20, 31)
              ..quadraticBezierTo(13, 31, 12, 22)
              ..close(),
            fill);
      case Emote.fast:
        // Błyskawica.
        canvas.drawPath(
            Path()
              ..moveTo(24, 3)
              ..lineTo(10, 22)
              ..lineTo(19, 22)
              ..lineTo(15, 37)
              ..lineTo(30, 16)
              ..lineTo(21, 16)
              ..close(),
            ink);
      case Emote.gg:
        // Serce.
        canvas.drawPath(
            Path()
              ..moveTo(20, 34)
              ..cubicTo(4, 24, 3, 12, 11, 9)
              ..cubicTo(16, 7, 19, 11, 20, 14)
              ..cubicTo(21, 11, 24, 7, 29, 9)
              ..cubicTo(37, 12, 36, 24, 20, 34)
              ..close(),
            ink);
      case Emote.bringItOn:
        // Zaciśnięta pięść i kreski uderzenia.
        canvas.drawPath(wobblyRect(const Rect.fromLTWH(10, 14, 21, 17), 4, amp: 0.8), ink);
        for (final x in [15.5, 20.5, 25.5]) {
          canvas.drawLine(Offset(x, 14), Offset(x, 22), ink);
        }
        canvas.drawLine(const Offset(10, 24), const Offset(21, 25), ink);
        canvas.drawLine(const Offset(14, 31), const Offset(14, 37), ink);
        canvas.drawLine(const Offset(27, 31), const Offset(27, 37), ink);
        canvas.drawLine(const Offset(20, 3), const Offset(20, 8), ink);
        canvas.drawLine(const Offset(8, 5), const Offset(11, 9), ink);
        canvas.drawLine(const Offset(32, 5), const Offset(29, 9), ink);
      case Emote.wave:
        // Ludzik z podniesioną ręką.
        canvas.drawCircle(const Offset(18, 10), 6, ink);
        canvas.drawPath(
            Path()
              ..moveTo(18, 16)
              ..lineTo(18, 27)
              ..lineTo(12, 37)
              ..moveTo(18, 27)
              ..lineTo(24, 37)
              ..moveTo(8, 25)
              ..lineTo(18, 19)
              ..lineTo(28, 15)
              ..lineTo(31, 7),
            ink);
        canvas.drawArc(const Rect.fromLTWH(29, 1, 9, 11), -0.9, 1.6, false, ink..strokeWidth = 2);
      case Emote.brokenPencil:
        // Ołówek złamany na pół.
        canvas.drawPath(
            Path()
              ..moveTo(4, 27)
              ..lineTo(13, 14)
              ..lineTo(17, 19)
              ..lineTo(19, 18)
              ..lineTo(20, 23)
              ..lineTo(11, 33)
              ..close()
              ..moveTo(24, 13)
              ..lineTo(26, 17)
              ..lineTo(23, 20)
              ..lineTo(33, 31)
              ..lineTo(37, 35)
              ..lineTo(37, 26)
              ..lineTo(27, 12)
              ..close(),
            ink);
        canvas.drawLine(const Offset(19, 6), const Offset(20, 11), ink);
        canvas.drawLine(const Offset(13, 7), const Offset(15, 10), ink);
      case Emote.tooSlow:
        // Ślimak.
        canvas.drawPath(wobblyOval(const Rect.fromLTWH(6, 9, 21, 21), 6), ink);
        canvas.drawArc(const Rect.fromLTWH(11, 14, 11, 11), 0, 4.6, false, ink);
        canvas.drawPath(
            Path()
              ..moveTo(3, 33)
              ..lineTo(29, 33)
              ..quadraticBezierTo(37, 31, 34, 19)
              ..lineTo(37, 11)
              ..moveTo(33, 19)
              ..lineTo(30, 12)
              ..moveTo(34, 19)
              ..quadraticBezierTo(28, 19, 28, 26),
            ink);
      case Emote.moustache:
        // Monokl i podkręcone wąsy.
        canvas.drawCircle(const Offset(28, 12), 7, ink);
        canvas.drawCircle(const Offset(28, 12), 1.8, fill);
        canvas.drawCircle(const Offset(11, 12), 1.8, fill);
        canvas.drawLine(const Offset(35, 13), const Offset(37, 22), ink..strokeWidth = 2);
        canvas.drawPath(
            Path()
              ..moveTo(20, 25)
              ..cubicTo(15, 20, 10, 25, 9, 29)
              ..cubicTo(6, 30, 4, 28, 4, 25)
              ..cubicTo(1, 36, 15, 37, 20, 30)
              ..cubicTo(25, 37, 39, 36, 36, 25)
              ..cubicTo(36, 28, 34, 30, 31, 29)
              ..cubicTo(30, 25, 25, 20, 20, 25)
              ..close(),
            fill);
      case Emote.bye:
        // Papierowy samolocik ze śladem lotu.
        canvas.drawPath(
            Path()
              ..moveTo(37, 5)
              ..lineTo(8, 16)
              ..lineTo(17, 21)
              ..lineTo(22, 31)
              ..close()
              ..moveTo(37, 5)
              ..lineTo(17, 21),
            ink);
        canvas.drawLine(const Offset(12, 27), const Offset(9, 30), ink);
        canvas.drawLine(const Offset(6, 33), const Offset(3, 36), ink);
      case Emote.superstar:
        // Gwiazda jednym konturem i błyski.
        final star = Path();
        for (var k = 0; k < 10; k++) {
          final a = -pi / 2 + k * pi / 5;
          final p = const Offset(20, 21) + Offset(cos(a), sin(a)) * (k.isEven ? 15 : 6.5);
          k == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(star..close(), fill);
        canvas.drawLine(const Offset(33, 4), const Offset(36, 1), ink..strokeWidth = 2);
        canvas.drawLine(const Offset(7, 4), const Offset(4, 1), ink);
    }
  }

  @override
  bool shouldRepaint(_EmoteIconPainter old) => old.emote != emote || old.color != color || old.palette != palette;
}
