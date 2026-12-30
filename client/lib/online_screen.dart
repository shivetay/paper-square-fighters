// Mecz online: serwer (Nakama) liczy wszystko, klient pokazuje stan i wysyła tylko tapy.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'ads/ad_banner.dart';
import 'crash/crash_place.dart';
import 'crash/crash_reports.dart';
import 'feedback/game_feedback.dart';
import 'feedback/settings.dart';
import 'game/board.dart';
import 'game/combo.dart' show comboBoard;
import 'game/moment.dart' show Grade, TapResult, describeMoment;
import 'net/cosmetics.dart';
import 'net/device_id.dart';
import 'net/energy.dart';
import 'net/nakama_service.dart';
import 'net/ranking.dart';
import 'room_links.dart';
import 'ui/avatars.dart';
import 'ui/board_paper.dart';
import 'ui/board_view.dart';
import 'ui/countdown.dart';
import 'ui/energy.dart';
import 'ui/frenzy_hud.dart';
import 'ui/match_hud.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';
import 'ui/lobby_cards.dart';
import 'ui/tap_button.dart';

/// Szybki mecz: kolejka, a bez przeciwnika mecz z botem na serwerze.
class OnlineScreen extends StatefulWidget {
  const OnlineScreen({super.key, required this.host, this.avatar = 0, this.mode = GameMode.moment, this.tournamentMatch, this.roomMatch, this.net});

  final String host;

  /// Tryb gry (ADR 0009, 0019): osobne kolejki matchmakera.
  final GameMode mode;

  /// Mecz z drabinki turnieju (ADR 0015); null = szybki mecz z kolejki.
  final String? tournamentMatch;

  /// Mecz z pokoju wyzwania (ADR 0029). Ekran zwraca [AfterMatch.next], gdy gracz wraca do pokoju: po rewanż albo po
  /// meczu, który nie doszedł do skutku. Bez wartości, gdy sam wyszedł.
  final String? roomMatch;

  /// Awatar gracza wybrany w menu.
  final int avatar;

  /// Połączenie z serwerem; w testach atrapa.
  @visibleForTesting
  final NakamaService? net;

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
  late final NakamaService net = widget.net ?? NakamaService(appApi(widget.host));
  late final Ticker _ticker = createTicker((_) {
    if (phase == 'countdown') gameFeedback.countdown(phaseEndsAt - net.serverNow);
    setState(() {});
  });
  StreamSubscription<MatchMessage>? _sub;
  StreamSubscription<MatchLink>? _linkSub;
  bool _reconnecting = false; // własna przerwa w połączeniu (ADR 0031)
  bool _rivalAway = false; // przerwa rywala, według serwera

  // Serwer przysyła tylko różnice, więc rozmiar planszy musi od początku pasować do trybu.
  late final board = widget.mode == GameMode.combo ? comboBoard() : Board();
  String status = 'Connecting to server';
  String phase = 'lobby';
  int phaseStartedAt = 0; // czas serwera początku bieżącej fazy
  int phaseEndsAt = 0; // czas serwera końca odliczania lub walki
  int me = playerA;
  bool vsBot = false;
  _Moment? moment;
  bool tapped = false;
  List<int> scores = [1, 1];
  // Combo: mnożnik, który dostanie następny PERFECT gracza i rywala, z MOMENT_RESULT.
  int _myCombo = 1;
  int _rivalCombo = 1;
  int _combo = 1; // mnożnik ostatniego PERFECTA gracza; 1 = combo nie trwa
  int? _comboAt; // czas serwera, kiedy wskoczyło ostatnie combo
  String? lastResult;
  Color? lastResultColor; // null = kolor gracza
  MatchOutcome? outcome;
  Timer? _resultCard;
  int readyTotalMs = 5000;
  Set<String> readyIds = {}; // kto potwierdził gotowość według serwera
  bool _readySent = false;

  // Szał: tapy zbierane przez 100 ms i wysyłane paczką {n}; licznik tapów/s dla gracza.
  final _rate = TapRate();
  int _batch = 0;
  Timer? _batchTimer;

  bool get _frenzy => widget.mode == GameMode.frenzy;
  bool get _fighting => phase == 'fight' || phase == 'overtime';

  final _myChat = ChatController();
  final _rivalChat = ChatController();
  int _rivalAvatarIndex = 0; // z PHASE; numer spoza listy (nowsza wersja gry) to domyślny
  CellPen _rivalPen = CellPen.hatch; // z PHASE; bot rysuje długopisem

