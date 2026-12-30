// Trening offline z botem w trybie Moment i Combo: cała logika liczona w telefonie, bez serwera.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'crash/crash_reports.dart';
import 'feedback/game_feedback.dart';
import 'feedback/settings.dart';
import 'game/board.dart';
import 'game/combo.dart';
import 'game/moment.dart';
import 'room_links.dart';
import 'net/cosmetics.dart';
import 'ui/avatars.dart';
import 'ui/board_paper.dart';
import 'ui/board_view.dart';
import 'ui/countdown.dart';
import 'ui/match_hud.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';
import 'ui/tap_button.dart';
import 'ui/tutorial_note.dart';

enum Phase { countdown, fight, finale, end }

class TrainingScreen extends StatefulWidget {
  const TrainingScreen({super.key, this.combo = false, this.botSigmaMs = 70, this.botFace = BotFace.neutral, this.avatar = 0, this.quick = false});

  /// Tryb Combo zamiast Momentu: duża plansza i mnożnik za serię PERFECTÓW (ADR 0019).
  final bool combo;

  /// Precyzja bota: odchylenie standardowe tapu w ms (mniej = lepszy bot).
  final double botSigmaMs;

  /// Twarz bota: zdradza poziom, z którym gracz się mierzy.
  final BotFace botFace;

  /// Awatar gracza wybrany w menu.
  final int avatar;

  /// Mecz rozgrzewki z „Quick match” (ADR 0028). Po ostatnim „Next match” zamyka ekran z [AfterMatch.next].
  final bool quick;

  @override
  State<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends State<TrainingScreen> with SingleTickerProviderStateMixin {
  static const countdownMs = 3000;
  static const fightMs = 30000;
  static const momentGrowthEveryMs = 600;
  static const announceAheadMs = 500;
  static const _tapSize = 150.0;
  static const _lateTapMs = 800; // tak długo po objaśnionym Momencie tap to jeszcze spóźnienie

  final _rng = Random();
  late final Ticker _ticker;
  late Board board;
  late List<MomentSpec> moments;
  Phase phase = Phase.countdown;
  int _t = 0; // ms od startu walki (ujemne w trakcie odliczania)
  int _from = 0; // _t, od którego Ticker liczy; pauza na karteczkę zatrzymuje Ticker i przesuwa ten punkt
  int _lastGrowth = 0;
  int _nextResolve = 0;
  (int, int) _streaks = (0, 0); // Combo: serie PERFECTÓW gracza i bota
  int _combo = 1; // Combo: mnożnik ostatniego PERFECTA gracza; 1 = combo nie trwa
  int? _comboAt; // kiedy (_t) wskoczyło ostatnie combo
  final Map<int, int> _playerTap = {};
  final Map<int, int> _botTap = {};
  String? lastResult; // np. "Bot +4\nTy: PERFEKT! (22 ms). Bot: PERFEKT! (9 ms)"
  Color? lastResultColor; // null = kolor gracza
  MatchOutcome? _outcome;
  Timer? _resultCard;

  // Samouczek (ADR 0028).
  TutorialNote? _note; // karteczka, na której stoi mecz
  int? _explained; // id Momentu objaśnionego karteczką „ring”
  String? _tip; // podpowiedź po objaśnionym Momencie
  int _tipAt = 0;
  bool _lastTip = false; // przy podwójnym Momencie pokaże się karteczka „last”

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
    board = widget.combo ? comboBoard() : Board();
    moments = widget.combo ? comboSchedule(_rng) : schedule(_rng);
    _streaks = (0, 0);
    _combo = 1;
    _comboAt = null;
    phase = Phase.countdown;
    _lastGrowth = 0;
    _nextResolve = 0;
    _playerTap.clear();
    _botTap.clear();
    lastResult = null;
    _outcome = null;
    _resultCard?.cancel();
    _botReply?.cancel(); // spóźniona odpowiedź bota nie wchodzi w rewanż
    _note = startNote(widget.combo ? TutorialNote.combo : TutorialNote.moment);
    _explained = null;
    _tip = null;
    _lastTip = _note != TutorialNote.moment && !gameSettings.noteSeen(TutorialNote.last);
    _runFrom(-countdownMs);
    setState(() {});
  }

  /// Ustawia zegar meczu na [t] i puszcza go, chyba że czeka karteczka.
  void _runFrom(int t) {
    _t = _from = t;
    if (_ticker.isActive) _ticker.stop();
    if (_note == null) _ticker.start();
  }

