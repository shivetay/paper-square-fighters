// Turniej w grupie (ADR 0015): poczekalnia, drabinka i wejście do swojego meczu.
// Stan odświeża się sam co 2 s. O parach, awansie i punktach decyduje serwer.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'crash/crash_place.dart';
import 'feedback/game_feedback.dart';
import 'net/groups.dart';
import 'net/nakama_service.dart' show GameMode;
import 'net/tournament.dart';
import 'room_links.dart';
import 'ui/bracket.dart';
import 'ui/group_notes.dart';
import 'ui/mode_choice.dart';
import 'ui/materials.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';

/// Ekran meczu turniejowego; menu podaje adres serwera i awatar.
typedef MatchScreenBuilder = Widget Function(String matchId, GameMode mode);

/// Ekran nie gaśnie, gdy [on]. Bez wsparcia platformy turniej działa dalej, tylko ekran może zgasnąć.
Future<void> _keepScreenOn(bool on) async {
  try {
    await WakelockPlus.toggle(enable: on);
  } catch (e) {
    if (kDebugMode) debugPrint('Wakelock: $e');
  }
}

class TournamentScreen extends StatefulWidget {
  const TournamentScreen(
      {super.key,
      required this.source,
      required this.groupId,
      required this.initial,
      required this.match,
      this.mode = GameMode.moment,
      this.keepScreenOn = _keepScreenOn});

  final GroupsSource source;
  final String groupId;
  final Tournaments initial;
  final MatchScreenBuilder match;

  /// Tryb nowego turnieju na starcie.
  final GameMode mode;

  /// Blokada wygaszania ekranu; podmieniana w testach.
  final Future<void> Function(bool on) keepScreenOn;

  static const refreshEvery = Duration(seconds: 2);

  @override
  State<TournamentScreen> createState() => _TournamentScreenState();
}

class _TournamentScreenState extends State<TournamentScreen> {
  late Tournaments _all = widget.initial;
  late GameMode _mode = widget.mode;
  late final Timer _timer = Timer.periodic(TournamentScreen.refreshEvery, (_) => _send());
  bool _busy = false; // jedno żądanie naraz
  bool _away = false; // gracz jest w meczu albo czyta kartkę
  bool _offline = false;
  bool _interrupted = false; // turniej zniknął bez wyniku
  bool _awake = false; // ekran nie gaśnie, dopóki gracz czeka na mecz albo gra
  String? _entered; // mecz, do którego ekran już raz wszedł sam

  @override
  void initState() {
    super.initState();
    _timer; // start odświeżania
    _updateAwake();
    WidgetsBinding.instance.addPostFrameCallback((_) => _enterMyMatch());
  }

  @override
  void dispose() {
    _timer.cancel();
    if (_awake) widget.keepScreenOn(false);
    super.dispose();
  }

  Future<void> _send([TournamentAction? action]) async {
    if (_busy || _away) return;
    _busy = true;
    try {
      final all = await widget.source.tournament(widget.groupId, action: action, mode: _mode);
      if (mounted) _show(all);
    } on GroupRefused catch (e) {
      await _refused(e.error);
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      if (mounted) setState(() => _offline = true);
    } finally {
      _busy = false;
    }
    if (mounted) _enterMyMatch();
  }

  void _show(Tournaments all) {
    final before = _all.current;
    setState(() {
      _offline = false;
      if (all.current != null) {
        _interrupted = false;
      } else if (before != null && !before.waiting && all.last?.id != before.id) {
        _interrupted = true;
      }
      _all = all;
    });
    _updateAwake();
  }

  /// Zgaszony ekran zatrzymuje aplikację, a na wejście do meczu jest tylko 15 s.
  void _updateAwake() {
    final awake = _all.current?.stillIn(widget.source.userId) ?? false;
    if (awake == _awake) return;
    _awake = awake;
    widget.keepScreenOn(awake);
  }

  Future<void> _refused(GroupError error) async {
    if (!mounted) return;
    final gone = error == GroupError.notFound;
    final text = error == GroupError.full
        ? 'This tournament is full ($tournamentMaxPlayers players).'
        : groupErrorText(error);
    _away = true;
    await showNote(context,
        title: gone ? 'Not in this group' : 'Not done',
        message: gone ? 'The group was deleted or you were removed from it.' : text);
    _away = false;
    if (gone && mounted) Navigator.pop(context);
  }

  /// Do nowego meczu ekran wchodzi sam; po wyjściu z niego przed końcem zostaje przycisk.
  void _enterMyMatch() {
    final id = _all.current?.matchFor(widget.source.userId);
    if (id != null && id != _entered) _play(id);
  }

