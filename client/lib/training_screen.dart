// Trening offline z botem: cała logika liczona w telefonie, bez serwera.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'game/board.dart';
import 'game/moment.dart';
import 'ui/avatars.dart';
import 'ui/countdown.dart';
import 'ui/match_hud.dart';
import 'ui/notebook.dart';
import 'ui/painters.dart';

enum Phase { countdown, fight, finale, end }

class TrainingScreen extends StatefulWidget {
  const TrainingScreen({super.key, this.botSigmaMs = 70, this.botFace = BotFace.neutral, this.avatar = 0});

  /// Precyzja bota: odchylenie standardowe tapu w ms (mniej = lepszy bot).
  final double botSigmaMs;

  /// Twarz bota: zdradza poziom, z którym gracz się mierzy.
  final BotFace botFace;

  /// Awatar gracza wybrany w menu.
  final int avatar;

  @override
  State<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends State<TrainingScreen> with SingleTickerProviderStateMixin {
  static const countdownMs = 3000;
  static const fightMs = 30000;
  static const growthEveryMs = 600;
  static const announceAheadMs = 500;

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

  final _myChat = ChatController();
  final _botChat = ChatController();
  Timer? _botReply;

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
    _botReply?.cancel(); // spóźniona odpowiedź bota nie wchodzi w rewanż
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
      if (phase == Phase.countdown && _t >= 0) {
        phase = Phase.fight;
        HapticFeedback.mediumImpact(); // START!
      }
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
      _botTap.putIfAbsent(m.id, () => m.perfectAt + (_gauss() * widget.botSigmaMs).round());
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

  /// Bot czasem odpowiada na wiadomość gracza, z chwilą „namysłu”.
  void _onSend(QuickMessage _) {
    if (_botReply?.isActive ?? false) return;
    if (_rng.nextDouble() > 0.6) return;
    const replies = [QuickMessage.haha, QuickMessage.hello, QuickMessage.niceMove, QuickMessage.gg];
    _botReply = Timer(Duration(milliseconds: 700 + _rng.nextInt(800)),
        () => _botChat.say(replies[_rng.nextInt(replies.length)]));
  }

  void _finish(String text) {
    phase = Phase.end;
    endText = text;
    _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _botReply?.cancel();
    _myChat.dispose();
    _botChat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = _current;
    // Postęp zaciskania okręgu: 0 = start, 1 = idealna chwila.
    final double? ring =
        m == null || _t < m.startAt ? null : ((_t - m.startAt) / m.durationMs).clamp(0.0, 1.3).toDouble();
    final label = switch (phase) {
      Phase.countdown => '', // cyfry odliczania są na planszy
      Phase.fight => '0:${max(0, ((fightMs - _t) / 1000).ceil()).toString().padLeft(2, '0')}',
      Phase.finale => 'FINAŁ',
      Phase.end => 'KONIEC',
    };
    final end = endText;
    return Scaffold(
      backgroundColor: paper,
      body: SafeArea(
        child: MatchLayout(
          top: MatchTopBar(
            myScore: board.score(playerA),
            theirScore: board.score(playerB),
            label: label,
            rivalAvatar: BotAvatar(face: widget.botFace, size: 52),
            rivalName: 'Bot',
            rivalChat: _botChat,
          ),
          board: AspectRatio(
            aspectRatio: board.w / board.h,
            child: Opacity(
              opacity: ring != null ? 0.7 : 1, // plansza przygasa w trakcie Momentu
              child: CustomPaint(painter: BoardPainter(board)),
            ),
          ),
          overlay: DoodleCountdown(
            leftMs: phase == Phase.countdown ? -_t : null,
            sinceStartMs: phase == Phase.fight ? _t : null,
          ),
          bottomHeight: 150 + 8 + 40,
          bottom: MatchBottomBar(
            result: Center(
              child: Text(end ?? lastResult ?? '',
                  style: hand(end != null ? 28 : 26, color: end != null ? Colors.black87 : lastResultColor)),
            ),
            avatar: widget.avatar,
            chat: _myChat,
            onSend: _onSend,
            actionSize: 150,
            action: phase == Phase.end
                ? InkButton(label: 'Rewanż', primary: true, width: 140, seed: 31, onPressed: _start)
                // Listener zamiast GestureDetector: tap liczy się w chwili dotknięcia, bez czekania na gest.
                : Listener(
                    onPointerDown: (_) => _onTap(),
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
        ),
      ),
    );
  }
}
