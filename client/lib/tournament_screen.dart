// Turniej w grupie (ADR 0015): poczekalnia, drabinka i wejście do swojego meczu.
// Stan odświeża się sam co 2 s. O parach, awansie i punktach decyduje serwer.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'feedback/game_feedback.dart';
import 'net/groups.dart';
import 'net/nakama_service.dart' show GameMode;
import 'net/tournament.dart';
import 'ui/group_notes.dart';
import 'ui/notebook.dart';
import 'ui/painters.dart';

/// Ekran meczu turniejowego; menu podaje adres serwera i awatar.
typedef MatchScreenBuilder = Widget Function(String matchId, GameMode mode);

class TournamentScreen extends StatefulWidget {
  const TournamentScreen(
      {super.key,
      required this.source,
      required this.groupId,
      required this.initial,
      required this.match,
      this.mode = GameMode.moment});

  final GroupsSource source;
  final String groupId;
  final Tournaments initial;
  final MatchScreenBuilder match;

  /// Tryb nowego turnieju na starcie.
  final GameMode mode;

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
  String? _entered; // mecz, do którego ekran już raz wszedł sam

  @override
  void initState() {
    super.initState();
    _timer; // start odświeżania
    WidgetsBinding.instance.addPostFrameCallback((_) => _enterMyMatch());
  }

  @override
  void dispose() {
    _timer.cancel();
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
  }

  Future<void> _refused(GroupError error) async {
    if (!mounted) return;
    final gone = error == GroupError.notFound;
    _away = true;
    await showTornNote(context,
        title: gone ? 'Not in this group' : 'Not done',
        message: gone ? 'The group was deleted or you were removed from it.' : groupErrorText(error));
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
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => widget.match(matchId, mode)));
    _away = false;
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
                    icon: const Icon(Icons.arrow_back, color: inkA),
                  ),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text('Tournament',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: hand(34, color: inkA)),
                    ),
                  ),
                ],
              ),
              if (_offline)
                Semantics(
                  liveRegion: true,
                  child: Text('No connection. Trying again…', style: hand(20, color: inkB)),
                ),
              if (_interrupted)
                Text('The tournament was interrupted. Points from finished matches stay.', style: hand(20, color: inkB)),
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
        Text('The loser is out, the winner plays on. $tournamentMinPlayers to $groupMembersMax players, about 5 minutes.',
            style: hand(20, color: pencil)),
        Align(
          alignment: Alignment.centerLeft,
          child: CircledChoice<GameMode>(
            options: const [(GameMode.moment, 'Moment'), (GameMode.frenzy, 'Frenzy')],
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
    final missing = tournamentMinPlayers - t.players.length;
    final minutes = (t.expiresInMs / 60000).ceil();
    return [
      _Heading('${_modeName(t.mode)} · ${t.players.length}/$groupMembersMax'),
      for (final id in t.players)
        Text('${_all.nick(id)}${id == me ? ' (you)' : ''}',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: hand(24, color: id == me ? inkA : Colors.black87)),
      const SizedBox(height: 8),
      Semantics(
        liveRegion: true,
        child: Text(
            missing > 0
                ? 'Waiting for $missing more.'
                : t.creator == me
                    ? 'Start when everyone is here.'
                    : '${_all.nick(t.creator)} starts the tournament.',
            style: hand(20, color: pencil)),
      ),
      if (joined) Text('Keep this screen open, or you may miss your match.', style: hand(20, color: pencil)),
      Text('Closes in $minutes min.', style: hand(18, color: pencil)),
      const SizedBox(height: 14),
      Wrap(
        spacing: 14,
        runSpacing: 14,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (!joined)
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
    final playing = t.rounds.last.any((p) => p.has(me) && (p.end == null || p.winner == me));
    final String text;
    if (matchId != null) {
      text = 'Your match is waiting!';
    } else if (playing) {
      text = 'You are through. Keep this screen open, the next match starts by itself.';
    } else if (t.players.contains(me)) {
      text = 'You are out. The bracket updates by itself.';
    } else {
      text = 'The bracket updates by itself.';
    }
    return [
      Semantics(liveRegion: true, child: Text(text, style: hand(22, color: matchId != null ? inkB : pencil))),
      if (matchId != null) ...[
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: InkButton(label: 'Enter match', primary: true, width: 200, seed: 101, onPressed: () => _play(matchId)),
        ),
      ],
      ..._bracket(t),
    ];
  }

  List<Widget> _finished(Tournament t) {
    final champion = t.champion;
    return [
      const SizedBox(height: 24),
      _Heading('Last tournament · ${_modeName(t.mode)}'),
      Row(
        children: [
          const Icon(Icons.emoji_events, color: inkB),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
                champion == null
                    ? 'No winner: nobody came to the last match.'
                    : '${_all.nick(champion)} won!${t.bonus ? ' +3 pts' : ''}',
                style: hand(26, color: inkB)),
          ),
        ],
      ),
      ..._bracket(t),
    ];
  }

  /// Rundy od ostatniej: najnowsza jest od razu widoczna.
  List<Widget> _bracket(Tournament t) => [
        for (final round in t.rounds.reversed) ...[
          const SizedBox(height: 16),
          _Heading(switch (round.length) { 1 => 'Final', 2 => 'Semifinals', <= 4 => 'Quarterfinals', _ => 'First round' }),
          for (final p in round)
            if (p.b != null) _PairRow(pair: p, all: _all, me: widget.source.userId),
          if (round.any((p) => p.b == null))
            Text(
                'Straight to the next round: ${[for (final p in round) if (p.b == null) _all.nick(p.a)].join(', ')}',
                style: hand(18, color: pencil)),
        ],
      ];
}

