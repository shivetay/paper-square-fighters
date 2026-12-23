// Tęczowa karta mistrza w Hall of Fame: kolory płyną, po karcie przechodzi błysk, a pod palcem lekko się przechyla.

import 'dart:math';

import 'package:flutter/material.dart';

import 'materials.dart';
import 'notebook.dart';
import 'palette.dart';

/// Atrament na tęczy: ciemniejszy niż długopis gracza, żeby napis był czytelny na każdym kolorze karty.
const holoInk = Color(0xFF14275C);

const _rainbow = [
  Color(0xFFFF9EB5),
  Color(0xFFFFD08A),
  Color(0xFFFFF59A),
  Color(0xFFA5F0B5),
  Color(0xFF93E3FF),
  Color(0xFFB9B4FF),
  Color(0xFFFFA8E8),
  Color(0xFFFF9EB5), // jak pierwszy: tęcza powtarza się bez szwu
];

/// Pełny obieg animacji. Mieści całkowitą liczbę przejść tęczy i błysków, więc pętla nie przeskakuje.
const holoCycle = Duration(seconds: 18);
const _flows = 3;
const _glares = 5;

/// Karta z treścią [child]. Wspólny zegar [animation] (0–1 w czasie [holoCycle]) prowadzi ekran.
/// [index] przesuwa błysk, żeby karty mieniły się po kolei. [strong] pogrubia ramkę.
/// Bez [animate] karta zostaje tęczowa, ale nieruchoma.
class HoloCard extends StatefulWidget {
  const HoloCard({
    super.key,
    required this.animation,
    required this.index,
    required this.child,
    this.strong = false,
    this.animate = true,
  });

  final Animation<double> animation;
  final int index;
  final Widget child;
  final bool strong;
  final bool animate;

  @override
  State<HoloCard> createState() => _HoloCardState();
}

class _HoloCardState extends State<HoloCard> {
  Offset _tilt = Offset.zero; // -1..1 w obu osiach, względem środka karty

  void _follow(PointerEvent e) {
    final size = context.size;
    if (!widget.animate || size == null) return;
    setState(() => _tilt = Offset(
          (e.localPosition.dx / size.width * 2 - 1).clamp(-1.0, 1.0),
          (e.localPosition.dy / size.height * 2 - 1).clamp(-1.0, 1.0),
        ));
  }

  void _release(PointerEvent _) => setState(() => _tilt = Offset.zero);

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: _follow,
        onPointerMove: _follow,
        onPointerUp: _release,
        onPointerCancel: _release,
        child: TweenAnimationBuilder<Offset>(
          tween: Tween(end: _tilt),
          duration: const Duration(milliseconds: 150),
          builder: (_, tilt, child) => Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.002)
              ..rotateY(tilt.dx * 0.14)
              ..rotateX(-tilt.dy * 0.14),
            child: child,
          ),
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _HoloPainter(
                animation: widget.animation,
                index: widget.index,
                strong: widget.strong,
                animate: widget.animate,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 72),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), child: widget.child),
              ),
            ),
          ),
        ),
      );
}

class _HoloPainter extends CustomPainter {
  _HoloPainter({required this.animation, required this.index, required this.strong, required this.animate})
      : super(repaint: animate ? animation : null);

  final Animation<double> animation;
  final int index;
  final bool strong;
  final bool animate;

  // Kształt i gradienty liczone raz na rozmiar; w klatce przesuwa się tylko płótno.
  Size? _size;
  late Path _outline;
  late Paint _fill;
  late Paint _glare;

