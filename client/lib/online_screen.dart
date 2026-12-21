// Mecz online: serwer (Nakama) liczy wszystko, klient pokazuje stan i wysyła tylko tapy.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'game/board.dart';
import 'game/moment.dart' show Grade, gradeLabel;
import 'net/nakama_service.dart';
import 'ui/avatars.dart';
import 'ui/countdown.dart';
import 'ui/match_hud.dart';
import 'ui/notebook.dart';
import 'ui/painters.dart';
import 'ui/tap_button.dart';

/// Szybki mecz: kolejka, a bez przeciwnika mecz z botem na serwerze.
class OnlineScreen extends StatefulWidget {
  const OnlineScreen({super.key, required this.host, this.avatar = 0});

  final String host;

  /// Awatar gracza wybrany w menu.
  final int avatar;

  @override
  State<OnlineScreen> createState() => _OnlineScreenState();
}

class _Moment {
  _Moment(this.id, this.startAt, this.perfectAt, this.power);

  final int id;
  final int startAt; // czas serwera, ms
  final int perfectAt;
  final int power;
}

class _OnlineScreenState extends State<OnlineScreen> with SingleTickerProviderStateMixin {
  late final NakamaService net = NakamaService(widget.host);
  late final Ticker _ticker = createTicker((_) => setState(() {}));
  StreamSubscription<MatchMessage>? _sub;

  final board = Board();
  String status = 'Łączę z serwerem...';
  String phase = 'lobby';
  int phaseStartedAt = 0; // czas serwera początku bieżącej fazy
  int phaseEndsAt = 0; // czas serwera końca odliczania lub walki
  int me = playerA;
  bool vsBot = false;
  _Moment? moment;
  bool tapped = false;
  List<int> scores = [1, 1];
  String? lastResult;
  Color lastResultColor = inkA;
  MatchOutcome? outcome;
  Timer? _resultCard;

  // Wiadomości widzi na razie tylko gracz: wysyłanie do rywala wymaga opcode'u na serwerze (osobna zmiana).
  final _myChat = ChatController();

  @override
  void initState() {
    super.initState();
    _ticker.start();
    _start();
  }

  Future<void> _start() async {
    try {
      await net.connect();
      _sub = net.messages.listen(_onMessage);
      setState(() => status = 'Szukam przeciwnika (10 s, potem bot)...');
      await net.findMatch();
      if (mounted && phase == 'lobby') setState(() => status = 'Czekam na start...');
    } catch (e) {
      // Graczowi bez adresu serwera i treści wyjątku; szczegóły tylko w konsoli buildu debug.
      if (kDebugMode) debugPrint('Nakama: $e');
      if (!mounted) return;
      setState(() => status = '');
      await showTornNote(context, title: 'Brak połączenia', message: 'Nie udało się połączyć z serwerem. Spróbuj za chwilę.');
      if (mounted) Navigator.pop(context); // bez serwera nie ma meczu: wracamy do menu
    }
  }

  void _onMessage(MatchMessage m) {
    final b = m.body;
    setState(() {
      switch (m.op) {
        case Op.phase:
          phase = b['phase'] as String;
          phaseStartedAt = net.serverNow;
          phaseEndsAt = phaseStartedAt + ((b['seconds'] as num?) ?? 0).toInt() * 1000;
          if (phase == 'fight') HapticFeedback.mediumImpact(); // START!
          final sides = (b['sides'] as Map?)?.cast<String, dynamic>() ?? {};
          if (sides.containsKey(net.userId)) me = (sides[net.userId] as num).toInt();
          vsBot = sides.containsKey('bot');
          status = '';
        case Op.stateDelta:
          for (final c in (b['changes'] as List).cast<List<dynamic>>()) {
            board.setCell((c[0] as num).toInt(), (c[1] as num).toInt(), (c[2] as num).toInt());
          }
          scores = (b['scores'] as List).map((e) => (e as num).toInt()).toList();
        case Op.moment:
          moment = _Moment((b['id'] as num).toInt(), (b['startAt'] as num).toInt(), (b['perfectAt'] as num).toInt(),
              (b['power'] as num?)?.toInt() ?? 1);
          tapped = false;
        case Op.momentResult:
          _showMomentResult(b);
          moment = null;
        case Op.result:
          final winner = b['winner'] as String?;
          final reason = b['reason'] as String;
          final result = winner == null
              ? MatchOutcome.draw
              : winner == net.userId
                  ? MatchOutcome.win
                  : MatchOutcome.loss;
          outcome = result;
          phase = 'end';
          moment = null;
          // Kartka z wynikiem chwilę po końcu, żeby było widać ostatni stan planszy.
          _resultCard = Timer(const Duration(milliseconds: 800), () => _showResult(result, reason));
      }
    });
  }

