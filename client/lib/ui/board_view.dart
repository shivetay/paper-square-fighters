// Plansza meczu narysowana w zeszycie: kratka zeszytu przez cały ekran, pole gry obwiedzione
// ołówkiem, kratki kreskowane długopisem. Nowa kratka „dopisuje się”, a przejęta najpierw znika pod gumką.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../game/board.dart';
import '../net/cosmetics.dart';
import 'board_paper.dart';
import 'notebook.dart';
import 'painters.dart';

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
  });

  final Board board;

  /// Strona gracza: jego kratki są niebieskie, a jego baza zawsze na dole (plansza obrócona o 180° dla B).
  final int me;
  final EdgeInsets field;
  final double dim;
  final BoardPaper paper;

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> with SingleTickerProviderStateMixin {
  final _anims = BoardAnimations();
  final _hatches = HatchCache();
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
        hatches: _hatches,
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        // Kartka się nie zmienia, więc nie rysuje się co klatkę razem z kratkami.
        RepaintBoundary(
          child: CustomPaint(painter: _PaperPainter(widget.paper, widget.board.w, widget.board.h, widget.field)),
        ),
        doodles,
      ],
    );
  }
}

/// Kartka pod planszą, zgrana z jej kratkami.
class _PaperPainter extends CustomPainter {
  const _PaperPainter(this.paper, this.w, this.h, this.field);

  final BoardPaper paper;
  final int w;
  final int h;
  final EdgeInsets field;

  @override
  void paint(Canvas canvas, Size size) {
    final g = boardGeometry(field.deflateRect(Offset.zero & size), w, h);
    canvas.clipRect(Offset.zero & size);
    // Paski zajmują cały ekran (np. telefon w poziomie): sama kartka, bez pola gry. Krok 0 zapętliłby linie.
    if (g.cell < 1) {
      paintBoardPaper(canvas, size, paper, Offset.zero, gridStep);
    } else {
      paintBoardPaper(canvas, size, paper, g.field.topLeft, g.cell, field: g.field);
    }
  }

  @override
  bool shouldRepaint(_PaperPainter old) =>
      old.paper != paper || old.w != w || old.h != h || old.field != field;
}

/// Obrys i kreskowanie kratek liczone raz dla danego rozmiaru pola, a nie co klatkę.
class HatchCache {
  Rect? _field;
  final Map<int, Path> _paths = {};

  Path hatch(Rect field, double cell, int x, int y, int w) {
    if (field != _field) {
      _field = field;
      _paths.clear();
    }
    return _paths.putIfAbsent(y * w + x, () {
      final r = Rect.fromLTWH(field.left + x * cell, field.top + y * cell, cell, cell);
      // Krzywy kwadrat wokół kreskowania, żeby kratka czytała się jako kwadrat, a nie plama.
      return wobblyRect(r.deflate(cell * 0.09), x * 131 + y * 17, amp: max(0.6, cell * 0.03))
        ..addPath(hatchPath(r.deflate(cell * 0.16), Random(x * 131 + y * 17 + 7), cell), Offset.zero);
    });
  }
}

/// Zygzak ukośnych kresek przez prostokąt [r], jak zamalowywanie długopisem jednym pociągnięciem.
Path hatchPath(Rect r, Random rnd, double cell) {
  final step = max(3.0, cell / 4.2);
  double j() => (rnd.nextDouble() - 0.5) * cell * 0.08;
  final path = Path();
  var first = true;
  var up = true;
  // Przekątne x + y = d (w układzie prostokąta) od lewego dolnego do prawego górnego rogu.
  for (var d = step * (0.3 + rnd.nextDouble() * 0.4); d < r.width + r.height; d += step) {
    // Końce przekątnej: na lewej lub dolnej krawędzi i na górnej lub prawej.
    final a = Offset(r.left + max(0, d - r.height), r.bottom - min(d, r.height));
    final b = Offset(r.left + min(d, r.width), r.bottom - max(0, d - r.width));
    final from = up ? a : b;
    final to = up ? b : a;
    if (first) {
      path.moveTo(from.dx + j(), from.dy + j());
      first = false;
    } else {
      path.lineTo(from.dx + j(), from.dy + j());
    }
    path.lineTo(to.dx + j(), to.dy + j());
    up = !up;
  }
  return path;
}

class BoardDoodlePainter extends CustomPainter {
  BoardDoodlePainter({
    required this.board,
    required this.me,
    required this.field,
    required this.dim,
    required this.anims,
    required this.nowMs,
    required this.hatches,
  });

  final Board board;
  final int me;
  final EdgeInsets field;
  final double dim;
  final Map<int, CellAnim> anims;
  final int nowMs;
  final HatchCache hatches;

  @override
  void paint(Canvas canvas, Size size) {
    final g = boardGeometry(field.deflateRect(Offset.zero & size), board.w, board.h);
    final f = g.field, cell = g.cell;
    if (cell < 1) return; // nie ma miejsca na pole gry

    // Pole gry obwiedzione ołówkiem.
    canvas.drawPath(
        wobblyRect(f.inflate(2), 77, amp: 1.6),
        Paint()
          ..color = pencil.withValues(alpha: 0.8 * dim)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);

    final flip = me == playerB;
    final stroke = max(1.4, cell * 0.085);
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
          _base(canvas, rect, owner == me ? inkA : inkB, sx * 31 + sy);
          continue;
        }
        final hatch = hatches.hatch(f, cell, sx, sy, board.w);
        Paint pen(int who, double alpha) => Paint()
          ..color = (who == me ? inkA : inkB).withValues(alpha: alpha * dim)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;

        if (anim == null) {
          canvas.drawPath(hatch, pen(owner, 0.85));
          continue;
        }
        final t = nowMs - anim.startMs;
        if (t < 0) {
          // Czeka w kolejce rozlewania: widać jeszcze poprzedniego właściciela.
          if (anim.from != empty) canvas.drawPath(hatch, pen(anim.from, 0.85));
          continue;
        }
        final erase = anim.from == empty ? 0 : eraseMs;
        if (t < erase) {
          // Gumka: stare kreski bledną pod szarą smugą.
          final e = t / erase;
          canvas.drawPath(hatch, pen(anim.from, 0.85 * (1 - e)));
          canvas.drawRect(rect.deflate(cell * 0.08), Paint()..color = pencil.withValues(alpha: 0.18 * sin(pi * e)));
          continue;
        }
        if (owner == empty) continue;
        canvas.drawPath(partialPath(hatch, (t - erase) / drawMs), pen(owner, 0.85));
      }
    }
  }

  /// Baza: zamalowana w całości, podwójny krzywy obrys i gwiazdka.
  void _base(Canvas canvas, Rect rect, Color ink, int seed) {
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
          ..color = paper.withValues(alpha: dim)
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(1.2, r.width * 0.07)
          ..strokeJoin = StrokeJoin.round);
  }

  static Path _star(Offset c, double radius) {
    final path = Path();
    for (var k = 0; k < 5; k++) {
      final a = -pi / 2 + k * 4 * pi / 5; // co drugi wierzchołek: gwiazdka jednym pociągnięciem
      final p = c + Offset(cos(a), sin(a)) * radius;
      k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  @override
  bool shouldRepaint(BoardDoodlePainter old) => true; // plansza zmienia się w miejscu (ten sam obiekt)
}
