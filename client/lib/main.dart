// Szkielet klienta: trening trybu Moment z botem, offline.
// Etap 1 dopracuje feel (dźwięk, animacje), etap 2 podłączy Nakamę.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'game/board.dart';
import 'game/moment.dart';

void main() => runApp(const PaperSquareFightersApp());

class PaperSquareFightersApp extends StatelessWidget {
  const PaperSquareFightersApp({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(
        title: 'Paper Square Fighters',
        debugShowCheckedModeBanner: false,
        home: TrainingScreen(),
      );
}

enum Phase { countdown, fight, finale, end }

const inkA = Color(0xFF1E4FD8); // niebieski długopis
const inkB = Color(0xFFD62828); // czerwony długopis
const paper = Color(0xFFFDFBF3);

class TrainingScreen extends StatefulWidget {
  const TrainingScreen({super.key});

  @override
  State<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends State<TrainingScreen> with SingleTickerProviderStateMixin {
  static const countdownMs = 3000;
  static const fightMs = 30000;
  static const growthEveryMs = 600;
  static const announceAheadMs = 500;

  /// Precyzja bota: odchylenie standardowe w ms (mniej = lepszy bot).
  static const botSigmaMs = 70.0;

  final _rng = Random();
  late final Ticker _ticker;
  late Board board;
  late List<MomentSpec> moments;
  Phase phase = Phase.countdown;
  int _t = 0; // ms od startu walki (ujemne w trakcie odliczania)
  int _lastGrowth = 0;
  int _nextResolve = 0;
  final Map<int, int> _playerTap = {};
  final Map<int, int> _botTap = {};
  String? lastResult; // np. "PERFEKT! +5"
  Color lastResultColor = inkA;
  String? endText;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _start();
  }

  void _start() {
    board = Board();
    moments = schedule(_rng);
    phase = Phase.countdown;
    _lastGrowth = 0;
    _nextResolve = 0;
    _playerTap.clear();
    _botTap.clear();
    lastResult = null;
    endText = null;
    if (_ticker.isActive) _ticker.stop();
    _ticker.start();
    setState(() {});
  }

  /// Bieżący Moment, w którym tap gracza się liczy (zapowiedź, zaciskanie, okno oceny).
  MomentSpec? get _current {
    for (final m in _pending) {
      if (_t >= m.startAt - announceAheadMs && _t <= m.perfectAt + okMs) return m;
    }
    return null;
  }

  Iterable<MomentSpec> get _pending => moments.skip(_nextResolve);

  void _onTick(Duration elapsed) {
    final ms = elapsed.inMilliseconds; // Ticker liczy od zera po każdym start()
    setState(() {
      _t = ms - countdownMs;
      if (phase == Phase.countdown && _t >= 0) phase = Phase.fight;
      if (phase == Phase.fight || phase == Phase.finale) _step();
    });
  }

  void _step() {
    final active = _pending.any((m) => _t >= m.startAt && _t <= m.perfectAt + okMs);
    if (phase == Phase.fight) {
      if (active) {
        _lastGrowth = _t;
      } else {
        while (_t - _lastGrowth >= growthEveryMs) {
          _lastGrowth += growthEveryMs;
          board.grow(playerA);
          board.grow(playerB);
        }
      }
    }

    // Bot "tapuje" z losowym błędem wokół idealnej chwili.
    for (final m in _pending) {
      _botTap.putIfAbsent(m.id, () => m.perfectAt + (_gauss() * botSigmaMs).round());
    }

    // Rozstrzygnij Momenty, których okno minęło.
    while (_nextResolve < moments.length && _t > moments[_nextResolve].perfectAt + okMs) {
      final m = moments[_nextResolve++];
      final a = gradeTap(m, _playerTap[m.id]);
      final b = gradeTap(m, _botTap[m.id]);
      final out = resolveMoment(m, a, b);
      if (out.winner == 0) board.claimMany(playerA, out.cells);
      if (out.winner == 1) board.claimMany(playerB, out.cells);
      board.claimMany(playerA, out.bonus[0]);
      board.claimMany(playerB, out.bonus[1]);
      lastResult = '${gradeLabel[a.grade]}  ${out.winner == 0 ? '+${out.cells}' : ''}';
      lastResultColor = out.winner == 1 ? inkB : inkA;
      if (phase == Phase.finale) {
        _finish(out.winner == null ? 'Remis' : out.winner == 0 ? 'Wygrywasz Finał!' : 'Przegrywasz Finał');
        return;
      }
    }

    if (board.isKnockedOut(playerB)) return _finish('KO! Wygrywasz');
    if (board.isKnockedOut(playerA)) return _finish('KO! Przegrywasz');

    if (phase == Phase.fight && _t >= fightMs && _nextResolve >= moments.length) {
      final a = board.score(playerA), b = board.score(playerB);
      if (a != b) return _finish(a > b ? 'Wygrana na punkty!' : 'Przegrana na punkty');
      // Remis w kratkach: jeden Moment Finałowy rozstrzyga mecz.
      phase = Phase.finale;
      final start = _t + announceAheadMs;
      moments = [...moments, MomentSpec(id: 1000, startAt: start, perfectAt: start + 1200)];
    }
  }

  double _gauss() {
    final u = 1 - _rng.nextDouble(), v = _rng.nextDouble();
    return sqrt(-2 * log(u)) * cos(2 * pi * v);
  }

  void _onTap() {
    final m = _current;
    if (m == null || _playerTap.containsKey(m.id)) return; // poza Momentem tap nic nie robi
    HapticFeedback.lightImpact();
    _playerTap[m.id] = _t;
  }

  void _finish(String text) {
    phase = Phase.end;
    endText = text;
    _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = _current;
    // Postęp zaciskania okręgu: 0 = start, 1 = idealna chwila.
    final double? ring =
        m == null || _t < m.startAt ? null : ((_t - m.startAt) / m.durationMs).clamp(0.0, 1.3).toDouble();
    final label = switch (phase) {
      Phase.countdown => '${((-_t) / 1000).ceil()}',
      Phase.fight => '0:${max(0, ((fightMs - _t) / 1000).ceil()).toString().padLeft(2, '0')}',
      Phase.finale => 'FINAŁ',
      Phase.end => endText ?? '',
    };
    return Scaffold(
      backgroundColor: paper,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    '${board.score(playerA)}  :  ${board.score(playerB)}    $label',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
                  ),
                ),
                Expanded(
                  child: AspectRatio(
                    aspectRatio: board.w / board.h,
                    child: Opacity(
                      opacity: ring != null ? 0.7 : 1, // plansza przygasa w trakcie Momentu
                      child: CustomPaint(painter: BoardPainter(board)),
                    ),
                  ),
                ),
                SizedBox(
                  height: 40,
                  child: Text(lastResult ?? '',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: lastResultColor)),
                ),
                const SizedBox(height: 120),
              ],
            ),
            Positioned(
              right: 16,
              bottom: 16,
              child: phase == Phase.end
                  ? FilledButton(onPressed: _start, child: const Text('Rewanż'))
                  : GestureDetector(
                      onTapDown: (_) => _onTap(),
                      child: SizedBox(
                        width: 150,
                        height: 150,
                        child: CustomPaint(
                          painter: MomentRingPainter(progress: ring, power: m?.multiplier ?? 1),
                          child: Center(
                            child: Container(
                              width: 90,
                              height: 90,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: inkA,
                                border: Border.all(color: Colors.black87, width: 2),
                              ),
                              alignment: Alignment.center,
                              child: const Text('TAP',
                                  style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Okrąg „ołówkiem”, który zaciska się na przycisku. Idealny tap: gdy dotknie obwódki.
class MomentRingPainter extends CustomPainter {
  MomentRingPainter({required this.progress, required this.power});

  final double? progress;
  final int power;

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress;
    if (p == null) return;
    final c = size.center(Offset.zero);
    const buttonR = 45.0;
    final maxR = size.width / 2;
    final r = maxR - (maxR - buttonR) * p;
    final pencil = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = power > 1 ? 5 : 3
      ..color = power > 1 ? const Color(0xFFB8860B) : Colors.black54;
    canvas.drawCircle(c, r, pencil);
  }

  @override
  bool shouldRepaint(MomentRingPainter old) => old.progress != progress;
}

class BoardPainter extends CustomPainter {
  BoardPainter(this.board);

  final Board board;

  static const colors = {playerA: inkA, playerB: inkB};

  @override
  void paint(Canvas canvas, Size size) {
    final cw = size.width / board.w;
    final ch = size.height / board.h;
    final grid = Paint()
      ..color = const Color(0xFF9CC3E6)
      ..strokeWidth = 1;

    for (var y = 0; y < board.h; y++) {
      for (var x = 0; x < board.w; x++) {
        final owner = board.cells[y * board.w + x];
        if (owner == empty) continue;
        final rect = Rect.fromLTWH(x * cw + 2, y * ch + 2, cw - 4, ch - 4);
        final isBase = board.bases.values.contains(Point(x, y));
        canvas.drawRect(rect, Paint()..color = colors[owner]!.withValues(alpha: isBase ? 1 : 0.75));
      }
    }
    for (var x = 0; x <= board.w; x++) {
      canvas.drawLine(Offset(x * cw, 0), Offset(x * cw, size.height), grid);
    }
    for (var y = 0; y <= board.h; y++) {
      canvas.drawLine(Offset(0, y * ch), Offset(size.width, y * ch), grid);
    }
  }

  @override
  bool shouldRepaint(BoardPainter old) => true;
}
