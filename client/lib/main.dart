// Szkielet klienta: trening z botem, offline.
// Etap 1 dopracuje feel (dźwięk, animacje), etap 2 podłączy Nakamę.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game/board.dart';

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

enum Phase { countdown, fight, overtime, end }

class TrainingScreen extends StatefulWidget {
  const TrainingScreen({super.key});

  @override
  State<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends State<TrainingScreen> {
  static const fightSeconds = 30;
  static const overtimeSeconds = 15;
  static const botTapsPerSecond = 6.0;

  late Board board;
  Phase phase = Phase.countdown;
  int secondsLeft = 3;
  String? result;
  Timer? _clock;
  Timer? _bot;
  final _rng = Random();

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    board = Board();
    phase = Phase.countdown;
    secondsLeft = 3;
    result = null;
    _clock?.cancel();
    _bot?.cancel();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    setState(() {});
  }

  void _tick() {
    setState(() {
      secondsLeft--;
      if (secondsLeft > 0) return;
      switch (phase) {
        case Phase.countdown:
          phase = Phase.fight;
          secondsLeft = fightSeconds;
          _startBot();
        case Phase.fight:
          phase = Phase.overtime;
          secondsLeft = overtimeSeconds;
        case Phase.overtime:
          final a = board.score(playerA), b = board.score(playerB);
          _finish(a == b ? 'Remis' : a > b ? 'Wygrana na punkty!' : 'Przegrana na punkty');
        case Phase.end:
          break;
      }
    });
  }

  void _startBot() {
    final ms = (1000 / botTapsPerSecond).round();
    _bot = Timer.periodic(Duration(milliseconds: ms), (_) {
      if (_rng.nextDouble() < 0.15) return; // trochę nieregularności
      _tap(playerB);
    });
  }

  void _tap(int player) {
    if (phase != Phase.fight && phase != Phase.overtime) return;
    final perTap = phase == Phase.overtime ? 2 : 1;
    setState(() {
      for (var i = 0; i < perTap; i++) {
        board.applyTap(player);
      }
      if (board.isKnockedOut(playerB)) _finish('KO! Wygrywasz');
      if (board.isKnockedOut(playerA)) _finish('KO! Przegrywasz');
    });
  }

  void _finish(String text) {
    phase = Phase.end;
    result = text;
    _clock?.cancel();
    _bot?.cancel();
  }

  @override
  void dispose() {
    _clock?.cancel();
    _bot?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = switch (phase) {
      Phase.countdown => '$secondsLeft',
      Phase.fight => '0:${secondsLeft.toString().padLeft(2, '0')}',
      Phase.overtime => 'DOGRYWKA $secondsLeft',
      Phase.end => result ?? '',
    };
    return Scaffold(
      backgroundColor: const Color(0xFFFDFBF3),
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
                    child: CustomPaint(painter: BoardPainter(board)),
                  ),
                ),
                const SizedBox(height: 110),
              ],
            ),
            Positioned(
              right: 20,
              bottom: 20,
              child: phase == Phase.end
                  ? FilledButton(onPressed: _start, child: const Text('Rewanż'))
                  : GestureDetector(
                      onTapDown: (_) {
                        HapticFeedback.lightImpact();
                        _tap(playerA);
                      },
                      child: Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF1E4FD8),
                          border: Border.all(color: Colors.black87, width: 2),
                        ),
                        alignment: Alignment.center,
                        child: const Text('TAP',
                            style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class BoardPainter extends CustomPainter {
  BoardPainter(this.board);

  final Board board;

  static const colors = {
    playerA: Color(0xFF1E4FD8), // niebieski długopis
    playerB: Color(0xFFD62828), // czerwony długopis
  };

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