String _modeName(GameMode mode) => mode == GameMode.moment ? 'Moment' : 'Frenzy';

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Semantics(header: true, child: Text(text, style: hand(26, color: inkA)));
}

class _PointsRule extends StatelessWidget {
  const _PointsRule();

  @override
  Widget build(BuildContext context) => Text(
      'Every match won gives 3 points in the group table. With $tournamentBonusPlayers or more players the winner gets 3 more.',
      style: hand(18, color: pencil));
}

/// Para: przegrany jest przekreślony, żeby wyniku nie pokazywał tylko kolor. Własna para jest zakreślona.
class _PairRow extends StatelessWidget {
  const _PairRow({required this.pair, required this.all, required this.me});

  final TournamentPair pair;
  final Tournaments all;
  final String? me;

  @override
  Widget build(BuildContext context) {
    final p = pair;
    final score = p.score;
    final middle = p.end == null ? 'vs' : (score == null ? '–' : '${score.$1} : ${score.$2}');
    final note = switch (p.end) {
      PairEnd.noShow => p.winner == null ? 'nobody came' : 'the opponent did not come',
      PairEnd.lots => 'two draws, decided by lot',
      _ => null,
    };
    Widget name(String id, TextAlign align) {
      final out = p.end != null && p.winner != id;
      return Expanded(
        child: Text(all.nick(id),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: align,
            style: hand(22, color: out ? pencil : (id == me ? inkA : Colors.black87))
                .copyWith(decoration: out ? TextDecoration.lineThrough : null)),
      );
    }

    final winner = p.winner;
    return Semantics(
      label: '${all.nick(p.a)} against ${all.nick(p.b!)}, '
          '${p.end == null ? 'playing' : winner == null ? 'no winner' : '${all.nick(winner)} won'}'
          '${score == null ? '' : ', $middle'}${note == null ? '' : ', $note'}',
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: p.has(me)
            ? BoxDecoration(color: marker.withValues(alpha: 0.8), borderRadius: BorderRadius.circular(6))
            : null,
        child: Column(
          children: [
            Row(
              children: [
                name(p.a, TextAlign.left),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(middle, style: hand(20, color: pencil)),
                ),
                name(p.b!, TextAlign.right),
              ],
            ),
            if (note != null) Text(note, style: hand(16, color: pencil)),
          ],
        ),
      ),
    );
  }
}