  Future<void> _play(String matchId) async {
    if (_away || !mounted) return;
    _entered = matchId;
    _away = true;
    gameFeedback.opponentFound();
    final mode = _all.current!.mode;
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            settings: CrashPlace(CrashScreen.online, mode), builder: (_) => widget.match(matchId, mode)));
    _away = false;
    roomLinks.remind();
    if (mounted) await _send();
  }

  @override
  Widget build(BuildContext context) {
    final current = _all.current;
    final last = _all.last;
    return Scaffold(
      body: PaperBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(marginX + 12, 4, 16, 24),
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.pop(context),
                    icon: InkIcon(Icons.arrow_back, color: context.palette.inkA),
                  ),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text('Tournament',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: bigHand(context.palette, 34, color: context.palette.inkA)),
                    ),
                  ),
                ],
              ),
              if (_offline)
                Semantics(
                  liveRegion: true,
                  child: Text('No connection. Trying again…', style: hand(20, color: context.palette.inkB)),
                ),
              if (_interrupted)
                Text('The tournament was interrupted. Points from finished matches stay.', style: hand(20, color: context.palette.inkB)),
              const SizedBox(height: 8),
              if (current == null) ..._newTournament() else if (current.waiting) ..._waiting(current) else ..._running(current),
              if (last != null && (current == null || current.waiting)) ..._finished(last),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _newTournament() => [
        Text('The loser is out, the winner plays on. $tournamentMinPlayers to $tournamentMaxPlayers players, about 5 minutes.',
            style: hand(20, color: context.palette.pencil)),
        Align(
          alignment: Alignment.centerLeft,
          child: ModeChoice(
            value: _mode,
            onChanged: (mode) => setState(() => _mode = mode),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: InkButton(
              label: 'New tournament', primary: true, width: 230, seed: 89, onPressed: () => _send(TournamentAction.create)),
        ),
        const SizedBox(height: 8),
        const _PointsRule(),
      ];

  List<Widget> _waiting(Tournament t) {
    final me = widget.source.userId;
    final joined = t.players.contains(me);
    final full = t.players.length >= tournamentMaxPlayers;
    final missing = tournamentMinPlayers - t.players.length;
    final minutes = (t.expiresInMs / 60000).ceil();
    return [
      _Heading('${t.mode.label} · ${t.players.length}/$tournamentMaxPlayers'),
      for (final id in t.players)
        Text('${_all.nick(id)}${id == me ? ' (you)' : ''}',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: hand(24, color: id == me ? context.palette.inkA : context.palette.text)),
      const SizedBox(height: 8),
      Semantics(
        liveRegion: true,
        child: Text(
            full && !joined
                ? 'This tournament is full.'
                : missing > 0
                ? 'Waiting for $missing more.'
                : t.creator == me
                    ? 'Start when everyone is here.'
                    : '${_all.nick(t.creator)} starts the tournament.',
            style: hand(20, color: context.palette.pencil)),
      ),
      if (joined) Text('Keep this screen open, or you may miss your match.', style: hand(20, color: context.palette.pencil)),
      Text('Closes in $minutes min.', style: hand(18, color: context.palette.pencil)),
      const SizedBox(height: 14),
      Wrap(
        spacing: 14,
        runSpacing: 14,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (!joined && !full)
            InkButton(label: 'Join', primary: true, width: 150, seed: 91, onPressed: () => _send(TournamentAction.join)),
          if (t.creator == me && missing <= 0)
            InkButton(label: 'Start', primary: true, width: 150, seed: 93, onPressed: () => _send(TournamentAction.start)),
          if (joined)
            InkButton(label: 'Leave', width: 110, seed: 97, onPressed: () => _send(TournamentAction.leave)),
        ],
      ),
      const SizedBox(height: 8),
      const _PointsRule(),
    ];
  }

  List<Widget> _running(Tournament t) {
    final me = widget.source.userId;
    final matchId = t.matchFor(me);
    final String text;
    if (matchId != null) {
      text = 'Your match is waiting!';
    } else if (t.stillIn(me)) {
      text = 'You are through. Keep this screen open, the next match starts by itself.';
    } else if (t.players.contains(me)) {
      text = 'You are out. The bracket updates by itself.';
    } else {
      text = 'The bracket updates by itself.';
    }
    return [
      Semantics(liveRegion: true, child: Text(text, style: hand(22, color: matchId != null ? context.palette.inkB : context.palette.pencil))),
      if (matchId != null) ...[
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: InkButton(label: 'Enter match', primary: true, width: 200, seed: 101, onPressed: () => _play(matchId)),
        ),
      ],
      _bracket(t),
    ];
  }

  List<Widget> _finished(Tournament t) {
    final champion = t.champion;
    return [
      const SizedBox(height: 24),
      _Heading('Last tournament · ${t.mode.label}'),
      Row(
        children: [
          InkIcon(Icons.emoji_events, color: context.palette.inkB),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
                champion == null
                    ? 'No winner this time.'
                    : '${_all.nick(champion)} won!${t.bonus ? ' +3 pts' : ''}',
                style: bigHand(context.palette, 26, color: context.palette.inkB)),
          ),
        ],
      ),
      _bracket(t),
    ];
  }

  Widget _bracket(Tournament t) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: BracketView(key: ValueKey(t.id), tournament: t, nick: _all.nick, me: widget.source.userId),
      );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, child: Text(text, style: bigHand(context.palette, 26, color: context.palette.inkA)));
}

class _PointsRule extends StatelessWidget {
  const _PointsRule();

  @override
  Widget build(BuildContext context) => Text(
      'Every match won gives 3 points in the group table. With $tournamentBonusPlayers or more players the winner gets 3 more.',
      style: hand(18, color: context.palette.pencil));
}
