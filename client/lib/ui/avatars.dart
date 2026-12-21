// Awatary-bazgroły rysowane długopisem. Gracz wybiera jeden z nich zamiast zdjęcia:
// bez uprawnień do aparatu i galerii, bez moderacji zdjęć widocznych dla przeciwnika.

import 'dart:math';

import 'package:flutter/material.dart';

import 'notebook.dart';
import 'painters.dart';

/// Nazwy awatarów do czytników ekranu, w kolejności indeksów.
const avatarNames = ['uśmiech', 'okulary', 'opaska', 'czapka', 'kot', 'robot', 'czupryna', 'ninja'];

int get avatarCount => avatarNames.length;

/// Okrągły awatar na kartce. [index] wybiera jeden z [avatarCount] rysunków.
class DoodleAvatar extends StatelessWidget {
  const DoodleAvatar({super.key, required this.index, this.size = 48, this.selected = false});

  final int index;
  final double size;

  /// Zaznaczenie w siatce wyboru: czerwona obwódka.
  final bool selected;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _AvatarPainter(index % avatarCount, selected),
      );
}

class _AvatarPainter extends CustomPainter {
  const _AvatarPainter(this.index, this.selected);

  final int index;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    // Rysunek w układzie 100×100, skalowany do rozmiaru widgetu.
    final s = size.width / 100;
    canvas.save();
    canvas.scale(s);
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = inkA;
    final fillInk = Paint()..color = inkA;

    // Tło: kartka w okręgu, obwódka podwójną linią jak poprawiana długopisem.
    canvas.drawCircle(const Offset(50, 50), 48, Paint()..color = paper);
    canvas.drawPath(wobblyOval(const Rect.fromLTWH(3, 3, 94, 94), 31), ink..color = selected ? inkB : inkA);
    ink.color = inkA;