  void _closeNote() {
    final note = _note!;
    gameSettings.markNote(note);
    setState(() {
      _note = null;
      // Okrąg rusza od zapowiedzi. Plansza nie urośnie drugi raz, bo _lastGrowth stoi na starcie okręgu.
      _runFrom(note == TutorialNote.ring ? moments[_nextResolve].startAt - announceAheadMs : -countdownMs);
    });
  }

  /// Pierwszy okrąg: mecz staje dokładnie na jego starcie.
  void _pauseForRing() {
    if (gameSettings.noteSeen(TutorialNote.ring) || _nextResolve >= moments.length) return;
    final m = moments[_nextResolve];
    if (_t < m.startAt) return;
    _note = TutorialNote.ring;
    _explained = m.id;
    _playerTap.remove(m.id); // tap z zapowiedzi, sprzed objaśnienia, nie jest falstartem
    _runFrom(m.startAt);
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
    setState(() {
      _t = _from + elapsed.inMilliseconds; // Ticker liczy od zera po każdym start()
      if (phase == Phase.countdown) gameFeedback.countdown(-_t);
      if (phase == Phase.countdown && _t >= 0) {
        phase = Phase.fight;
        gameFeedback.fightStart();
      }
      _pauseForRing();
      if (phase == Phase.fight || phase == Phase.finale) _step();
    });
  }

