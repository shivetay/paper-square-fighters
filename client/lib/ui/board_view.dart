// Plansza meczu narysowana w zeszycie: kratka zeszytu przez cały ekran, pole gry obwiedzione
// ołówkiem, kratki rysowane stylem ich właściciela. Nowa kratka „dopisuje się”, a przejęta najpierw znika pod gumką.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../game/board.dart';
import '../net/cosmetics.dart';
import 'board_paper.dart';
import 'materials.dart';
import 'notebook.dart';
import 'palette.dart';
import 'pens.dart';
import 'surface.dart';

/// Czas wymazania kratki przejętej przez rywala i czas dopisania nowej kratki.
const eraseMs = 80;
const drawMs = 180;

/// Przesunięcie kolejnych kratek zdobytych naraz (Moment) i jego górna granica.
const staggerMs = 25;
const maxStaggerMs = 300;

/// Położenie pola gry: kwadratowe kratki tak duże, jak się da, pole na środku obszaru [area].
/// Przy obszarze bez miejsca (paski zajmują cały ekran) kratka ma bok 0.
({Rect field, double cell}) boardGeometry(Rect area, int w, int h) {
  final cell = max(0.0, min(area.width / w, area.height / h));
  final field = Rect.fromCenter(center: area.center, width: cell * w, height: cell * h);
  return (field: field, cell: cell);
}

/// Animacja jednej kratki: od kiedy (ms) i czyja była wcześniej.
class CellAnim {
  const CellAnim(this.startMs, this.from);

  final int startMs;
  final int from;

  int durationMs() => (from == empty ? 0 : eraseMs) + drawMs;
}

/// Śledzi zmiany właścicieli kratek i nadaje im animacje. Zmiany z jednej chwili (Moment, wzrost)
/// rozlewają się od bazy nowego właściciela.
class BoardAnimations {
  Board? _board;
  List<int> _snapshot = const [];
  final Map<int, CellAnim> anims = {};

  /// Porównuje planszę z poprzednim stanem. Nowa plansza (rewanż) rysuje się od razu, bez animacji.
  void sync(Board board, int nowMs) {
    if (!identical(board, _board) || _snapshot.length != board.cells.length) {
      _board = board;
      _snapshot = List.of(board.cells);
      anims.clear();
      return;
    }
    final changed = <int>[];
    for (var i = 0; i < board.cells.length; i++) {
      if (board.cells[i] != _snapshot[i]) changed.add(i);
    }
    if (changed.isEmpty) return;
    int dist(int i) {
      final base = board.bases[board.cells[i]];
      if (base == null) return 0;
      return (i % board.w - base.x).abs() + (i ~/ board.w - base.y).abs();
    }

    changed.sort((a, b) => dist(a).compareTo(dist(b)));
    for (var k = 0; k < changed.length; k++) {
      final i = changed[k];
      anims[i] = CellAnim(nowMs + min(k * staggerMs, maxStaggerMs), _snapshot[i]);
      _snapshot[i] = board.cells[i];
    }
  }

  /// Usuwa zakończone animacje. Zwraca, czy jakaś jeszcze trwa.
  bool prune(int nowMs) {
    anims.removeWhere((_, a) => nowMs - a.startMs >= a.durationMs());
    return anims.isNotEmpty;
  }
}

/// Plansza na całym dostępnym miejscu. [field]: odstępy pola gry od krawędzi (paski u góry i u dołu);
/// kratka zeszytu ciągnie się także pod paskami. [dim] przygasza kratki w trakcie Momentu.
class BoardView extends StatefulWidget {
  const BoardView({
    super.key,
    required this.board,
    this.me = playerA,
    this.field = EdgeInsets.zero,
    this.dim = 1,
    this.paper = BoardPaper.grid,
    this.myPen = CellPen.hatch,
    this.rivalPen = CellPen.hatch,
  });

  final Board board;

  /// Strona gracza: jego kratki są niebieskie, a jego baza zawsze na dole (plansza obrócona o 180° dla B).
  final int me;
  final EdgeInsets field;
  final double dim;
  final BoardPaper paper;
  final CellPen myPen;
  final CellPen rivalPen;

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> with SingleTickerProviderStateMixin {
  final _anims = BoardAnimations();
  final _doodles = DoodleCache();
  // Własny zegar: animacja kończy się także wtedy, gdy ekran meczu przestał się odświeżać (koniec meczu).
  late final Ticker _ticker = createTicker((_) {
    if (!_anims.prune(_now())) _ticker.stop();
    setState(() {});
  });

  // Czas klatki, nie zegar ściany: animacja idzie równo z rysowaniem (i z czasem w testach).
  int _now() => SchedulerBinding.instance.currentSystemFrameTimeStamp.inMilliseconds;

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = _now();
    _anims.sync(widget.board, now);
    if (_anims.anims.isNotEmpty && !_ticker.isActive) _ticker.start();
    final doodles = CustomPaint(
      size: Size.infinite,
      painter: BoardDoodlePainter(
        board: widget.board,
        me: widget.me,
        field: widget.field,
        dim: widget.dim,
        anims: _anims.anims,
        nowMs: now,
        doodles: _doodles,
        myPen: widget.myPen,
        rivalPen: widget.rivalPen,
        palette: context.palette,
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        // Tło się nie zmienia, więc nie rysuje się co klatkę razem z kratkami.
        RepaintBoundary(
          child: CustomPaint(painter: _PaperPainter(widget.paper, widget.board.w, widget.board.h, widget.field, context.palette)),
        ),
        doodles,
      ],
    );
  }
}