  /// Awatar rywala. Etap 2: awatar z jego profilu w Nakamie. Do tego czasu rywal ma domyślny,
  /// a bot z serwera neutralną twarz (serwer nie podaje poziomu bota).
  Widget _rivalAvatar(double size) =>
      vsBot ? BotAvatar(face: BotFace.neutral, size: size) : DoodleAvatar(index: 0, size: size, ink: inkB);

  Future<void> _showResult(MatchOutcome result, String reason) async {
    if (!mounted) return;
    final choice = await showMatchResult(
      context,
      outcome: result,
      how: matchHowText[reason] ?? '',
      myScore: scores[me == playerA ? 0 : 1],
      theirScore: scores[me == playerA ? 1 : 0],
      myAvatar: DoodleAvatar(index: widget.avatar, size: 44),
      rivalAvatar: _rivalAvatar(44),
    );
    if (!mounted) return;
    if (choice == AfterMatch.next) {
      // „Następny mecz” online: nowe wyszukiwanie w kolejce. Rewanż z tym samym rywalem to etap 2.
      Navigator.pushReplacement(
          context, MaterialPageRoute<void>(builder: (_) => OnlineScreen(host: widget.host, avatar: widget.avatar)));
    } else {
      Navigator.pop(context);
    }
  }

  void _showMomentResult(Map<String, dynamic> b) {
    final mine = me == playerA ? 'A' : 'B';
    final theirs = me == playerA ? 'B' : 'A';
    String fmt(String side) {
      final g = Grade.values.byName(b['grades'][side] as String);
      final off = b['offsets'][side];
      return off == null ? 'brak tapu' : '${gradeLabel[g]} (${(off as num).round()} ms)';
    }

    final winner = (b['winner'] as num).toInt();
    final cells = (b['cells'] as num).toInt();
    final who = vsBot ? 'Bot' : 'Rywal';
    final head = winner == 0 ? 'Nikt nic nie zyskuje' : winner == me ? 'Ty +$cells' : '$who +$cells';
    lastResult = '$head\nTy: ${fmt(mine)}. $who: ${fmt(theirs)}';
    lastResultColor = winner == 0 ? Colors.black87 : winner == me ? inkA : inkB;
  }

  void _onTap() {
    final m = moment;
    if (m == null || tapped || phase == 'end') return;
    tapped = true;
    HapticFeedback.lightImpact();
    net.tap(m.id, DateTime.now().millisecondsSinceEpoch);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _resultCard?.cancel();
    _myChat.dispose();
    _sub?.cancel();
    net.leave().whenComplete(net.close).ignore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = net.serverNow;
    final m = moment;
    final double? ring = m == null || tapped
        ? null
        : now < m.startAt
            ? 0.0
            : ((now - m.startAt) / (m.perfectAt - m.startAt)).clamp(0.0, 1.3).toDouble();
    final secs = ((phaseEndsAt - now) / 1000).ceil().clamp(0, 99);
    final label = switch (phase) {
      'countdown' => '', // cyfry odliczania są na planszy
      'fight' => '0:${secs.toString().padLeft(2, '0')}',
      'final' => 'FINAŁ',
      'end' => 'KONIEC',
      _ => '',
    };
    final mine = scores[me == playerA ? 0 : 1];
    final theirs = scores[me == playerA ? 1 : 0];
    final end = outcome == null ? null : matchOutcomeTitle[outcome]!;
    return Scaffold(
      backgroundColor: paper,
      body: SafeArea(
        child: MatchLayout(
          top: MatchTopBar(
            myScore: mine,
            theirScore: theirs,
            label: label,
            rivalAvatar: _rivalAvatar(52),
            rivalName: vsBot ? 'Bot' : 'Rywal',
          ),
          board: AspectRatio(
            aspectRatio: board.w / board.h,
            child: Opacity(
              opacity: m != null && now >= m.startAt ? 0.6 : 1, // plansza przygasa w trakcie Momentu
              child: CustomPaint(painter: BoardPainter(board, me: me)),
            ),
          ),
          overlay: DoodleCountdown(
            leftMs: phase == 'countdown' ? phaseEndsAt - now : null,
            sinceStartMs: phase == 'fight' ? now - phaseStartedAt : null,
          ),
          bottomHeight: 170 + 8 + 48,
          bottom: MatchBottomBar(
            result: Center(
              child: Text(end?.$1 ?? (status.isNotEmpty ? status : lastResult ?? ''),
                  textAlign: TextAlign.center, style: hand(end != null ? 28 : 19, color: end?.$2 ?? lastResultColor)),
            ),
            avatar: widget.avatar,
            chat: _myChat,
            actionSize: 170,
            action: DoodleTapButton(
              size: 170,
              onTap: _onTap,
              active: m != null && !tapped,
              ring: ring,
              power: m?.power ?? 1,
              faint: m != null && now < m.startAt,
            ),
          ),
        ),
      ),
    );
  }
}