    if (index == 5) {
      _robot(canvas, ink, fillInk);
    } else {
      canvas.drawPath(wobblyOval(const Rect.fromLTWH(24, 26, 52, 54), 40 + index), ink);
      switch (index) {
        case 0:
          _dotEyes(canvas, fillInk);
          canvas.drawArc(const Rect.fromLTWH(38, 50, 24, 16), 0.2, pi - 0.4, false, ink);
        case 1:
          canvas.drawCircle(const Offset(41, 48), 6.5, ink);
          canvas.drawCircle(const Offset(59, 48), 6.5, ink);
          canvas.drawLine(const Offset(47.5, 48), const Offset(52.5, 48), ink);
          canvas.drawCircle(const Offset(41, 48), 1.8, fillInk);
          canvas.drawCircle(const Offset(59, 48), 1.8, fillInk);
          canvas.drawLine(const Offset(44, 66), const Offset(56, 65), ink);
        case 2:
          // Opaska wojownika z powiewającymi końcami.
          canvas.drawPath(
              Path()
                ..moveTo(25, 40)
                ..quadraticBezierTo(50, 34, 75, 40),
              ink..strokeWidth = 6);
          ink.strokeWidth = 3.2;
          canvas.drawPath(
              Path()
                ..moveTo(75, 40)
                ..lineTo(88, 34)
                ..moveTo(75, 41)
                ..lineTo(86, 46),
              ink);
          canvas.drawLine(const Offset(36, 47), const Offset(45, 50), ink);
          canvas.drawLine(const Offset(64, 47), const Offset(55, 50), ink);
          _dotEyes(canvas, fillInk, y: 55);
          canvas.drawLine(const Offset(43, 68), const Offset(57, 68), ink);
        case 3:
          // Czapka z daszkiem.
          canvas.drawPath(
              Path()
                ..moveTo(27, 38)
                ..quadraticBezierTo(50, 10, 73, 38)
                ..close(),
              fillInk);
          canvas.drawLine(const Offset(70, 38), const Offset(88, 40), ink..strokeWidth = 5);
          ink.strokeWidth = 3.2;
          _dotEyes(canvas, fillInk, y: 50);
          canvas.drawPath(
              Path()
                ..moveTo(38, 60)
                ..quadraticBezierTo(50, 74, 62, 60)
                ..close(),
              ink);
          canvas.drawLine(const Offset(39, 63), const Offset(61, 63), ink..strokeWidth = 2);
          ink.strokeWidth = 3.2;
        case 4:
          // Kot: uszy, wąsy, pyszczek „w”.
          canvas.drawPath(
              Path()
                ..moveTo(29, 36)
                ..lineTo(30, 16)
                ..lineTo(44, 28)
                ..moveTo(56, 28)
                ..lineTo(70, 16)
                ..lineTo(71, 36),
              ink);
          _dotEyes(canvas, fillInk);
          canvas.drawPath(
              Path()
                ..moveTo(42, 60)
                ..quadraticBezierTo(46, 66, 50, 60)
                ..quadraticBezierTo(54, 66, 58, 60),
              ink);
          for (final dy in [-3.0, 3.0]) {
            canvas.drawLine(Offset(34, 60 + dy), Offset(16, 57 + dy * 2), ink..strokeWidth = 2);
            canvas.drawLine(Offset(66, 60 + dy), Offset(84, 57 + dy * 2), ink);
          }
          ink.strokeWidth = 3.2;
        case 6:
          // Czupryna i oczko.
          canvas.drawPath(
              Path()
                ..moveTo(26, 40)
                ..lineTo(32, 20)
                ..lineTo(40, 32)
                ..lineTo(48, 14)
                ..lineTo(55, 30)
                ..lineTo(64, 16)
                ..lineTo(68, 32)
                ..lineTo(76, 26)
                ..lineTo(74, 42),
              ink);
          canvas.drawCircle(const Offset(41, 50), 3, fillInk);
          canvas.drawLine(const Offset(55, 50), const Offset(63, 49), ink);
          canvas.drawArc(const Rect.fromLTWH(38, 52, 24, 16), 0.3, pi - 0.6, false, ink);
        case 7:
          // Ninja: zamalowana twarz z jasnym pasem na oczy.
          canvas.drawPath(wobblyOval(const Rect.fromLTWH(24, 26, 52, 54), 47), fillInk);
          canvas.drawRRect(
              RRect.fromRectAndRadius(const Rect.fromLTWH(26, 42, 48, 13), const Radius.circular(6)),
              Paint()..color = paper);
          canvas.drawLine(const Offset(36, 49), const Offset(45, 50), ink);
          canvas.drawLine(const Offset(55, 50), const Offset(64, 49), ink);
          canvas.drawPath(
              Path()
                ..moveTo(74, 44)
                ..lineTo(88, 38)
                ..moveTo(74, 48)
                ..lineTo(86, 54),
              ink);
      }
    }
    canvas.restore();
  }

  void _dotEyes(Canvas canvas, Paint fill, {double y = 48}) {
    canvas.drawCircle(Offset(41, y), 3, fill);
    canvas.drawCircle(Offset(59, y), 3, fill);
  }

  void _robot(Canvas canvas, Paint ink, Paint fill) {
    canvas.drawPath(wobblyRect(const Rect.fromLTWH(27, 30, 46, 44), 55), ink);
    canvas.drawLine(const Offset(50, 30), const Offset(50, 18), ink);
    canvas.drawCircle(const Offset(50, 15), 3.5, fill);
    canvas.drawRect(const Rect.fromLTWH(36, 42, 9, 9), fill);
    canvas.drawRect(const Rect.fromLTWH(55, 42, 9, 9), fill);
    canvas.drawRect(const Rect.fromLTWH(38, 59, 24, 7), ink..strokeWidth = 2.4);
    for (final x in [44.0, 50.0, 56.0]) {
      canvas.drawLine(Offset(x, 59), Offset(x, 66), ink);
    }
    ink.strokeWidth = 3.2;
  }

  @override
  bool shouldRepaint(_AvatarPainter old) => old.index != index || old.selected != selected;
}
