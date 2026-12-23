// Krótkie napisy nad planszą: odliczanie 3, 2, 1 „pisane” długopisem na oczach gracza, czerwone „START!”
// i „COMBO ×4!” po udanym combo.

import 'dart:math';

import 'package:flutter/material.dart';

import 'notebook.dart';
import 'palette.dart';

/// Jak długo „START!” zostaje na planszy po starcie walki.
const startShowMs = 700;

/// Jak długo „COMBO ×4!” zostaje na planszy.
const comboShowMs = 900;

/// Odliczanie nad planszą. Nie przechwytuje dotyku.
/// [leftMs]: ile ms zostało do startu walki (w trakcie odliczania).
/// [sinceStartMs]: ile ms minęło od startu walki (pokazuje „START!” przez [startShowMs]).
class DoodleCountdown extends StatelessWidget {
  const DoodleCountdown({super.key, this.leftMs, this.sinceStartMs});

  final int? leftMs;
  final int? sinceStartMs;

  @override
  Widget build(BuildContext context) {
    final left = leftMs;
    final since = sinceStartMs;
    if (left != null && left > 0) {
      final digit = (left / 1000).ceil().clamp(1, 3);
      // Postęp „pisania” bieżącej cyfry w jej sekundzie: 0 = początek, 1 = koniec.
      final t = ((digit * 1000 - left) / 1000).clamp(0.0, 1.0);
      return _overlay('$digit', _DigitPainter(digit, t, context.palette));
    }
    if (since != null && since >= 0 && since < startShowMs) {
      return _overlay('Start', _FlashPainter('START!', since / startShowMs, ink: context.palette.inkB, palette: context.palette, maxFont: 96));
    }
    return const SizedBox.shrink();
  }
}

/// Błysk „COMBO ×4!” nad planszą po PERFEKCIE z mnożnikiem. Nie przechwytuje dotyku.
/// [sinceMs]: ile ms minęło od rozstrzygnięcia Momentu; null = nie było combo.
class ComboFlash extends StatelessWidget {
  const ComboFlash({super.key, required this.multiplier, required this.sinceMs});

  final int multiplier;
  final int? sinceMs;

  @override
  Widget build(BuildContext context) {
    final since = sinceMs;
    if (multiplier <= 1 || since == null || since < 0 || since >= comboShowMs) return const SizedBox.shrink();
    return _overlay('Combo ×$multiplier',
        _FlashPainter('COMBO ×$multiplier!', since / comboShowMs, ink: context.palette.inkA, palette: context.palette, maxFont: 72));
  }
}

Widget _overlay(String label, CustomPainter painter) => IgnorePointer(
      child: Semantics(
        liveRegion: true,
        label: label,
        excludeSemantics: true,
        child: CustomPaint(painter: painter, size: Size.infinite),
      ),
    );

/// Cyfry w układzie 100×140: pojedyncze pociągnięcia jak pisane ręką.
Path _digitPath(int digit) => switch (digit) {
      3 => Path()
        ..moveTo(22, 34)
        ..cubicTo(34, 8, 82, 12, 76, 42)
        ..cubicTo(72, 60, 56, 66, 42, 68)
        ..cubicTo(70, 68, 86, 86, 77, 107)
        ..cubicTo(68, 130, 30, 130, 20, 110),
      2 => Path()
        ..moveTo(22, 42)
        ..cubicTo(26, 10, 80, 10, 78, 44)
        ..cubicTo(76, 68, 42, 92, 20, 124)
        ..lineTo(84, 121),
      _ => Path()
        ..moveTo(30, 40)
        ..lineTo(57, 16)
        ..lineTo(56, 124)
        ..moveTo(34, 125)
        ..lineTo(78, 123),
    };

class _DigitPainter extends CustomPainter {
  const _DigitPainter(this.digit, this.t, this.palette);

  final int digit;
  final double t;
  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final h = min(size.height * 0.42, size.width * 0.6);
    final s = h / 140;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-0.05 + digit * 0.03);
    // Wydarta kartka pod cyfrą, jak inne komunikaty; cyfrę widać też na zamalowanych kratkach.
    final page = Size(190 * s, 200 * s);
    canvas.save();
    canvas.translate(-page.width / 2 - 14 * s, -page.height / 2 - 6 * s);
    TornPagePainter(seed: 30 + digit, palette: palette).paint(canvas, page);
    canvas.restore();
    canvas.scale(s);
    canvas.translate(-50, -70);

    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = palette.inkA;
    // Cyfra pisze się w pierwszych 40% sekundy, potem zakreśla ją czerwony owal.
    canvas.drawPath(partialPath(_digitPath(digit), t / 0.4), pen);
    if (t > 0.4) {
      final oval = wobblyOval(const Rect.fromLTWH(-14, -2, 128, 144), 20 + digit);
      canvas.drawPath(
          partialPath(oval, (t - 0.4) / 0.3),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round
            ..color = palette.inkB);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DigitPainter old) => old.digit != digit || old.t != t || old.palette != palette;
}

/// Napis na wydartej kartce, który wskakuje, dostaje falistą kreskę i znika.
class _FlashPainter extends CustomPainter {
  const _FlashPainter(this.label, this.t, {required this.ink, required this.palette, required this.maxFont});

  final String label;

  /// 0 = napis się pojawia, 1 = koniec pokazywania.
  final double t;
  final Color ink;
  final GamePalette palette;
  final double maxFont;

  @override
  void paint(Canvas canvas, Size size) {
    final fade = t < 0.7 ? 1.0 : 1 - (t - 0.7) / 0.3;
    final pop = 1.35 - 0.35 * (t / 0.2).clamp(0.0, 1.0); // wskakuje lekko powiększone
    final text = TextPainter(
      text: TextSpan(
        text: label,
        // Szerokość napisu rośnie z liczbą znaków, więc dłuższy ma mniejsze pismo.
        style: hand(min(size.width * 1.32 / label.length, maxFont), color: ink),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // Całość (kartka, napis, kreska) znika razem pod koniec.
    canvas.saveLayer(null, Paint()..color = Colors.black.withValues(alpha: fade));
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-0.07);
    canvas.scale(pop);
    // Wydarta kartka pod napisem, jak pod cyframi: margines z lewej, rozdarcie u góry.
    final page = Size(text.width + marginX + 34, text.height + 56);
    canvas.save();
    canvas.translate(-text.width / 2 - marginX - 14, -text.height / 2 - 30);
    TornPagePainter(seed: 34, palette: palette).paint(canvas, page);
    canvas.restore();
    text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
    // Falista kreska pod napisem, dopisywana w pierwszej połowie.
    final wave = Path()..moveTo(-text.width / 2, text.height / 2 + 2);
    for (var i = 1; i <= 8; i++) {
      final x = -text.width / 2 + text.width * i / 8;
      wave.quadraticBezierTo(x - text.width / 16, text.height / 2 + (i.isEven ? 10 : -4), x, text.height / 2 + 3);
    }
    canvas.drawPath(
        partialPath(wave, t / 0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..color = ink);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FlashPainter old) => old.t != t || old.label != label || old.palette != palette;
}
