// Kartki planszy (ADR 0022, 0023, 0025): papier i linie pod kratkami. Kolory graczy i rozmiar pola są zawsze te same.

import 'dart:math';
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import '../net/cosmetics.dart';
import 'notebook.dart';
import 'palette.dart';
import 'surface.dart';

/// Kartki należą do motywu zeszytu, więc zawsze mają jego kolory.
final _notebook = paletteOf(GameTheme.notebook);

/// Kolor papieru. Zawsze jasny, żeby czerwony i niebieski długopis były czytelne.
Color paperColor(BoardPaper p) => switch (p) {
      BoardPaper.grid || BoardPaper.lined || BoardPaper.millimeter => _notebook.paper,
      BoardPaper.cardboard => const Color(0xFFF5ECDA),
      BoardPaper.cream => const Color(0xFFFFF3CF),
      BoardPaper.mint => const Color(0xFFDDF5E6),
      BoardPaper.sky => const Color(0xFFDDF0FB),
      BoardPaper.lavender => const Color(0xFFECE4FA),
      BoardPaper.bristolWhite => const Color(0xFFFFFFFF),
      BoardPaper.bristolPink => const Color(0xFFFCE3EA),
    };

/// Tło ekranu meczu bez linii; te rysuje plansza, zgrane z polem gry. W innym motywie niż zeszyt kartki nie widać.
class BoardBackground extends StatelessWidget {
  const BoardBackground({super.key, required this.paper, required this.child});

  final BoardPaper paper;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ScreenSurface(painter: _BoardBackgroundPainter(context.palette, paper), child: child);
}

class _BoardBackgroundPainter extends CustomPainter {
  const _BoardBackgroundPainter(this.palette, this.kind);

  final GamePalette palette;
  final BoardPaper kind;

  @override
  void paint(Canvas canvas, Size size) => paintSurface(canvas, size, palette,
      paper: palette.theme == GameTheme.notebook ? paperColor(kind) : null);

  @override
  bool shouldRepaint(_BoardBackgroundPainter old) => old.palette != palette || old.kind != kind;
}

/// Rysuje kartkę na całym [size], a w innym motywie niż zeszyt tylko linie na jego tle. Linie o kroku [step] (> 0) przechodzą przez [origin], czyli róg pola gry [field].
void paintBoardPaper(Canvas canvas, Size size, BoardPaper kind, Offset origin, double step,
    {required GamePalette palette, Rect? field}) {
  final all = Offset.zero & size;
  void lines(Rect r, double every, Color color, {bool vertical = true, bool horizontal = true, double width = 1}) {
    final pen = Paint()
      ..color = color
      ..strokeWidth = width;
    if (vertical) {
      for (var x = origin.dx + ((r.left - origin.dx) / every).ceil() * every; x <= r.right; x += every) {
        canvas.drawLine(Offset(x, r.top), Offset(x, r.bottom), pen);
      }
    }
    if (horizontal) {
      for (var y = origin.dy + ((r.top - origin.dy) / every).ceil() * every; y <= r.bottom; y += every) {
        canvas.drawLine(Offset(r.left, y), Offset(r.right, y), pen);
      }
    }
  }

  if (palette.theme != GameTheme.notebook) return lines(all, step, palette.gridLine);
  canvas.drawRect(all, Paint()..color = paperColor(kind));

  // Gładka kartka: blade kratki tylko w polu gry, żeby było widać, ile jeszcze zostało do zdobycia.
  void faintField() {
    if (field != null) lines(field, step, Color.lerp(paperColor(kind), _notebook.pencil, 0.2)!);
  }

  switch (kind) {
    case BoardPaper.cream || BoardPaper.mint || BoardPaper.sky || BoardPaper.lavender:
      faintField();
    case BoardPaper.bristolWhite || BoardPaper.bristolPink:
      // Ziarno brystolu: drobne punkty w dwóch odcieniach, zawsze w tych samych miejscach.
      final rnd = Random(5);
      for (final tone in [Color.lerp(paperColor(kind), _notebook.pencil, 0.13)!, Color.lerp(paperColor(kind), _notebook.pencil, 0.07)!]) {
        final grain = [
          for (var k = 0; k < size.width * size.height / 90; k++)
            Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height),
        ];
        canvas.drawPoints(
            PointMode.points,
            grain,
            Paint()
              ..color = tone
              ..strokeCap = StrokeCap.round
              ..strokeWidth = 1.5);
      }
      faintField();
    case BoardPaper.grid:
      lines(all, step, _notebook.gridLine);
    case BoardPaper.lined:
      // Pionowe linie tylko w polu gry i bledsze: bez nich nie widać kratek do zdobycia.
      if (field != null) lines(field, step, _notebook.gridLine.withValues(alpha: 0.55), horizontal: false);
      lines(all, step, const Color(0xFF9CC0E2), vertical: false, width: 1.3);
    case BoardPaper.millimeter:
      lines(all, step / 5, const Color(0xFFDDEEE4), width: 0.7);
      lines(all, step, const Color(0xFF8CC3A4));
    case BoardPaper.cardboard:
      // Włókna tektury: krótkie kreski, zawsze w tych samych miejscach.
      final rnd = Random(12);
      final fibre = Paint()
        ..color = const Color(0xFFDCC8A2)
        ..strokeWidth = 1.2;
      for (var k = 0; k < size.width * size.height / 900; k++) {
        final p = Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height);
        canvas.drawLine(p, p + Offset(2 + rnd.nextDouble() * 5, rnd.nextDouble() * 3 - 1.5), fibre);
      }
      lines(all, step, const Color(0xFFCDB68C));
  }
}