  @override
  void initState() {
    super.initState();
    _ticker.start();
    roomLinks.addListener(_onRoomLink);
    _start();
  }

  /// Link do pokoju przerywa szukanie rywala, a trwający mecz go zatrzymuje do końca.
  void _onRoomLink() {
    if (_joined == null && phase == 'lobby' && roomLinks.pending != null) Navigator.pop(context);
  }

  void _backToRoom() => Navigator.pop(context, widget.roomMatch == null ? null : AfterMatch.next);

  /// Mecz, do którego ekran wchodzi wprost; null = szukanie rywala.
  String? get _joined => widget.tournamentMatch ?? widget.roomMatch;

  Future<void> _start() async {
    try {
      await net.connect();
      _sub = net.messages.listen(_onMessage);
      _linkSub = net.links.listen(_onLink);
      final joined = _joined;
      if (joined == null) {
        await _search('10 s, then a bot match');
      } else {
        setState(() => status = 'They have 15 s to join');
        await net.joinExisting(joined);
      }
    } on QueueRefused {
      await _onNoEnergy();
    } catch (e) {
      // Graczowi bez adresu serwera i treści wyjątku; szczegóły tylko w konsoli buildu debug.
      if (kDebugMode) debugPrint('Nakama: $e');
      if (!mounted) return;
      // Spóźniony do meczu turnieju: drabinka pokaże, co dalej, i zgłosi brak sieci.
      if (widget.tournamentMatch != null) return Navigator.pop(context);
      // Mecz z pokoju już przepadł: pokój poczeka na następny.
      if (widget.roomMatch != null && e is JoinRefused) return _backToRoom();
      setState(() => status = '');
      await showNote(context, title: 'No connection', message: 'Could not connect to the server. Try again in a moment.');
      if (mounted) Navigator.pop(context, widget.roomMatch == null ? null : AfterMatch.retry); // bez serwera nie ma meczu: wracamy do menu
    }
  }

  Future<void> _search(String text) async {
    setState(() => status = text);
    await net.findMatch(mode: widget.mode);
    if (mounted && phase == 'lobby') setState(() => status = 'Opponent found, starting soon');
  }

  /// Bez energii (ADR 0017) nie ma szukania rywala: kartka ze stanem i powrót do menu.
  Future<void> _onNoEnergy() async {
    if (!mounted) return;
    setState(() => status = '');
    await showEnergyPage(context, NakamaEnergy(appApi(widget.host)));
    if (mounted) Navigator.pop(context);
  }

  void _onReady() {
    gameFeedback.confirm();
    net.ready();
    setState(() => _readySent = true);
  }

  /// Mecz przepadł przed startem (ADR 0006): kto potwierdził, szuka dalej, reszta wraca do menu.
  Future<void> _onDropped(List<String> requeue) async {
    setState(() {
      phase = 'dropped'; // karta gotowości znika
      readyIds = {};
      _readySent = false;
    });
    // Rywal nie wszedł: drabinka pokaże awans, a pokój znów na niego poczeka. Link do pokoju kończy szukanie.
    if (_joined != null || roomLinks.pending != null) {
      _backToRoom();
      return;
    }
    if (requeue.contains(net.userId)) {
      phase = 'lobby';
      try {
        await _search('Opponent did not confirm, still searching');
      } on QueueRefused {
        await _onNoEnergy();
      } catch (e) {
        if (kDebugMode) debugPrint('Nakama: $e');
        if (mounted) Navigator.pop(context);
      }
      return;
    }
    await showNote(context, title: 'Match cancelled', message: 'Readiness was not confirmed in time.');
    if (mounted) Navigator.pop(context);
  }

  void _onLink(MatchLink link) {
    setState(() {
      _reconnecting = link == MatchLink.reconnecting;
      if (link == MatchLink.online) return;
      // Trwający Moment odda SNAPSHOT, a zebrane tapy przepadają.
      moment = null;
      _batch = 0;
      if (link == MatchLink.lost) {
        phase = 'end';
        _rivalAway = false;
      }
    });
    if (link == MatchLink.lost) _onLost();
  }

  /// Mecz skończył się bez gracza. Wyniku nie zna, więc kartka go nie podaje.
  Future<void> _onLost() async {
    _batchTimer?.cancel();
    // Jak po wyniku: następny mecz turnieju może już czekać.
    if (widget.tournamentMatch != null) {
      _resultCard = Timer(const Duration(seconds: 4), () {
        if (mounted) Navigator.pop(context);
      });
    }
    await showNote(context, title: 'Connection lost', message: 'The match ended without you.');
    _resultCard?.cancel();
    if (mounted) _backToRoom();
  }