/// Kartka pod planszą, zgrana z jej kratkami.
class _PaperPainter extends CustomPainter {
  const _PaperPainter(this.paper, this.w, this.h, this.field, this.palette);

  final BoardPaper paper;
  final int w;
  final int h;
  final EdgeInsets field;
  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final g = boardGeometry(field.deflateRect(Offset.zero & size), w, h);
    canvas.clipRect((Offset.zero & size).deflate(palette.frame));
    // Paski zajmują cały ekran (np. telefon w poziomie): sama kartka, bez pola gry. Krok 0 zapętliłby linie.
    if (g.cell < 1) {
      paintBoardPaper(canvas, size, paper, Offset.zero, gridStep, palette: palette);
    } else {
      paintField(canvas, g.field, palette);
      paintBoardPaper(canvas, size, paper, g.field.topLeft, g.cell, palette: palette, field: g.field);
    }
  }

  @override
  bool shouldRepaint(_PaperPainter old) =>
      old.paper != paper || old.w != w || old.h != h || old.field != field || old.palette != palette;
}

class BoardDoodlePainter extends CustomPainter {
  BoardDoodlePainter({
    required this.board,
    required this.me,
    required this.field,
    required this.dim,
    required this.anims,
    required this.nowMs,
    required this.doodles,
    required this.myPen,
    required this.rivalPen,
    required this.palette,
  });

  final Board board;
  final int me;
  final EdgeInsets field;
  final double dim;
  final Map<int, CellAnim> anims;
  final int nowMs;
  final DoodleCache doodles;
  final CellPen myPen;
  final CellPen rivalPen;
  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final g = boardGeometry(field.deflateRect(Offset.zero & size), board.w, board.h);
    final f = g.field, cell = g.cell;
    if (cell < 1) return; // nie ma miejsca na pole gry

    // Pole gry obwiedzione ołówkiem.
    final edge = wobblyRect(f.inflate(2), 77, amp: 1.6);
    palette.material
        .sketch(canvas, palette.pencil.withValues(alpha: 0.8 * dim), (pen) => canvas.drawPath(edge, pen.line..strokeJoin = StrokeJoin.miter));

    final flip = me == playerB;
    for (var y = 0; y < board.h; y++) {
      for (var x = 0; x < board.w; x++) {
        final i = y * board.w + x;
        final owner = board.cells[i];
        final anim = anims[i];
        if (owner == empty && anim == null) continue;
        final sx = flip ? board.w - 1 - x : x;
        final sy = flip ? board.h - 1 - y : y;
        final rect = Rect.fromLTWH(f.left + sx * cell, f.top + sy * cell, cell, cell);
        if (board.bases[owner] == Point(x, y)) {
          paintBase(canvas, rect, owner == me ? palette.inkA : palette.inkB, sx * 31 + sy, palette, dim: dim);
          continue;
        }
        void draw(int who, {double opacity = 1, double progress = 1}) => doodles
            .cell(who == me ? myPen : rivalPen, f, cell, sx, sy, board.w)
            .paint(canvas, who == me ? palette.inkA : palette.inkB, opacity: opacity * dim, progress: progress);

        if (anim == null) {
          draw(owner);
          continue;
        }
        final t = nowMs - anim.startMs;
        if (t < 0) {
          // Czeka w kolejce rozlewania: widać jeszcze poprzedniego właściciela.
          if (anim.from != empty) draw(anim.from);
          continue;
        }
        final erase = anim.from == empty ? 0 : eraseMs;
        if (t < erase) {
          // Gumka: stary rysunek blednie pod szarą smugą.
          final e = t / erase;
          draw(anim.from, opacity: 1 - e);
          canvas.drawRect(rect.deflate(cell * 0.08), Paint()..color = palette.pencil.withValues(alpha: 0.18 * sin(pi * e)));
          continue;
        }
        if (owner == empty) continue;
        draw(owner, progress: (t - erase) / drawMs);
      }
    }
  }

  @override
  bool shouldRepaint(BoardDoodlePainter old) => true; // plansza zmienia się w miejscu (ten sam obiekt)
}

/// Baza: zamalowana w całości, podwójny krzywy obrys i gwiazdka.
void paintBase(Canvas canvas, Rect rect, Color ink, int seed, GamePalette palette, {double dim = 1}) {
  final r = rect.deflate(rect.width * 0.08);
  canvas.drawPath(wobblyRect(r, seed), Paint()..color = ink.withValues(alpha: dim));
  final outline = Paint()
    ..color = ink.withValues(alpha: dim)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  canvas.drawPath(wobblyRect(r.inflate(2), seed + 1), outline);
  canvas.drawPath(wobblyRect(r.inflate(3.5), seed + 2), outline);
  canvas.drawPath(
      _star(r.center, r.width * 0.3),
      Paint()
        ..color = palette.paper.withValues(alpha: dim)
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(1.2, r.width * 0.07)
        ..strokeJoin = StrokeJoin.round);
}

Path _star(Offset c, double radius) {
  final path = Path();
  for (var k = 0; k < 5; k++) {
    final a = -pi / 2 + k * 4 * pi / 5; // co drugi wierzchołek: gwiazdka jednym pociągnięciem
    final p = c + Offset(cos(a), sin(a)) * radius;
    k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
  }
  return path..close();
}
