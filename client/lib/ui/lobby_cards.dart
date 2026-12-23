// Karty przed meczem online w oknie z materiału motywu: szukanie rywala i potwierdzenie gotowości.
// O gotowości decyduje serwer (faza `ready`, opcode READY); karta tylko pokazuje stan. ADR 0006.

import 'dart:math';

import 'package:flutter/material.dart';

import 'materials.dart';
import 'notebook.dart';
import 'palette.dart';

/// Okno na środku, nad przygaszonym meczem. Przy niskim ekranie treść się przewija.
class _CardOverlay extends StatelessWidget {
  const _CardOverlay({required this.seed, required this.child, this.footer});

  final int seed;
  final Widget child;

  /// Stoi pod kartką, na dole ekranu; kartka nigdy na niego nie wchodzi.
  final Widget? footer;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: Colors.black38,
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => Center(
                    child: Transform.rotate(
                      angle: -0.03,
                      child: ConstrainedBox(
                        constraints:
                            BoxConstraints(maxWidth: min(330, box.maxWidth - 24), maxHeight: box.maxHeight - 24),
                        child: CustomPaint(
                          painter: PanelPainter(seed: seed, palette: context.palette),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(marginX + 12, 30, 20, 16),
                            child: SingleChildScrollView(child: child),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (footer != null) footer!,
            ],
          ),
        ),
      );
}

/// Szukanie rywala: bazgrane kształty rysują się w kółko, dopóki serwer nie znajdzie meczu.
class SearchCard extends StatelessWidget {
  const SearchCard(
      {super.key,
      required this.timeMs,
      required this.status,
      required this.onCancel,
      this.title = 'Looking for an opponent…',
      this.footer});

  final String title;

  /// Czas do animacji kształtów (ms, rośnie co klatkę).
  final int timeMs;
  final String status;
  final VoidCallback onCancel;

  /// Baner reklamowy pod kartką (ADR 0016).
  final Widget? footer;

  @override
  Widget build(BuildContext context) => _CardOverlay(
        seed: 7,
        footer: footer,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: bigHand(context.palette, 30, color: context.palette.inkA)),
            const SizedBox(height: 8),
            ExcludeSemantics(
              child: CustomPaint(size: const Size(220, 70), painter: SearchDoodlePainter(timeMs, context.palette)),
            ),
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(status, textAlign: TextAlign.center, style: hand(20, color: context.palette.pencil)),
            ),
            const SizedBox(height: 14),
            InkButton(label: 'Cancel', width: 130, seed: 59, onPressed: onCancel),
          ],
        ),
      );
}

/// Kwadrat, kółko i trójkąt rysowane po kolei długopisem; po narysowaniu wszystkich kartka się „czyści”.
class SearchDoodlePainter extends CustomPainter {
  SearchDoodlePainter(this.timeMs, this.palette);

  final int timeMs;
  final GamePalette palette;
  static const _shapeMs = 700;
  static const _cycleMs = 3 * _shapeMs + 900; // trzy kształty i chwila na pokazanie całości

  @override
  void paint(Canvas canvas, Size size) {
    final t = timeMs % _cycleMs;
    final cycle = timeMs ~/ _cycleMs; // co cykl kształty są trochę inaczej krzywe
    final s = min(size.height - 8, size.width / 3 - 16);
    final top = (size.height - s) / 2;
    final colors = [palette.inkA, palette.inkB, palette.pencil];
    for (var i = 0; i < 3; i++) {
      final p = ((t - i * _shapeMs) / _shapeMs).clamp(0.0, 1.0);
      if (p <= 0) continue;
      final cx = size.width * (i + 0.5) / 3;
      final r = Rect.fromLTWH(cx - s / 2, top, s, s);
      final seed = 70 + i + cycle * 3;
      final path = switch (i) {
        0 => wobblyRect(r, seed, amp: 2),
        1 => wobblyOval(r, seed),
        _ => _triangle(r, seed),
      };
      final drawn = partialPath(path, p);
      palette.material.sketch(canvas, colors[i], (pen) => canvas.drawPath(drawn, pen.line..strokeWidth = 2.6));
    }
  }

  static Path _triangle(Rect r, int seed) {
    final rnd = Random(seed);
    double j() => (rnd.nextDouble() - 0.5) * 4;
    return Path()
      ..moveTo(r.center.dx + j(), r.top + j())
      ..lineTo(r.right + j(), r.bottom + j())
      ..lineTo(r.left + j(), r.bottom + j())
      ..lineTo(r.center.dx + j(), r.top + 2 + j());
  }