  void _onMessage(MatchMessage m) {
    final b = m.body;
    if (m.op == Op.phase && b['phase'] == 'dropped') {
      _onDropped(((b['requeue'] as List?) ?? const []).cast<String>());
      return;
    }
    setState(() {
      switch (m.op) {
        case Op.ready:
          readyIds = ((b['ready'] as List?) ?? const []).cast<String>().toSet();
        case Op.phase:
          phase = b['phase'] as String;
          phaseStartedAt = net.serverNow;
          phaseEndsAt = phaseStartedAt + ((b['seconds'] as num?) ?? 0).toInt() * 1000;
          if (phase == 'fight') gameFeedback.fightStart();
          if (phase == 'ready') {
            gameFeedback.opponentFound();
            readyTotalMs = phaseEndsAt - phaseStartedAt;
          }
          _readMatch(b);
        case Op.snapshot:
          _restore(b);
        case Op.rival:
          _rivalAway = b['away'] == true;
        case Op.stateDelta:
          for (final c in (b['changes'] as List).cast<List<dynamic>>()) {
            board.setCell((c[0] as num).toInt(), (c[1] as num).toInt(), (c[2] as num).toInt());
          }
          _readScores(b);
        case Op.emote:
          final e = Emote.values.asNameMap()[b['emote']]; // nieznana: rywal ma nowszą wersję gry
          if (e != null) _rivalChat.show(e);
        case Op.moment:
          _openMoment(b);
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
          crashReports.matchPlayed();
          gameFeedback.matchEnd(won: winner == null ? null : winner == net.userId);
          phase = 'end';
          moment = null;
          _batchTimer?.cancel();
          // Kartka z wynikiem chwilę po końcu, żeby było widać ostatni stan planszy.
          // Punkty tylko w meczu rankingowym (ADR 0011); liczy i zapisuje je serwer.
          final points = matchPoints(b, net.userId);
          _resultCard = Timer(const Duration(milliseconds: 800),
              () => _showResult(result, reason, points == null ? null : pointsLine(points.gained, points.total, points.blocked)));
      }
    });
  }

  /// Wspólne dla PHASE i SNAPSHOT: strony, wygląd rywala i paczki Szału.
  void _readMatch(Map<String, dynamic> b) {
    final sides = (b['sides'] as Map?)?.cast<String, dynamic>() ?? {};
    if (sides.containsKey(net.userId)) me = (sides[net.userId] as num).toInt();
    vsBot = sides.containsKey('bot');
    for (final MapEntry(:key, :value) in ((b['avatars'] as Map?) ?? const {}).entries) {
      final index = (value as num).toInt();
      if (key != net.userId) _rivalAvatarIndex = index >= 0 && index < avatarCount ? index : 0;
    }
    for (final MapEntry(:key, :value) in ((b['pens'] as Map?) ?? const {}).entries) {
      if (key != net.userId) _rivalPen = CellPen.parse(value);
    }
    status = '';
    if (_frenzy && _fighting) _batchTimer ??= Timer.periodic(const Duration(milliseconds: 100), (_) => _sendBatch());
  }

  void _readScores(Map<String, dynamic> b) => scores = (b['scores'] as List).map((e) => (e as num).toInt()).toList();

  void _openMoment(Map<String, dynamic> b) => moment = _Moment((b['id'] as num).toInt(), (b['startAt'] as num).toInt(),
      (b['perfectAt'] as num).toInt(), (b['power'] as num?)?.toInt() ?? 1);

  /// Powrót do meczu (ADR 0031): cały stan z serwera, bez dźwięku startu i bez napisu START.
  void _restore(Map<String, dynamic> b) {
    phase = b['phase'] as String;
    phaseEndsAt = net.serverNow + (b['leftMs'] as num).toInt();
    phaseStartedAt = phaseEndsAt - (b['seconds'] as num).toInt() * 1000;
    _readMatch(b);
    _readScores(b);
    final cells = b['cells'] as String;
    for (var i = 0; i < cells.length; i++) {
      board.setCell(i % board.w, i ~/ board.w, int.parse(cells[i]));
    }
    moment = null;
    if (b['moment'] case final Map<String, dynamic> open) {
      _openMoment(open);
      tapped = open['tapped'] == true;
    }
    if (b['combo'] case final Map<String, dynamic> next) {
      final mine = (next[me == playerA ? 'A' : 'B'] as num).toInt();
      if (mine != _myCombo) _combo = 1; // seria przerwana w czasie nieobecności
      _myCombo = mine;
      _rivalCombo = (next[me == playerA ? 'B' : 'A'] as num).toInt();
    }
    _rivalAway = b['rivalAway'] == true;
  }

