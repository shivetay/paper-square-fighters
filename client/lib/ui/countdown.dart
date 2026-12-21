// Odliczanie przed walką: cyfry 3, 2, 1 „pisane” długopisem na oczach gracza, potem czerwone „START!”.

import 'dart:math';

import 'package:flutter/material.dart';

import 'notebook.dart';
import 'painters.dart';

/// Jak długo „START!” zostaje na planszy po starcie walki.
const startShowMs = 700;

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
      return _overlay('$digit', _DigitPainter(digit, t));
    }
    if (since != null && since >= 0 && since < startShowMs) {
      return _overlay('Start', _StartPainter(since / startShowMs));
    }
    return const SizedBox.shrink();
  }

  Widget _overlay(String label, CustomPainter painter) => IgnorePointer(
        child: Semantics(
          liveRegion: true,
          label: label,
          excludeSemantics: true,
          child: CustomPaint(painter: painter, size: Size.infinite),
        ),
      );
}

/// Rysuje [path] do ułamka [p] jego długości, jak kreskę stawianą długopisem.
Path _partial(Path path, double p) {
  final metrics = path.computeMetrics().toList();
  final total = metrics.fold<double>(0, (sum, m) => sum + m.length);
  var left = total * p.clamp(0.0, 1.0);
  final out = Path();
  for (final m in metrics) {
    if (left <= 0) break;
    out.addPath(m.extractPath(0, min(left, m.length)), Offset.zero);
    left -= m.length;
  }
  return out;
}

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
  const _DigitPainter(this.digit, this.t);

  final int digit;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final h = min(size.height * 0.42, size.width * 0.6);
    final s = h / 140;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-0.05 + digit * 0.03);
    canvas.scale(s);
    canvas.translate(-50, -70);

    // Kartka pod cyfrą, żeby było ją widać na zamalowanych kratkach.
    canvas.drawCircle(const Offset(50, 70), 78, Paint()..color = paper.withValues(alpha: 0.85));

    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = inkA;
    // Cyfra pisze się w pierwszych 40% sekundy, potem zakreśla ją czerwony owal.
    canvas.drawPath(_partial(_digitPath(digit), t / 0.4), pen);
    if (t > 0.4) {
      final oval = wobblyOval(const Rect.fromLTWH(-14, -2, 128, 144), 20 + digit);
      canvas.drawPath(
          _partial(oval, (t - 0.4) / 0.3),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round
            ..color = inkB);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DigitPainter old) => old.digit != digit || old.t != t;
}

class _StartPainter extends CustomPainter {
  const _StartPainter(this.t);

  /// 0 = start walki, 1 = koniec pokazywania „START!”.
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final fade = t < 0.7 ? 1.0 : 1 - (t - 0.7) / 0.3;
    final pop = 1.35 - 0.35 * (t / 0.2).clamp(0.0, 1.0); // wskakuje lekko powiększone
    final text = TextPainter(
      text: TextSpan(
        text: 'START!',
        style: hand(min(size.width * 0.22, 96), color: inkB.withValues(alpha: fade)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-0.07);
    canvas.scale(pop);
    final box = Rect.fromCenter(center: Offset.zero, width: text.width + 36, height: text.height + 30);
    canvas.drawPath(wobblyRect(box, 13, amp: 3), Paint()..color = paper.withValues(alpha: 0.85 * fade));
    text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
    // Falista kreska pod napisem, dopisywana w pierwszej połowie.
    final wave = Path()..moveTo(-text.width / 2, text.height / 2 + 2);
    for (var i = 1; i <= 8; i++) {
      final x = -text.width / 2 + text.width * i / 8;
      wave.quadraticBezierTo(x - text.width / 16, text.height / 2 + (i.isEven ? 10 : -4), x, text.height / 2 + 3);
    }
    canvas.drawPath(
        _partial(wave, t / 0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round
          ..color = inkB.withValues(alpha: fade));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StartPainter old) => old.t != t;
}