  void _step() {
    final active = _pending.any((m) => _t >= m.startAt && _t <= m.perfectAt + okMs);
    if (phase == Phase.fight) {
      if (active) {
        _lastGrowth = _t;
      } else {
        final growthEveryMs = widget.combo ? comboGrowthEveryMs : momentGrowthEveryMs;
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
      final combo = widget.combo ? resolveCombo(m, a, b, _streaks) : null;
      if (combo != null) {
        _combo = a.grade == Grade.perfect ? comboNext(_streaks.$1) : 1;
        if (_combo > 1) _comboAt = _t;
        _streaks = combo.streaks;
      }
      final out = combo?.outcome ?? resolveMoment(m, a, b);
      // Ile kratek zwycięzca faktycznie zamalował (czubek i piramida), a nie siła oceny (ADR 0008).
      final gained = out.winner == null ? 0 : board.claimMany(out.winner == 0 ? playerA : playerB, out.cells);
      if (out.winner == 0 && gained > 0) gameFeedback.squaresWon();
      board.claimMany(playerA, out.bonus[0]);
      board.claimMany(playerB, out.bonus[1]);
      lastResult = describeMoment(
          mine: a, theirs: b, iWon: out.winner == null ? null : out.winner == 0, cells: gained, who: 'Bot');
      if (m.id == _explained) {
        _tip = tapTip(m, _playerTap[m.id], iWon: out.winner == null ? null : out.winner == 0);
        _tipAt = _t;
      }
      if (_lastTip && m.multiplier > 1) {
        _lastTip = false;
        gameSettings.markNote(TutorialNote.last);
      }
      lastResultColor = out.winner == 1 ? context.palette.inkB : context.palette.inkA;
      if (phase == Phase.finale) {
        _finish(
            out.winner == null
                ? MatchOutcome.draw
                : out.winner == 0
                    ? MatchOutcome.win
                    : MatchOutcome.loss,
            'final');
        return;
      }
    }

    if (board.isKnockedOut(playerB)) return _finish(MatchOutcome.win, 'ko');
    if (board.isKnockedOut(playerA)) return _finish(MatchOutcome.loss, 'ko');

    if (phase == Phase.fight && _t >= fightMs && _nextResolve >= moments.length) {
      final a = board.score(playerA), b = board.score(playerB);
      if (a != b) return _finish(a > b ? MatchOutcome.win : MatchOutcome.loss, 'cells');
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
    // Okno oceny już minęło, ale gracz tapnął, tylko za późno.
    if (m == null && _tip == noTapTip && _t - _tipAt < _lateTapMs) _tip = tooLateTip;
    if (m == null || _playerTap.containsKey(m.id)) return; // poza Momentem tap nic nie robi
    gameFeedback.tap();
    // Trening ocenia lokalnie, więc PERFECT! czuć od razu po tapie. Ocena jest ta sama co przy rozstrzygnięciu.
    if (gradeTap(m, _t).grade == Grade.perfect) gameFeedback.perfect();
    _playerTap[m.id] = _t;
  }

  /// Bot czasem odpowiada na wiadomość gracza, z chwilą „namysłu”.
  void _onSend(Emote _) {
    if (_botReply?.isActive ?? false) return;
    if (_rng.nextDouble() > 0.6) return;
    const replies = [Emote.haha, Emote.hello, Emote.niceMove, Emote.gg];
    _botReply = Timer(Duration(milliseconds: 700 + _rng.nextInt(800)),
        () => _botChat.say(replies[_rng.nextInt(replies.length)]));
  }

  void _finish(MatchOutcome outcome, String how) {
    phase = Phase.end;
    _outcome = outcome;
    gameSettings.countBotMatch();
    crashReports.matchPlayed();
    gameFeedback.matchEnd(won: outcome == MatchOutcome.draw ? null : outcome == MatchOutcome.win);
    _ticker.stop();
    // Kartka z wynikiem chwilę po końcu, żeby było widać ostatni stan planszy.
    _resultCard = Timer(const Duration(milliseconds: 800), () => _showResult(outcome, how));
  }

  Future<void> _showResult(MatchOutcome outcome, String how) async {
    if (!mounted) return;
    final ready = widget.quick && gameSettings.warmupDone;
    final choice = await showMatchResult(
      context,
      outcome: outcome,
      how: matchHowText[how] ?? '',
      myScore: board.score(playerA),
      theirScore: board.score(playerB),
      myAvatar: DoodleAvatar(index: widget.avatar, size: 44),
      rivalAvatar: BotAvatar(face: widget.botFace, size: 44),
      note: ready ? warmupDoneLine : null,
    );
    if (!mounted) return;
    // „Następny mecz” offline: nowy mecz z tym samym poziomem bota. Po rozgrzewce rywala szuka już menu.
    if (roomLinks.pending != null) {
      Navigator.pop(context); // pokój z linku klikniętego w trakcie meczu
    } else if (choice == AfterMatch.next && !ready) {
      _start();
    } else {
      Navigator.pop(context, choice);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _resultCard?.cancel();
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
      Phase.finale => 'FINAL',
      Phase.end => 'END',
    };
    final end = _outcome == null ? null : matchOutcomeTitle(_outcome!, context.palette);
    return Scaffold(
      body: BoardBackground(
        paper: gameSettings.cosmetics.board,
        child: SafeArea(
          child: MatchLayout(
            top: MatchTopBar(
              myScore: board.score(playerA),
              theirScore: board.score(playerB),
              label: label,
              rivalAvatar: BotAvatar(face: widget.botFace, size: 52),
              rivalName: 'Bot',
              rivalChat: _botChat,
              rivalCombo: comboNext(_streaks.$2),
            ),
            board: (field) => BoardView(
              board: board,
              field: field,
              paper: gameSettings.cosmetics.board,
              myPen: gameSettings.cosmetics.pen,
              dim: ring != null ? 0.7 : 1, // plansza przygasa w trakcie Momentu
            ),
            overlay: Stack(fit: StackFit.expand, children: [
              DoodleCountdown(
                leftMs: phase == Phase.countdown && _note == null ? -_t : null,
                sinceStartMs: phase == Phase.fight ? _t : null,
              ),
              ComboFlash(multiplier: _combo, sinceMs: _comboAt == null ? null : _t - _comboAt!),
              if (_tip case final tip? when phase != Phase.end && _t - _tipAt < tapTipMs)
                IgnorePointer(
                  child: Align(
                    alignment: const Alignment(0, -0.3),
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 260), child: StickyNote(tip)),
                  ),
                ),
            ]),
            bottomHeight: _tapSize + 8 + resultSlotHeight,
            bottom: MatchBottomBar(
              result: MatchResultText(end?.$1 ?? lastResult ?? '',
                  style: hand(end != null ? 28 : 19, color: end?.$2 ?? lastResultColor ?? context.palette.inkA)),
              avatar: widget.avatar,
              chat: _myChat,
              emotes: gameSettings.cosmetics.emotes,
              onSend: _onSend,
              combo: _combo,
              nextCombo: comboNext(_streaks.$1),
              tip: _lastTip && (m?.multiplier ?? 1) > 1 ? const TutorialCard(TutorialNote.last) : null,
              actionSize: _tapSize,
              action: DoodleTapButton(
                size: _tapSize,
                onTap: _onTap,
                active: phase != Phase.end && m != null && !_playerTap.containsKey(m.id),
                ring: phase == Phase.end ? null : ring,
                power: m?.multiplier ?? 1,
                combo: comboNext(_streaks.$1),
              ),
            ),
            cover: switch (_note) {
              null => null,
              final note => TutorialPause(note,
                  onClose: _closeNote, tapSize: note == TutorialNote.ring ? _tapSize : null),
            },
          ),
        ),
      ),
    );
  }
}
