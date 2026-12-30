// Trening offline w trybie Szał (ADR 0009): gracz kontra bot, zasady z portu w Dart, bez serwera.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'crash/crash_reports.dart';
import 'feedback/game_feedback.dart';
import 'feedback/settings.dart';
import 'game/board.dart';
import 'game/frenzy.dart';
import 'room_links.dart';
import 'ui/avatars.dart';
import 'ui/board_paper.dart';
import 'ui/board_view.dart';
import 'ui/countdown.dart';
import 'ui/frenzy_hud.dart';
import 'ui/match_hud.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';
import 'ui/tap_button.dart';
import 'ui/tutorial_note.dart';

class FrenzyTrainingScreen extends StatefulWidget {
  const FrenzyTrainingScreen({super.key, this.botTapsPerS = 7, this.botFace = BotFace.neutral, this.avatar = 0, this.quick = false});

  /// Tempo bota w tapach na sekundę (łatwy 5, normalny 7, trudny 9).
  final int botTapsPerS;

  /// Twarz bota: zdradza poziom, z którym gracz się mierzy.
  final BotFace botFace;

  /// Awatar gracza wybrany w menu.
  final int avatar;

  /// Mecz rozgrzewki z „Quick match” (ADR 0028). Po ostatnim „Next match” zamyka ekran z [AfterMatch.next].
  final bool quick;

  @override
  State<FrenzyTrainingScreen> createState() => _FrenzyTrainingScreenState();
}

class _FrenzyTrainingScreenState extends State<FrenzyTrainingScreen> with SingleTickerProviderStateMixin {
  static const countdownMs = 3000;

  final _rng = Random();
  final _rate = TapRate();
  late final Ticker _ticker;
  late FrenzyMatch match;
  int _t = -countdownMs; // ms od startu walki (ujemne w trakcie odliczania)
  int _clockMs = 0; // czas Tickera, do licznika tapów/s
  MatchOutcome? _outcome;
  Timer? _resultCard;
  TutorialNote? _note; // karteczka samouczka, na której stoi mecz
  final _myChat = ChatController();
  final _botChat = ChatController();

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _start();
  }

  void _start() {
    match = FrenzyMatch(seed: _rng.nextInt(1 << 31), botTapsPerS: widget.botTapsPerS, random: _rng.nextDouble);
    _t = -countdownMs;
    _clockMs = 0;
    _outcome = null;
    _rate.clear();
    _resultCard?.cancel();
    if (_ticker.isActive) _ticker.stop();
    _note = startNote(TutorialNote.frenzy);
    if (_note == null) _ticker.start();
    setState(() {});
  }

  void _closeNote() {
    gameSettings.markNote(_note!);
    setState(() => _note = null);
    _ticker.start();
  }

  bool get _fighting => _t >= 0 && match.result == null;

  void _onTick(Duration elapsed) {
    setState(() {
      _clockMs = elapsed.inMilliseconds; // Ticker liczy od zera po każdym start()
      final wasCountdown = _t < 0;
      _t = _clockMs - countdownMs;
      if (_t < 0) gameFeedback.countdown(-_t);
      if (wasCountdown && _t >= 0) gameFeedback.fightStart();
      // Tick po ticku co 100 ms czasu walki, jak pętla meczu na serwerze.
      while (_t >= 0 && match.result == null && match.nextTickMs <= _t) {
        match.step();
      }
      final result = match.result;
      if (result != null && _outcome == null) _finish(result);
    });
  }

  void _onTap() {
    if (!_fighting) return;
    gameFeedback.frenzyTap();
    match.tap();
    _rate.add(_clockMs);
  }

  void _finish(FrenzyVerdict result) {
    final outcome = result.winner == playerA
        ? MatchOutcome.win
        : result.winner == playerB
            ? MatchOutcome.loss
            : MatchOutcome.draw;
    _outcome = outcome;
    gameSettings.countBotMatch();
    crashReports.matchPlayed();
    gameFeedback.matchEnd(won: outcome == MatchOutcome.draw ? null : outcome == MatchOutcome.win);
    _ticker.stop();
    // Kartka z wynikiem chwilę po końcu, żeby było widać ostatni stan planszy.
    _resultCard = Timer(const Duration(milliseconds: 800), () => _showResult(outcome, result.reason));
  }

  Future<void> _showResult(MatchOutcome outcome, String how) async {
    if (!mounted) return;
    final ready = widget.quick && gameSettings.warmupDone;
    final choice = await showMatchResult(
      context,
      outcome: outcome,
      how: matchHowText[how] ?? '',
      myScore: match.board.score(playerA),
      theirScore: match.board.score(playerB),
      myAvatar: DoodleAvatar(index: widget.avatar, size: 44),
      rivalAvatar: BotAvatar(face: widget.botFace, size: 44),
      note: ready ? warmupDoneLine : null,
    );
    if (!mounted) return;
    // Po rozgrzewce rywala szuka już menu.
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
    _myChat.dispose();
    _botChat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final board = match.board;
    final label = _t < 0
        ? '' // cyfry odliczania są na planszy
        : match.result != null
            ? 'END'
            : frenzyClock((match.overtime ? frenzyOvertimeMs : frenzyFightMs) - match.phaseMs,
                overtime: match.overtime);
    final end = _outcome == null ? null : matchOutcomeTitle(_outcome!, context.palette);
    final rate = _t < 0 ? '' : tapRateText(_rate.perSecond(_clockMs));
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
            ),
            board: (field) => BoardView(
                board: board, field: field, paper: gameSettings.cosmetics.board, myPen: gameSettings.cosmetics.pen),
            overlay: DoodleCountdown(leftMs: _t < 0 && _note == null ? -_t : null, sinceStartMs: _t >= 0 ? _t : null),
            bottomHeight: 170 + 8 + resultSlotHeight,
            bottom: MatchBottomBar(
              result: MatchResultText(end?.$1 ?? rate,
                  style: hand(end != null ? 28 : 24, color: end?.$2 ?? context.palette.inkA)),
              avatar: widget.avatar,
              chat: _myChat,
              emotes: gameSettings.cosmetics.emotes,
              actionSize: 170,
              action: DoodleTapButton(size: 170, onTap: _onTap, active: _fighting),
            ),
            cover: _note == null ? null : TutorialPause(_note!, onClose: _closeNote),
          ),
        ),
      ),
    );
  }
}