  void _prepare(Size size) {
    if (_size == size) return;
    _size = size;
    _outline = wobblyRect((Offset.zero & size).deflate(3), 71 + index);
    _fill = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment(1, 0.4),
        colors: _rainbow,
        tileMode: TileMode.repeated,
      ).createShader(Offset.zero & Size(_period(size), size.height));
    _glare = Paint()
      ..shader = LinearGradient(colors: [
        Colors.white.withValues(alpha: 0),
        Colors.white.withValues(alpha: 0.85),
        Colors.white.withValues(alpha: 0),
      ]).createShader(Offset.zero & Size(_glareWidth(size), size.height));
  }

  double _period(Size size) => size.width * 1.6;
  double _glareWidth(Size size) => size.width * 0.34;

  @override
  void paint(Canvas canvas, Size size) {
    _prepare(size);
    final t = animate ? animation.value : 0.0;
    canvas.save();
    canvas.clipPath(_outline);
    // Gradient jest ukośny, więc jego okres wzdłuż osi x jest dłuższy niż prostokąt (patrz _shift).
    final shift = (t * _flows + index * 0.17) % 1 * _shift(size);
    canvas.save();
    canvas.translate(-shift, 0);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width + shift, size.height), _fill);
    canvas.restore();
    if (animate) {
      // Błysk zajmuje pierwszą połowę swojego obiegu, potem przerwa.
      final p = (t * _glares - index * 0.18) % 1 * 2;
      if (p < 1) {
        final w = _glareWidth(size);
        final x = -w * 1.5 + Curves.easeInOut.transform(p) * (size.width + w * 3);
        canvas
          ..translate(x, 0)
          ..skew(-0.35, 0)
          ..drawRect(Rect.fromLTWH(0, 0, w, size.height), _glare);
      }
    }
    canvas.restore();
    canvas.drawPath(
        _outline,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strong ? 4 : 2.2
          ..strokeJoin = StrokeJoin.round
          ..color = holoInk);
  }

  /// Przesunięcie w poziomie, po którym ukośny gradient wygląda tak samo: |d|² / dx dla wektora d gradientu.
  double _shift(Size size) {
    final dx = _period(size);
    final dy = size.height * 0.7; // od y = -1 do 0.4 w układzie Alignment
    return (dx * dx + dy * dy) / dx;
  }

  @override
  bool shouldRepaint(_HoloPainter old) =>
      old.animation != animation || old.index != index || old.strong != strong || old.animate != animate;
}

/// Mały puchar narysowany piórem i pokolorowany zakreślaczem.
class TrophyIcon extends StatelessWidget {
  const TrophyIcon({super.key, this.size = 36, this.ink = holoInk});

  final double size;
  final Color ink;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _TrophyPainter(ink, context.palette));
}

class _TrophyPainter extends CustomPainter {
  const _TrophyPainter(this.ink, this.palette);

  final Color ink;
  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final s = min(size.width, size.height) / 28;
    canvas.scale(s);
    final cup = Path()
      ..moveTo(7.5, 3.5)
      ..lineTo(20.6, 3.2)
      ..cubicTo(20.6, 11, 19, 16.5, 14, 17)
      ..cubicTo(9, 16.5, 7.6, 11, 7.5, 3.5)
      ..close();
    final foot = Path()
      ..moveTo(9, 24.8)
      ..lineTo(9.6, 21.6)
      ..lineTo(18.7, 21.4)
      ..lineTo(19.3, 24.6)
      ..close();
    final lines = Path()
      ..moveTo(8, 6)
      ..cubicTo(2, 5, 2.5, 14, 9.5, 14)
      ..moveTo(20, 6)
      ..cubicTo(26, 5, 25.5, 14, 18.5, 14)
      ..moveTo(14, 17)
      ..lineTo(14.2, 21.5);
    final fill = Paint()..color = const Color(0xFFFFD21F);
    final material = palette.material
      ..sketch(canvas, ink, (pen) => canvas.drawPath(lines, pen.line..strokeWidth = 1.9), scale: s);
    canvas
      ..drawPath(cup, fill)
      ..drawPath(foot, fill);
    material.sketch(canvas, ink, (pen) {
      canvas
        ..drawPath(cup, pen.line..strokeWidth = 1.9)
        ..drawPath(foot, pen.line);
    }, scale: s);
  }

  @override
  bool shouldRepaint(_TrophyPainter old) => old.ink != ink || old.palette != palette;
}
