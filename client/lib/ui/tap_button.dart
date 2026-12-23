// Przycisk TAP narysowany długopisem, z zaciskającym się okręgiem Momentu.
// Kolor przycisku przechodzi płynnie razem z okręgiem: niebieski, żółty, a w idealnej chwili zielony.
// Przejście jest płynne, a nie zapalane na okno oceny: ma pomagać przewidzieć chwilę, nie dawać sygnału „klikaj”.

import 'package:flutter/material.dart';

import 'combo_badge.dart';
import 'materials.dart';
import 'notebook.dart';
import 'palette.dart';

/// Promień samego przycisku; okrąg Momentu zaciska się od krawędzi pola do tego promienia.
const tapButtonRadius = 45.0;

/// Wypełnienie przycisku: kolor [base], na który od dołu „zakreślaczem” wchodzi [top] do wysokości [level] (0–1).
typedef TapFill = ({Color base, Color top, double level});

/// Wypełnienie przycisku. [ring]: postęp zaciskania okręgu, 1 = idealna chwila; null przed startem okręgu.
/// Kolory nie mieszają się (mieszanka niebieskiego z żółtym byłaby szarobura): kolejny wypełnia przycisk od dołu.
TapFill tapFill(GamePalette palette, {required bool active, double? ring}) {
  final p = ring;
  if (!active) return (base: palette.tapIdle, top: palette.tapIdle, level: 0);
  if (p == null || p <= 0) return (base: palette.inkA, top: palette.inkA, level: 0);
  if (p <= 0.6) return (base: palette.inkA, top: palette.tapYellow, level: p / 0.6);
  if (p <= 1) return (base: palette.tapYellow, top: palette.tapGreen, level: (p - 0.6) / 0.4);
  final faded = Color.lerp(palette.tapGreen, palette.tapIdle, ((p - 1) / 0.3).clamp(0.0, 1.0))!;
  return (base: faded, top: faded, level: 0);
}

/// Pole TAP o boku [size]. Tap łapie [Listener.onPointerDown], bez czekania na rozstrzygnięcie gestu.
class DoodleTapButton extends StatelessWidget {
  const DoodleTapButton({
    super.key,
    required this.size,
    required this.onTap,
    required this.active,
    this.ring,
    this.power = 1,
    this.combo = 1,
    this.faint = false,
  });

  final double size;
  final VoidCallback onTap;

  /// Trwa Moment, w którym tap gracza jeszcze się liczy.
  final bool active;
  final double? ring;
  final int power;

  /// Combo: mnożnik, który dostanie następny PERFECT gracza. 1 = bez znacznika.
  final int combo;

  /// Zapowiedź Momentu: blady okrąg, jeszcze się nie zaciska.
  final bool faint;

  @override
  Widget build(BuildContext context) {
    final fill = tapFill(context.palette, active: active, ring: ring);
    final shown = fill.level > 0.5 ? fill.top : fill.base;
    final text = shown.computeLuminance() > 0.35 ? Colors.black87 : Colors.white;
    return Semantics(
      button: true,
      label: combo > 1 ? 'TAP, ${comboLabel(combo)}' : 'TAP',
      excludeSemantics: true,
      child: Listener(
        onPointerDown: (_) => onTap(),
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: _TapPainter(ring: ring, power: power, faint: faint, fill: fill, palette: context.palette),
            child: Stack(children: [
              Center(
                child: Text(
                  power > 1 ? 'TAP ×2' : 'TAP',
                  // Biały napis z cieniem czyta się też na żółtym wchodzącym od dołu.
                  style: hand(power > 1 ? 28 : 34, color: text).copyWith(
                    shadows: text == Colors.white ? const [Shadow(color: Colors.black54, blurRadius: 3)] : null,
                  ),
                ),
              ),
              // W rogu pola, poza kołem przycisku.
              if (combo > 1) Positioned(top: 0, right: 0, child: ComboBadge(combo, ink: context.palette.inkA)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _TapPainter extends CustomPainter {
  const _TapPainter({required this.ring, required this.power, required this.faint, required this.fill, required this.palette});

  final double? ring;
  final int power;
  final bool faint;
  final TapFill fill;
  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const r = tapButtonRadius;

    // Przycisk: kolorowe koło obrysowane dwa razy, jak poprawiane długopisem, z odblaskiem.
    canvas.drawCircle(c, r, Paint()..color = fill.base);
    if (fill.level > 0) {
      // Kolejny kolor wchodzi od dołu, z falistą górną krawędzią jak pociągnięcia zakreślacza.
      final y = c.dy + r - 2 * r * fill.level;
      final wave = Path()..moveTo(c.dx - r, y);
      for (var i = 1; i <= 6; i++) {
        final x = c.dx - r + 2 * r * i / 6;
        wave.quadraticBezierTo(x - r / 6, y + (i.isEven ? 4 : -4), x, y);
      }
      wave
        ..lineTo(c.dx + r, c.dy + r)
        ..lineTo(c.dx - r, c.dy + r)
        ..close();
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: r)));
      canvas.drawPath(wave, Paint()..color = fill.top);
      canvas.restore();
    }
    palette.material.texture(canvas, Path()..addOval(Rect.fromCircle(center: c, radius: r)));
    canvas.drawArc(
        Rect.fromCircle(center: c, radius: tapButtonRadius - 10),
        3.5,
        1.0,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.4));
    final edge = wobblyOval(Rect.fromCircle(center: c, radius: r), 11);
    final edge2 = wobblyOval(Rect.fromCircle(center: c, radius: r + 3), 12);
    palette.material
      ..sketch(canvas, palette.text, (pen) => canvas.drawPath(edge, pen.line..strokeWidth = 2.8))
      ..sketch(canvas, palette.text.withValues(alpha: 0x73 / 255),
          (pen) => canvas.drawPath(edge2, pen.line..strokeWidth = 1.4));

    // Okrąg Momentu „ołówkiem”. Idealny tap: gdy dotknie obwódki przycisku.
    final p = ring;
    if (p == null) return;
    final maxR = size.width / 2 - 2;
    final closing = wobblyOval(Rect.fromCircle(center: c, radius: maxR - (maxR - r) * p), 3);
    palette.material.sketch(canvas, (power > 1 ? palette.gold : palette.text).withValues(alpha: faint ? 0.3 : 1),
        (pen) => canvas.drawPath(closing, pen.line..strokeWidth = power > 1 ? 5 : 3));
  }

  @override
  bool shouldRepaint(_TapPainter old) =>
      old.ring != ring || old.power != power || old.faint != faint || old.fill != fill || old.palette != palette;
}