  @override
  bool shouldRepaint(SearchDoodlePainter old) => old.timeMs != timeMs || old.palette != palette;
}

/// Pełnoekranowa karta nad przygaszonym meczem.
class ReadyCard extends StatelessWidget {
  const ReadyCard({
    super.key,
    required this.leftMs,
    required this.totalMs,
    required this.myAvatar,
    required this.rivalAvatar,
    required this.meReady,
    required this.rivalReady,
    required this.sent,
    required this.onReady,
  });

  /// Ile zostało do końca potwierdzania (zegar serwera).
  final int leftMs;
  final int totalMs;
  final Widget myAvatar;
  final Widget rivalAvatar;

  /// Kto potwierdził według serwera.
  final bool meReady;
  final bool rivalReady;

  /// Gracz już kliknął (potwierdzenie z serwera może jeszcze nie dojść).
  final bool sent;
  final VoidCallback onReady;

  @override
  Widget build(BuildContext context) {
    final left = (leftMs / totalMs).clamp(0.0, 1.0);
    final waiting = sent || meReady;
    return _CardOverlay(
      seed: 11,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Opponent found!', style: bigHand(context.palette, 30, color: context.palette.inkB)),
          Text('Ready to fight?', style: hand(22, color: context.palette.pencil)),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 14,
            children: [
              _Checked(ready: meReady, label: 'You', child: myAvatar),
              Text('vs', style: bigHand(context.palette, 26, color: context.palette.pencil)),
              _Checked(ready: rivalReady, label: 'Opponent', child: rivalAvatar),
            ],
          ),
          const SizedBox(height: 14),
          Semantics(
            label: '${(leftMs / 1000).ceil().clamp(0, 99)} s left',
            excludeSemantics: true,
            child: CustomPaint(size: const Size(double.infinity, 18), painter: _ErasedBarPainter(left, context.palette)),
          ),
          const SizedBox(height: 14),
          if (waiting)
            SizedBox(
              height: 68,
              child: Center(child: Text('Waiting for opponent…', style: hand(24, color: context.palette.inkA))),
            )
          else
            InkButton(label: 'Ready!', primary: true, width: 180, seed: 53, onPressed: onReady),
        ],
      ),
    );
  }
}

/// Awatar z odręcznym zielonym ptaszkiem, gdy gracz potwierdził.
class _Checked extends StatelessWidget {
  const _Checked({required this.ready, required this.label, required this.child});

  final bool ready;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        label: ready ? '$label: ready' : '$label: waiting',
        excludeSemantics: true,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            child,
            if (ready)
              Positioned(
                  right: -14,
                  bottom: -6,
                  child: CustomPaint(size: const Size(30, 30), painter: _CheckPainter(context.palette))),
          ],
        ),
      );
}

/// Ptaszek narysowany długopisem.
class _CheckPainter extends CustomPainter {
  const _CheckPainter(this.palette);

  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(w * 0.08, h * 0.55)
      ..quadraticBezierTo(w * 0.25, h * 0.68, w * 0.38, h * 0.9)
      ..quadraticBezierTo(w * 0.6, h * 0.4, w * 0.95, h * 0.08);
    palette.material.sketch(canvas, palette.tapGreen, (pen) => canvas.drawPath(path, pen.line..strokeWidth = 4));
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.palette != palette;
}

/// Pasek 5 s zakreskowany ołówkiem; z prawej strony „wymazywany” gumką, gdy czas mija.
class _ErasedBarPainter extends CustomPainter {
  _ErasedBarPainter(this.left, this.palette);

  final double left;
  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    final frame = wobblyRect(full.deflate(1), 61);
    palette.material.sketch(
        canvas, palette.pencil.withValues(alpha: 0.5), (pen) => canvas.drawPath(frame, pen.line
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.miter));
    final w = (size.width - 4) * left;
    if (w <= 0) return;
    // Kreskowanie ukośne w pozostałej części; ostatnie sekundy w drugim kolorze.
    final ink = left < 0.4 ? palette.inkB : palette.inkA;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(2, 2, w, size.height - 4));
    palette.material.sketch(canvas, ink, (pen) {
      pen.line.strokeWidth = 2.2;
      for (var x = -size.height; x < w + size.height; x += 5) {
        canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), pen.line);
      }
    });
    canvas.restore();
    // Smuga gumki na krawędzi wymazywania.
    canvas.drawRect(Rect.fromLTWH(2 + w, 2, min(10, size.width - 4 - w), size.height - 4),
        Paint()..color = palette.pencil.withValues(alpha: 0.08));
  }

  @override
  bool shouldRepaint(_ErasedBarPainter old) => old.left != left || old.palette != palette;
}
