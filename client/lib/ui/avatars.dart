// Awatary-bazgroły rysowane długopisem. Gracz wybiera jeden z nich zamiast zdjęcia:
// bez uprawnień do aparatu i galerii, bez moderacji zdjęć widocznych dla przeciwnika.

import 'dart:math';

import 'package:flutter/material.dart';

import 'avatar_extras.dart';
import 'materials.dart';
import 'notebook.dart';
import 'palette.dart';

/// Nazwy awatarów do czytników ekranu, w kolejności indeksów. Liczba ta sama co AVATAR_COUNT w server/src/cosmetics.ts.
const avatarNames = ['smile', 'glasses', 'headband', 'cap', 'cat', 'robot', 'mop of hair', 'ninja', ...extraAvatarNames];

int get avatarCount => avatarNames.length;

/// Okrągły awatar na kartce. [index] wybiera jeden z [avatarCount] rysunków.
class DoodleAvatar extends StatelessWidget {
  const DoodleAvatar({super.key, required this.index, this.size = 48, this.selected = false, this.ink});

  final int index;
  final double size;

  /// Kolor długopisu: niebieski gracza, gdy nie podano innego (przeciwnik w meczu ma kolor rywala).
  final Color? ink;

  /// Zaznaczenie w siatce wyboru: obwódka w kolorze rywala.
  final bool selected;

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(size),
        painter: _AvatarPainter(index % avatarCount, selected, ink ?? context.palette.inkA, context.palette),
      );
}

/// Układ 100×100: środek, obwódka i cały rysunek z zapasem na krzywą obwódkę.
const _center = Offset(50, 50);
const _ring = Rect.fromLTWH(3, 3, 94, 94);
const _all = Rect.fromLTWH(-6, -6, 112, 112);

class _AvatarPainter extends CustomPainter {
  const _AvatarPainter(this.index, this.selected, this.inkColor, this.palette);

  final int index;
  final bool selected;
  final Color inkColor;
  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    // Rysunek w układzie 100×100, skalowany do rozmiaru widgetu.
    final s = size.width / 100;
    canvas.save();
    canvas.scale(s);
    // Podkład z materiału motywu, obwódka podwójną linią jak poprawiana długopisem.
    final material = palette.material..disc(canvas, _center, 48);
    final ring = wobblyOval(_ring, 31);
    material
      ..sketch(canvas, selected ? palette.inkB : inkColor, (pen) => canvas.drawPath(ring, pen.line..strokeWidth = 3.2),
          scale: s)
      ..sketch(canvas, inkColor, (pen) => _face(canvas, pen), scale: s, erases: _all);
    canvas.restore();
  }

  void _face(Canvas canvas, Pen pen) {
    final ink = pen.line..strokeWidth = 3.2;
    final fillInk = pen.fill;
    if (index >= 8) {
      paintExtraAvatar(canvas, index - 8, pen);
    } else if (index == 5) {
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
              pen.erase);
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
  bool shouldRepaint(_AvatarPainter old) =>
      old.index != index || old.selected != selected || old.inkColor != inkColor || old.palette != palette;
}

/// Twarz bota zależna od poziomu: przyjazny robot (łatwy), neutralny (normalny), terminator (trudny).
enum BotFace { friendly, neutral, terminator }

/// Poziom bota z menu → twarz bota.
const botFaceForLevel = {'easy': BotFace.friendly, 'normal': BotFace.neutral, 'hard': BotFace.terminator};

/// Okrągły awatar bota, rysowany tym samym długopisem co awatary graczy.
class BotAvatar extends StatelessWidget {
  const BotAvatar({super.key, required this.face, this.size = 48, this.ink});

  final BotFace face;
  final double size;

  /// Bez koloru: jak rywal w meczu.
  final Color? ink;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _BotFacePainter(face, ink ?? context.palette.inkB, context.palette));
}

class _BotFacePainter extends CustomPainter {
  const _BotFacePainter(this.face, this.inkColor, this.palette);