  /// Awatar rywala z jego profilu; bot z serwera ma neutralną twarz (serwer nie podaje poziomu bota).
  Widget _rivalAvatar(double size) =>
      vsBot ? BotAvatar(face: BotFace.neutral, size: size) : DoodleAvatar(index: _rivalAvatarIndex, size: size, ink: context.palette.inkB);

  Future<void> _showResult(MatchOutcome result, String reason, String? points) async {
    if (!mounted) return;
    final tournament = widget.tournamentMatch != null;
    // Następny mecz turnieju może już czekać, więc kartka sama wraca do drabinki.
    if (tournament) {
      _resultCard = Timer(const Duration(seconds: 4), () {
        if (mounted) Navigator.pop(context, AfterMatch.menu);
      });
    }
    final choice = await showMatchResult(
      context,
      outcome: result,
      how: tournament && result == MatchOutcome.draw ? 'a rematch, or a draw by lot' : matchHowText[reason] ?? '',
      myScore: scores[me == playerA ? 0 : 1],
      theirScore: scores[me == playerA ? 1 : 0],
      myAvatar: DoodleAvatar(index: widget.avatar, size: 44),
      rivalAvatar: _rivalAvatar(44),
      points: points,
      tournament: tournament,
      nextLabel: widget.roomMatch == null ? 'Next match' : 'Rematch',
    );
    _resultCard?.cancel();
    if (!mounted) return;
    if (widget.roomMatch != null) {
      Navigator.pop(context, choice);
    } else if (choice == AfterMatch.next && roomLinks.pending == null) {
      // „Następny mecz” online: nowe wyszukiwanie w kolejce.
      Navigator.pushReplacement(
          context,
          MaterialPageRoute<void>(
              settings: CrashPlace(CrashScreen.online, widget.mode),
              builder: (_) => OnlineScreen(host: widget.host, avatar: widget.avatar, mode: widget.mode)));
    } else {
      Navigator.pop(context);
    }
  }

  void _showMomentResult(Map<String, dynamic> b) {
    final mine = me == playerA ? 'A' : 'B';
    final theirs = me == playerA ? 'B' : 'A';
    TapResult tap(String side) =>
        TapResult(Grade.values.byName(b['grades'][side] as String), (b['offsets'][side] as num?)?.round());

    if (b['combo'] case final Map<String, dynamic> next) {
      // Ten PERFECT dostał mnożnik zapowiedziany po poprzednim Momencie.
      _combo = tap(mine).grade == Grade.perfect ? _myCombo : 1;
      if (_combo > 1) _comboAt = net.serverNow;
      _myCombo = (next[mine] as num).toInt();
      _rivalCombo = (next[theirs] as num).toInt();
    }
    final winner = (b['winner'] as num).toInt();
    final cells = (b['cells'] as num).toInt();
    gameFeedback.momentResult(perfect: tap(mine).grade == Grade.perfect, squaresWon: winner == me && cells > 0);
    lastResult = describeMoment(
      mine: tap(mine),
      theirs: tap(theirs),
      iWon: winner == 0 ? null : winner == me,
      cells: cells,
      who: vsBot ? 'Bot' : 'Opponent',
    );
    lastResultColor = winner == 0 ? context.palette.text : winner == me ? context.palette.inkA : context.palette.inkB;
  }

  void _onTap() {
    if (_reconnecting) return;
    if (_frenzy) return _onFrenzyTap();
    final m = moment;
    if (m == null || tapped || phase == 'end') return;
    tapped = true;
    gameFeedback.tap();
    net.tap(m.id, DateTime.now().millisecondsSinceEpoch);
  }

  /// Szał: od razu wibracja, a tap trafia do najbliższej paczki. Kratki wybiera serwer.
  void _onFrenzyTap() {
    if (!_fighting) return;
    gameFeedback.frenzyTap();
    _batch++;
    _rate.add(DateTime.now().millisecondsSinceEpoch);
  }

  void _sendBatch() {
    if (_batch == 0) return;
    net.frenzyTaps(_batch);
    _batch = 0;
  }

