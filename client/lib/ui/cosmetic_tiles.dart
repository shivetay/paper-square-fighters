// Pola wyboru kosmetyków, wspólne dla sklepu i profilu.

import 'package:flutter/material.dart';

import '../net/cosmetics.dart';
import 'board_paper.dart';
import 'emotes.dart';
import 'notebook.dart';
import 'painters.dart';
import 'pens.dart';

/// Rysunek w ramce z podpisem [note]. Wybrany ma czerwoną ramkę i ptaszek, więc nie tylko kolor go wyróżnia.
class PickTile extends StatelessWidget {
  const PickTile({
    super.key,
    required this.label,
    required this.child,
    required this.selected,
    required this.onTap,
    this.note,
    this.width,
  });

  /// Opis dla czytnika ekranu.
  final String label;
  final Widget child;
  final bool selected;

  /// null = nie da się wybrać (gracz tego nie ma).
  final VoidCallback? onTap;
  final String? note;
  final double? width;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        enabled: onTap != null,
        label: note == null ? label : '$label, $note',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: SizedBox(
              width: width,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CustomPaint(
                    foregroundPainter: _FramePainter(label.hashCode & 0xff, selected),
                    child: Padding(padding: const EdgeInsets.all(8), child: child),
                  ),
                  if (note case final n?) ...[
                    const SizedBox(height: 4),
                    Text(n, textAlign: TextAlign.center, style: hand(17, color: selected ? inkB : pencil)),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
}

class _FramePainter extends CustomPainter {
  const _FramePainter(this.seed, this.selected);

  final int seed;
  final bool selected;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = selected ? 2.6 : 1.4
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = selected ? inkB : pencil.withValues(alpha: 0.6);
    canvas.drawPath(wobblyRect((Offset.zero & size).deflate(2), seed), pen);
    if (!selected) return;
    final c = Offset(size.width - 10, 9);
    canvas.drawCircle(c, 9, Paint()..color = paper);
    canvas.drawPath(
        Path()
          ..moveTo(c.dx - 6, c.dy)
          ..lineTo(c.dx - 1, c.dy + 5)
          ..lineTo(c.dx + 7, c.dy - 6),
        pen..strokeWidth = 3);
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.seed != seed || old.selected != selected;
}

/// Emotka z tekstem, tak jak na liście w meczu.
class EmoteSample extends StatelessWidget {
  const EmoteSample(this.emote, {super.key});

  final Emote emote;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 34),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            EmoteIcon(emote, color: inkA, size: 28),
            const SizedBox(width: 8),
            Flexible(child: Text(emote.text, style: hand(20, color: inkA))),
          ],
        ),
      );
}

/// Kawałek kartki z kilkoma kratkami obu graczy, narysowanymi stylem [pen].
class BoardSample extends StatelessWidget {
  const BoardSample({super.key, this.paper = BoardPaper.grid, this.pen = CellPen.hatch, this.size = 96});

  final BoardPaper paper;
  final CellPen pen;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _BoardSamplePainter(paper, pen));
}

class _BoardSamplePainter extends CustomPainter {
  const _BoardSamplePainter(this.kind, this.pen);

  final BoardPaper kind;
  final CellPen pen;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final cell = size.width / 5;
    paintBoardPaper(canvas, size, kind, Offset.zero, cell, field: Offset.zero & size);
    for (final (x, y, ink) in const [
      (1, 0, inkB), (2, 0, inkB), (3, 0, inkB), (2, 1, inkB), //
      (1, 4, inkA), (2, 4, inkA), (3, 4, inkA), (2, 3, inkA), (3, 3, inkA),
    ]) {
      cellDoodle(pen, Rect.fromLTWH(x * cell, y * cell, cell, cell), x * 131 + y * 17).paint(canvas, ink);
    }
  }

  @override
  bool shouldRepaint(_BoardSamplePainter old) => old.kind != kind || old.pen != pen;
}
