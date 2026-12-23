// Rysunki awatarów ze sklepu (ADR 0022), numery od 8. Układ 100×100, okrąg kartki ma promień 47.

import 'dart:math';

import 'package:flutter/material.dart';

import 'notebook.dart';
import 'palette.dart';

/// Nazwy w kolejności numerów, dla czytników ekranu.
const extraAvatarNames = ['ghost', 'rocket', 'monster', 'dragon', 'pirate', 'alien', 'bear', 'owl', 'wizard', 'king'];

/// Rysuje awatar [i] z [extraAvatarNames]. [ink] to długopis 3.2, [fill] ten sam kolor jako wypełnienie.
void paintExtraAvatar(Canvas canvas, int i, Paint ink, Paint fill, GamePalette palette) {
  final white = Paint()..color = palette.paper;
  void line(double x1, double y1, double x2, double y2) => canvas.drawLine(Offset(x1, y1), Offset(x2, y2), ink);
  void dot(double x, double y, double r, [Paint? p]) => canvas.drawCircle(Offset(x, y), r, p ?? fill);
  void ring(double x, double y, double r) => canvas.drawCircle(Offset(x, y), r, ink);
  void poly(List<double> xy, {bool close = false, bool filled = false}) {
    final path = Path()..moveTo(xy[0], xy[1]);
    for (var k = 2; k < xy.length; k += 2) {
      path.lineTo(xy[k], xy[k + 1]);
    }
    if (close || filled) path.close();
    canvas.drawPath(path, filled ? fill : ink);
  }

  void smile(double x, double y, double w) =>
      canvas.drawArc(Rect.fromCenter(center: Offset(x, y), width: w, height: w * 0.7), 0.3, pi - 0.6, false, ink);
  void oval(double l, double t, double w, double h, int seed) =>
      canvas.drawPath(wobblyOval(Rect.fromLTWH(l, t, w, h), seed), ink);

  switch (i) {
    case 0: // duch: falbanka na dole i otwarte usta
      canvas.drawPath(
          Path()
            ..moveTo(28, 78)
            ..lineTo(28, 44)
            ..cubicTo(28, 14, 72, 14, 72, 44)
            ..lineTo(72, 78)
            ..quadraticBezierTo(66, 68, 61, 77)
            ..quadraticBezierTo(55, 68, 50, 77)
            ..quadraticBezierTo(44, 68, 39, 77)
            ..quadraticBezierTo(33, 68, 28, 78),
          ink);
      dot(42, 44, 4);
      dot(58, 44, 4);
      canvas.drawOval(const Rect.fromLTWH(45, 53, 10, 12), fill);
    case 1: // rakieta: okienko, stateczniki i płomień
      canvas.drawPath(
          Path()
            ..moveTo(50, 11)
            ..cubicTo(68, 26, 66, 50, 62, 66)
            ..lineTo(38, 66)
            ..cubicTo(34, 50, 32, 26, 50, 11)
            ..close(),
          ink);
      ring(50, 38, 7.5);
      dot(50, 38, 3);
      poly([36, 50, 24, 64, 26, 72, 38, 66]);
      poly([64, 50, 76, 64, 74, 72, 62, 66]);
      poly([42, 70, 45, 82, 50, 74, 55, 86, 58, 70]);
    case 2: // potwór: jedno oko, rogi i kły
      oval(23, 27, 54, 54, 48);
      poly([32, 34, 24, 18, 42, 28]);
      poly([68, 34, 76, 18, 58, 28]);
      ring(50, 46, 11);
      dot(51, 47, 5);
      dot(49, 45, 1.6, white);
      poly([33, 64, 67, 64]);
      poly([38, 64, 42, 72, 46, 64], filled: true);
      poly([54, 64, 58, 72, 62, 64], filled: true);
    case 3: // smok z profilu: grzebień, nozdrze i płomień
      poly([30, 80, 27, 56, 32, 36, 46, 27, 58, 33, 76, 46, 77, 55, 60, 60, 52, 66, 54, 80]);
      poly([31, 40, 19, 34, 28, 52, 15, 52, 27, 64, 14, 70, 29, 76]);
      poly([42, 28, 39, 13, 53, 29]);
      dot(50, 43, 3.6);
      dot(70, 47, 1.8);
      poly([62, 60, 73, 62]);
      poly([80, 58, 90, 54, 85, 62, 91, 67, 79, 65]);
    case 4: // pirat: kapelusz z czaszką i opaska na oku
      oval(26, 32, 48, 50, 44);
      canvas.drawPath(
          Path()
            ..moveTo(16, 40)
            ..quadraticBezierTo(24, 14, 50, 13)
            ..quadraticBezierTo(76, 14, 84, 40)
            ..quadraticBezierTo(50, 28, 16, 40)
            ..close(),
          fill);
      dot(50, 23, 4.5, white);
      canvas.drawRect(const Rect.fromLTWH(47.5, 25, 5, 4.5), white);
      dot(40, 50, 7);
      line(27, 41, 72, 56);
      dot(60, 51, 3);
      smile(51, 64, 20);
      line(64, 60, 70, 68);
    case 5: // kosmita: wielka głowa, skośne oczy i czułki
      canvas.drawPath(
          Path()
            ..moveTo(50, 82)
            ..cubicTo(34, 74, 20, 52, 26, 38)
            ..cubicTo(32, 24, 68, 24, 74, 38)
            ..cubicTo(80, 52, 66, 74, 50, 82)
            ..close(),
          ink);
      for (final s in [-1.0, 1.0]) {
        canvas.save();
        canvas.translate(50 + s * 12, 50);
        canvas.rotate(s * -0.55);
        canvas.drawOval(const Rect.fromLTWH(-8, -5.5, 16, 11), fill);
        canvas.drawCircle(const Offset(-3, -1.5), 1.6, white);
        canvas.restore();
        line(50 + s * 9, 28, 50 + s * 15, 15);
        dot(50 + s * 15, 13, 3.4);
      }
      line(46, 71, 54, 71);
    case 6: // miś: okrągłe uszy i pyszczek
      ring(30, 30, 9.5);
      ring(70, 30, 9.5);
      dot(30, 30, 4);
      dot(70, 30, 4);
      canvas.drawOval(const Rect.fromLTWH(23, 26, 54, 55), white);
      oval(23, 26, 54, 55, 46);
      dot(39, 47, 3.2);
      dot(61, 47, 3.2);
      canvas.drawOval(const Rect.fromLTWH(38, 54, 24, 19), ink);
      canvas.drawOval(const Rect.fromLTWH(45, 56, 10, 7), fill);
      line(50, 63, 50, 68);
    case 7: // sowa: wielkie oczy, dziób i pióra
      poly([25, 42, 23, 19, 39, 29, 61, 29, 77, 19, 75, 42]);
      canvas.drawPath(
          Path()
            ..moveTo(25, 42)
            ..cubicTo(21, 92, 79, 92, 75, 42),
          ink);
      for (final x in [38.0, 62.0]) {
        ring(x, 46, 11);
        dot(x, 46, 5.5);
        dot(x - 1.8, 44, 1.6, white);
      }
      poly([46, 56, 54, 56, 50, 65], filled: true);
      for (final x in [39.0, 50.0, 61.0]) {
        poly([x - 4, 70, x, 74, x + 4, 70]);
      }
    case 8: // czarodziej: spiczasty kapelusz z gwiazdką i broda
      poly([27, 43, 47, 8, 73, 43], close: true);
      canvas.drawPath(wobblyOval(const Rect.fromLTWH(16, 38, 68, 11), 45), ink);
      dot(49, 29, 3.5);
      dot(56, 36, 1.8);
      dot(42, 53, 3);
      dot(58, 53, 3);
      canvas.drawPath(
          Path()
            ..moveTo(30, 49)
            ..cubicTo(28, 70, 40, 78, 50, 91)
            ..cubicTo(60, 78, 72, 70, 70, 49),
          ink);
      canvas.drawPath(
          Path()
            ..moveTo(50, 62)
            ..quadraticBezierTo(41, 58, 36, 67)
            ..moveTo(50, 62)
            ..quadraticBezierTo(59, 58, 64, 67),
          ink);
      line(50, 72, 50, 80);
    case 9: // król: korona i wąsy
      oval(26, 34, 48, 48, 41);
      poly([27, 38, 24, 14, 38, 26, 50, 10, 62, 26, 76, 14, 73, 38], filled: true);
      for (final x in [37.0, 50.0, 63.0]) {
        dot(x, 32, 2.4, white);
      }
      dot(41, 51, 3);
      dot(59, 51, 3);
      canvas.drawPath(
          Path()
            ..moveTo(50, 61)
            ..cubicTo(43, 57, 38, 68, 32, 60)
            ..moveTo(50, 61)
            ..cubicTo(57, 57, 62, 68, 68, 60),
          ink);
      smile(50, 67, 12);
  }
}
