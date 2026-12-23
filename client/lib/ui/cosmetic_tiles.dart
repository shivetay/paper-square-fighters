// Pola wyboru kosmetyków, wspólne dla sklepu i profilu.

import 'package:flutter/material.dart';

import '../net/cosmetics.dart';
import 'board_paper.dart';
import 'emotes.dart';
import 'materials.dart';
import 'notebook.dart';
import 'palette.dart';
import 'pens.dart';
import 'surface.dart';

/// Przy „Boards” w sklepie i profilu, gdy gracz ma inny motyw niż zeszyt.
const boardThemeNote = 'Boards show in the Notebook theme only. Your pick is saved.';

/// Rysunek w ramce z podpisem [note]. Wybrany ma ramkę w drugim kolorze i ptaszek, więc nie tylko kolor go wyróżnia.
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
                    foregroundPainter: _FramePainter(label.hashCode & 0xff, selected, context.palette),
                    child: Padding(padding: const EdgeInsets.all(8), child: child),
                  ),
                  if (note case final n?) ...[
                    const SizedBox(height: 4),
                    Text(n, textAlign: TextAlign.center, style: hand(17, color: selected ? context.palette.inkB : context.palette.pencil)),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
}

class _FramePainter extends CustomPainter {
  const _FramePainter(this.seed, this.selected, this.palette);

  final int seed;
  final bool selected;
  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = wobblyRect((Offset.zero & size).deflate(2), seed);
    final material = palette.material
      ..sketch(canvas, selected ? palette.inkB : palette.pencil.withValues(alpha: 0.6),
          (pen) => canvas.drawPath(frame, pen.line..strokeWidth = selected ? 2.6 : 1.4));
    if (!selected) return;
    final c = Offset(size.width - 10, 9);
    material.fill(canvas, Path()..addOval(Rect.fromCircle(center: c, radius: 9)), palette.paper);
    final tick = Path()
      ..moveTo(c.dx - 6, c.dy)
      ..lineTo(c.dx - 1, c.dy + 5)
      ..lineTo(c.dx + 7, c.dy - 6);
    material.sketch(canvas, palette.inkB, (pen) => canvas.drawPath(tick, pen.line..strokeWidth = 3));
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.seed != seed || old.selected != selected || old.palette != palette;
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
            EmoteIcon(emote, color: context.palette.inkA, size: 28),
            const SizedBox(width: 8),
            Flexible(child: Text(emote.text, style: hand(20, color: context.palette.inkA))),
          ],
        ),
      );
}

/// Kawałek planszy z kilkoma kratkami obu graczy, narysowanymi stylem [pen]. Bez [theme] w bieżącym motywie.
class BoardSample extends StatelessWidget {
  const BoardSample(
      {super.key, this.theme, this.paper = BoardPaper.grid, this.pen = CellPen.hatch, this.size = 96});

  final GameTheme? theme;
  final BoardPaper paper;
  final CellPen pen;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size),
      painter: _BoardSamplePainter(paper, pen, theme == null ? context.palette : paletteOf(theme!)));
}

class _BoardSamplePainter extends CustomPainter {
  const _BoardSamplePainter(this.kind, this.pen, this.palette);

  final BoardPaper kind;
  final CellPen pen;
  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas.clipRect(all);
    final cell = size.width / 5;
    paintSwatch(canvas, size, palette);
    paintBoardPaper(canvas, size, kind, Offset.zero, cell, palette: palette, field: all);
    for (final (x, y, mine) in const [
      (1, 0, false), (2, 0, false), (3, 0, false), (2, 1, false), //
      (1, 4, true), (2, 4, true), (3, 4, true), (2, 3, true), (3, 3, true),
    ]) {
      cellDoodle(pen, Rect.fromLTWH(x * cell, y * cell, cell, cell), x * 131 + y * 17)
          .paint(canvas, mine ? palette.inkA : palette.inkB);
    }
  }

  @override
  bool shouldRepaint(_BoardSamplePainter old) => old.kind != kind || old.pen != pen || old.palette != palette;
}