  @override
  void dispose() {
    roomLinks.removeListener(_onRoomLink);
    _batchTimer?.cancel();
    _ticker.dispose();
    _resultCard?.cancel();
    _myChat.dispose();
    _rivalChat.dispose();
    _sub?.cancel();
    _linkSub?.cancel();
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
      'final' => 'FINAL',
      'overtime' => frenzyClock(phaseEndsAt - now, overtime: true),
      'end' => 'END',
      _ => '',
    };
    // Przerwa w połączeniu, własna albo rywala, ma pierwszeństwo przed resztą napisów pod planszą.
    final link = _reconnecting
        ? 'Reconnecting…'
        : _rivalAway
            ? 'Opponent lost connection'
            : null;
    final rate = _frenzy && _fighting ? tapRateText(_rate.perSecond(DateTime.now().millisecondsSinceEpoch)) : null;
    final mine = scores[me == playerA ? 0 : 1];
    final theirs = scores[me == playerA ? 1 : 0];
    final end = outcome == null ? null : matchOutcomeTitle(outcome!, context.palette);
    return Scaffold(
      body: BoardBackground(
        paper: gameSettings.cosmetics.board,
        child: Stack(children: [
          SafeArea(
            child: MatchLayout(
              top: MatchTopBar(
                myScore: mine,
                theirScore: theirs,
                label: label,
                rivalAvatar: _rivalAvatar(52),
                rivalName: vsBot ? 'Bot' : 'Opponent',
                rivalChat: _rivalChat,
                rivalCombo: _rivalCombo,
              ),
              board: (field) => BoardView(
                board: board,
                me: me,
                field: field,
                paper: gameSettings.cosmetics.board,
                myPen: gameSettings.cosmetics.pen,
                rivalPen: _rivalPen,
                dim: m != null && now >= m.startAt ? 0.6 : 1, // plansza przygasa w trakcie Momentu
              ),
              overlay: Stack(fit: StackFit.expand, children: [
                DoodleCountdown(
                  leftMs: phase == 'countdown' ? phaseEndsAt - now : null,
                  sinceStartMs: phase == 'fight' ? now - phaseStartedAt : null,
                ),
                ComboFlash(multiplier: _combo, sinceMs: _comboAt == null ? null : now - _comboAt!),
              ]),
              bottomHeight: 170 + 8 + resultSlotHeight,
              bottom: MatchBottomBar(
                result: MatchResultText(end?.$1 ?? link ?? (status.isNotEmpty ? status : rate ?? lastResult ?? ''),
                    style: hand(end != null ? 28 : 19, color: end?.$2 ?? (link == null ? lastResultColor : context.palette.text) ?? context.palette.inkA)),
                avatar: widget.avatar,
                chat: _myChat,
                emotes: gameSettings.cosmetics.emotes,
                onSend: net.emote,
                combo: _combo,
                nextCombo: _myCombo,
                actionSize: 170,
                action: DoodleTapButton(
                  size: 170,
                  onTap: _onTap,
                  active: _frenzy ? _fighting && !_reconnecting : m != null && !tapped,
                  ring: ring,
                  power: m?.power ?? 1,
                  combo: _myCombo,
                  faint: m != null && now < m.startAt,
                ),
              ),
            ),
          ),
          // Szukanie rywala: kartka z bazgranymi kształtami, dopóki serwer nie zacznie meczu.
          if (phase == 'lobby' && status.isNotEmpty)
            Positioned.fill(
              child: SearchCard(
                timeMs: DateTime.now().millisecondsSinceEpoch,
                title: _joined == null ? 'Looking for an opponent…' : 'Waiting for your opponent…',
                status: link ?? status,
                onCancel: () => Navigator.pop(context),
                footer: const AdBanner(), // nigdy na karcie gotowości ani w meczu (ADR 0016)
              ),
            ),
          // Potwierdzenie gotowości (mecz z matchmakera, ADR 0006).
          if (phase == 'ready')
            Positioned.fill(
              child: ReadyCard(
                leftMs: phaseEndsAt - now,
                totalMs: readyTotalMs,
                myAvatar: DoodleAvatar(index: widget.avatar, size: 56),
                rivalAvatar: _rivalAvatar(56),
                meReady: readyIds.contains(net.userId),
                rivalReady: readyIds.any((id) => id != net.userId),
                sent: _readySent,
                onReady: _onReady,
              ),
            ),
        ]),
      ),
    );
  }
}