  final BotFace face;
  final Color inkColor;
  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    final s = size.width / 100;
    canvas.scale(s);
    final ring = wobblyOval(_ring, 61 + face.index);
    palette.material
      ..disc(canvas, _center, 48)
      ..sketch(canvas, inkColor, (pen) {
        final ink = pen.line..strokeWidth = 3.2;
        canvas.drawPath(ring, ink);
        switch (face) {
          case BotFace.friendly:
            _friendly(canvas, ink, pen.fill, pen.erase);
          case BotFace.neutral:
            _neutral(canvas, ink, pen.fill);
          case BotFace.terminator:
            _terminator(canvas, ink, pen.fill);
        }
      }, scale: s, erases: _all);
    canvas.restore();
  }

  /// Zaokrąglona głowa, duże okrągłe oczy z błyskiem, szeroki uśmiech i rumieńce.
  void _friendly(Canvas canvas, Paint ink, Paint fill, Paint erase) {
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(25, 30, 50, 44), const Radius.circular(14)), ink);
    canvas.drawLine(const Offset(50, 30), const Offset(50, 19), ink);
    // Serduszko na antenie.
    canvas.drawPath(
        Path()
          ..moveTo(50, 19)
          ..cubicTo(43, 14, 45, 8, 50, 11)
          ..cubicTo(55, 8, 57, 14, 50, 19)
          ..close(),
        fill);
    for (final x in [39.0, 61.0]) {
      canvas.drawCircle(Offset(x, 46), 6.5, ink);
      canvas.drawCircle(Offset(x + 1, 47), 3, fill);
      canvas.drawCircle(Offset(x - 1.5, 44.5), 1.3, erase);
    }
    canvas.drawArc(const Rect.fromLTWH(37, 50, 26, 16), 0.15, pi - 0.3, false, ink);
    final blush = Paint.from(fill)..color = fill.color.withValues(alpha: fill.color.a * 0.25);
    canvas.drawOval(const Rect.fromLTWH(28, 55, 9, 5), blush);
    canvas.drawOval(const Rect.fromLTWH(63, 55, 9, 5), blush);
    // Śrubki-uszy.
    canvas.drawCircle(const Offset(22, 52), 3.5, ink);
    canvas.drawCircle(const Offset(78, 52), 3.5, ink);
  }

  /// Kwadratowa głowa, kwadratowe oczy i prosta kratka ust: robot „do roboty”.
  void _neutral(Canvas canvas, Paint ink, Paint fill) {
    canvas.drawPath(wobblyRect(const Rect.fromLTWH(27, 30, 46, 44), 55), ink);
    canvas.drawLine(const Offset(50, 30), const Offset(50, 18), ink);
    canvas.drawCircle(const Offset(50, 15), 3.5, fill);
    canvas.drawRect(const Rect.fromLTWH(36, 42, 9, 9), fill);
    canvas.drawRect(const Rect.fromLTWH(55, 42, 9, 9), fill);
    canvas.drawLine(const Offset(39, 63), const Offset(61, 63), ink);
  }

  /// Kanciasta szczęka, groźne brwi, zwykłe oko zmrużone, drugie świecące, zaciśnięte zęby i rysa.
  void _terminator(Canvas canvas, Paint ink, Paint fill) {
    canvas.drawPath(
        Path()
          ..moveTo(26, 28)
          ..lineTo(74, 28)
          ..lineTo(76, 58)
          ..lineTo(66, 78)
          ..lineTo(34, 78)
          ..lineTo(24, 58)
          ..close(),
        ink);
    // Brwi ściągnięte do środka.
    canvas.drawLine(const Offset(32, 37), const Offset(46, 43), ink..strokeWidth = 4.5);
    canvas.drawLine(const Offset(68, 37), const Offset(54, 43), ink);
    ink.strokeWidth = 3.2;
    // Lewe oko: wąska szpara.
    canvas.drawLine(const Offset(34, 49), const Offset(45, 50), ink);
    // Prawe oko: świecący celownik.
    canvas.drawCircle(const Offset(60, 49), 6, ink);
    canvas.drawCircle(const Offset(60, 49), 2.8, fill);
    for (final (dx, dy) in [(0.0, -1.0), (1.0, 0.0), (0.0, 1.0), (-1.0, 0.0)]) {
      canvas.drawLine(Offset(60 + dx * 8, 49 + dy * 8), Offset(60 + dx * 11, 49 + dy * 11), ink..strokeWidth = 2);
    }
    ink.strokeWidth = 3.2;
    // Zaciśnięte zęby.
    canvas.drawRect(const Rect.fromLTWH(37, 62, 26, 8), ink..strokeWidth = 2.4);
    for (final x in [41.0, 45.0, 49.0, 53.0, 57.0, 61.0]) {
      canvas.drawLine(Offset(x, 62), Offset(x, 70), ink..strokeWidth = 1.8);
    }
    canvas.drawLine(const Offset(37, 66), const Offset(63, 66), ink);
    // Rysa na policzku.
    canvas.drawPath(
        Path()
          ..moveTo(27, 53)
          ..lineTo(31, 57)
          ..lineTo(28, 61)
          ..lineTo(32, 66),
        ink..strokeWidth = 2);
    ink.strokeWidth = 3.2;
  }

  @override
  bool shouldRepaint(_BotFacePainter old) => old.face != face || old.inkColor != inkColor || old.palette != palette;
}
