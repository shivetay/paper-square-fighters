// Ekran grupy (ADR 0014): kod do wysłania znajomym, tabela wyników graczy i zarządzanie dla właściciela. Bez czatu.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'crash/crash_place.dart';
import 'net/friends.dart';
import 'net/groups.dart';
import 'net/nakama_service.dart' show GameMode;
import 'net/ranking.dart' show pointsText;
import 'net/tournament.dart';
import 'purchases/group_places.dart';
import 'tournament_screen.dart';
import 'ui/friend_notes.dart';
import 'ui/group_notes.dart';
import 'ui/mode_choice.dart';
import 'ui/materials.dart';
import 'ui/more_places.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';

class GroupScreen extends StatefulWidget {
  const GroupScreen(
      {super.key,
      required this.source,
      required this.friends,
      required this.id,
      required this.match,
      this.initial,
      this.mode = GameMode.moment});

  final GroupsSource source;
  final FriendsSource friends;
  final String id;

  /// Ekran meczu turniejowego.
  final MatchScreenBuilder match;

  /// Grupa z odpowiedzi serwera po założeniu albo wejściu; null = trzeba ją pobrać.
  final GroupDetails? initial;

  /// Zakładka tabeli na starcie.
  final GameMode mode;

  @override
  State<GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends State<GroupScreen> {
  late GroupDetails? _group = widget.initial;
  late GameMode _mode = widget.mode;
  bool _busy = false; // jedna zmiana naraz
  bool _copied = false;
  int _placesSeen = groupPlacesPack.added; // dokupione miejsca, które ekran już pokazuje

  @override
  void initState() {
    super.initState();
    if (_group == null) _refresh();
    groupPlacesPack.addListener(_loadPlaces);
    groupPlacesPack.refresh();
  }

  @override
  void dispose() {
    groupPlacesPack.removeListener(_loadPlaces);
    super.dispose();
  }

  Future<void> _refresh() => _change(() {
        _placesSeen = groupPlacesPack.added;
        return widget.source.load(widget.id);
      });

  /// Po dodaniu miejsc pobiera nowy limit; w trakcie innej zmiany dopiero po niej.
  void _loadPlaces() {
    if (mounted && _placesSeen != groupPlacesPack.added) _refresh();
  }

  /// Wykonuje żądanie i pokazuje nowy stan grupy. Gdy gracza nie ma już w grupie, wraca do listy.
  Future<void> _change(Future<GroupDetails> Function() send) async {
    if (_busy) return;
    _busy = true;
    try {
      final group = await send();
      if (mounted) _show(group);
    } catch (e) {
      await _failed(e);
    } finally {
      _busy = false;
    }
    _loadPlaces();
  }

  void _show(GroupDetails group) => setState(() {
        _copied = _copied && group.code == _group?.code;
        _group = group;
      });

  Future<void> _failed(Object e) async {
    if (kDebugMode) debugPrint('Nakama: $e');
    if (!mounted) return;
    final gone = e is GroupRefused && e.error == GroupError.notFound;
    await showNote(
      context,
      title: gone ? 'Not in this group' : (e is GroupRefused ? 'Not done' : 'No connection'),
      message: gone
          ? 'The group was deleted or you were removed from it.'
          : (e is GroupRefused ? groupErrorText(e.error) : 'Try again in a moment.'),
    );
    if (mounted && (gone || _group == null)) Navigator.pop(context);
  }

  Future<void> _exit(Future<void> Function() send) async {
    if (_busy) return;
    _busy = true;
    try {
      await send();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      await _failed(e);
    } finally {
      _busy = false;
    }
  }

  Future<void> _tournament(GroupDetails g) async {
    await Navigator.push(
        context,
        MaterialPageRoute<void>(
            settings: const CrashPlace(CrashScreen.tournament),
            builder: (_) => TournamentScreen(
                source: widget.source, groupId: g.id, initial: g.tournaments, match: widget.match, mode: _mode)));
    if (mounted) await _refresh();
  }

  String _tournamentText(Tournaments all) {
    final current = all.current;
    final champion = all.last?.champion;
    if (current != null) {
      return current.waiting
          ? '${current.players.length == 1 ? '1 player is' : '${current.players.length} players are'} waiting. Join in!'
          : 'A tournament is on right now.';
    }
    return champion == null ? 'The loser is out, the winner plays on.' : 'Last winner: ${all.nick(champion)}';
  }

  Future<void> _copy(GroupDetails g) async {
    await Clipboard.setData(ClipboardData(text: g.displayCode));
    if (mounted) setState(() => _copied = true);
  }

  /// Wybór znajomych spoza grupy i dodanie ich po kolei.
  Future<void> _addFriends(GroupDetails g) async {
    if (_busy) return;
    _busy = true;
    Friend? adding;
    try {
      final all = (await widget.friends.load()).friends;
      if (!mounted) return;
      final members = {for (final m in g.members) m.userId};
      final outside = [for (final f in all) if (!members.contains(f.userId)) f];
      if (outside.isEmpty) {
        await showNote(context,
            title: 'No one to add',
            message: all.isEmpty
                ? 'Go back to Groups and invite a friend by nick first.'
                : 'All your friends are already in this group.');
        return;
      }
      final picked = await pickFriends(context, friends: outside, free: g.limit - g.members.length);
      for (final f in picked ?? const <Friend>[]) {
        adding = f;
        final group = await widget.source.addFriend(g.id, f.userId);
        if (!mounted) return;
        _show(group);
      }
    } on GroupRefused catch (e) {
      if (e.error == GroupError.notFound || adding == null || !mounted) {
        await _failed(e);
      } else {
        await showNote(context, title: '${adding.nick} not added', message: groupErrorText(e.error));
      }
    } catch (e) {
      await _failed(e);
    } finally {
      _busy = false;
    }
    _loadPlaces();
  }

  Future<void> _rename(GroupDetails g) async {
    final group = await askAndSend(context,
        title: 'Rename group',
        label: 'Group name',
        button: 'Save',
        maxLength: 20,
        initial: g.name,
        send: (name) => widget.source.rename(g.id, name));
    if (group != null && mounted) _show(group);
  }

  Future<void> _kick(GroupDetails g, GroupMember m) async {
    if (await confirmNote(context,
        title: 'Remove ${m.nick}?',
        message: 'Their points in this group will be deleted and the group will get a new code.', button: 'Remove')) {
      await _change(() => widget.source.kick(g.id, m.userId));
    }
  }

  Future<void> _leave(GroupDetails g, bool owner) async {
    final message = g.members.length == 1
        ? 'You are the only player, so the group will be deleted.'
        : owner
            ? '${g.members[1].nick} will become the owner. Your points in this group will be deleted.'
            : 'Your points in this group will be deleted.';
    if (await confirmNote(context, title: 'Leave ${g.name}?', message: message, button: 'Leave')) {
      await _exit(() => widget.source.leave(g.id));
    }
  }

  Future<void> _delete(GroupDetails g) async {
    if (await confirmNote(context,
        title: 'Delete ${g.name}?', message: 'It will disappear for every player. This cannot be undone.', button: 'Delete')) {
      await _exit(() => widget.source.delete(g.id));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: PaperBackground(
          child: SafeArea(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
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
                          child: Text(_group?.name ?? 'Group',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: bigHand(context.palette, 34, color: context.palette.inkA)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_group case final g?) ..._body(g) else Text('Loading…', style: hand(22, color: context.palette.pencil)),
                ],
              ),
            ),
          ),
        ),
      );

  List<Widget> _body(GroupDetails g) {
    final me = widget.source.userId;
    final owner = g.ownerId == me;
    final scores = g.ranking[_mode]!;
    final members = {for (final m in g.members) m.userId: m};
    return [
      Text('Group code', style: hand(20, color: context.palette.pencil)),
      Row(
        children: [
          Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(g.displayCode, style: bigHand(context.palette, 36, color: context.palette.inkB)))),
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'Copy code',
            onPressed: () => _copy(g),
            icon: InkIcon(_copied ? Icons.check : Icons.copy, color: context.palette.inkA),
          ),
          if (owner)
            IconButton(
              tooltip: 'New code',
              onPressed: () => _change(() => widget.source.newCode(g.id)),
              icon: InkIcon(Icons.refresh, color: context.palette.inkA),
            ),
        ],
      ),
      Semantics(
        liveRegion: true,
        child: Text(_copied ? 'Copied. Send it to your friends.' : 'Anyone with this code can join.',
            style: hand(18, color: context.palette.pencil)),
      ),
      if (g.members.length < g.limit) ...[
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: InkButton(label: 'Add friends', width: 200, seed: 89, onPressed: () => _addFriends(g)),
        ),
      ],
      const SizedBox(height: 20),
      Semantics(header: true, child: Text('Tournament', style: bigHand(context.palette, 26, color: context.palette.inkA))),
      Text(_tournamentText(g.tournaments), style: hand(20, color: g.tournaments.current == null ? context.palette.pencil : context.palette.inkB)),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: InkButton(label: 'Tournament', primary: true, width: 200, seed: 87, onPressed: () => _tournament(g)),
      ),
      const SizedBox(height: 20),
      Semantics(
        header: true,
        child: Text('Players ${g.members.length}/${g.limit}', style: bigHand(context.palette, 26, color: context.palette.inkA)),
      ),
      MorePlaces(group: g),
      ModeChoice(
        value: _mode,
        onChanged: (mode) => setState(() => _mode = mode),
      ),
      _ColumnLabels(kick: owner),
      for (final (i, s) in scores.indexed)
        if (members[s.userId] case final m?)
          _MemberRow(
            member: m,
            score: s,
            // Miejsce dopiero od pierwszego punktu.
            place: s.points > 0 ? i + 1 : null,
            mine: m.userId == me,
            owner: m.userId == g.ownerId,
            kickColumn: owner,
            onKick: owner && m.userId != me ? () => _kick(g, m) : null,
          ),
      const SizedBox(height: 6),
      Text('Tournament matches give points. Starts from zero every January 1.', style: hand(18, color: context.palette.pencil)),
      const SizedBox(height: 28),
      Wrap(
        spacing: 14,
        runSpacing: 14,
        children: [
          if (owner) InkButton(label: 'Rename', width: 130, seed: 73, onPressed: () => _rename(g)),
          InkButton(label: 'Leave group', width: 150, seed: 79, onPressed: () => _leave(g, owner)),
          if (owner) InkButton(label: 'Delete group', width: 150, seed: 83, onPressed: () => _delete(g)),
        ],
      ),
    ];
  }
}

const _placeWidth = 28.0;
const _pointsWidth = 64.0;
const _winsWidth = 44.0;
const _kickWidth = 48.0;

/// Liczba w kolumnie tabeli; przy dużym tekście zmniejsza się zamiast wyjść z kolumny.
class _Cell extends StatelessWidget {
  const _Cell(this.text, this.width, this.style, {this.alignment = Alignment.centerRight});

  final String text;
  final double width;
  final TextStyle style;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: Padding(
          padding: EdgeInsets.only(left: alignment == Alignment.centerRight ? 8 : 0),
          child: FittedBox(fit: BoxFit.scaleDown, alignment: alignment, child: Text(text, style: style)),
        ),
      );
}

/// Na wąskim ekranie z dużym tekstem kolumna wygranych ustępuje miejsca nickom; czytnik ekranu nadal je podaje.
bool _showWins(BuildContext context) =>
    MediaQuery.sizeOf(context).width / MediaQuery.textScalerOf(context).scale(1) >= 280;

/// Podpisy kolumn nad tabelą.
class _ColumnLabels extends StatelessWidget {
  const _ColumnLabels({required this.kick});

  final bool kick; // czy tabela ma kolumnę z usuwaniem graczy

  @override
  Widget build(BuildContext context) {
    final style = hand(18, color: context.palette.pencil);
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          children: [
            _Cell('#', _placeWidth, style, alignment: Alignment.centerLeft),
            Expanded(child: Text('Player', maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
            _Cell('Points', _pointsWidth, style),
            if (_showWins(context)) _Cell('Wins', _winsWidth, style),
            if (kick) const SizedBox(width: _kickWidth),
          ],
        ),
      ),
    );
  }
}

/// Wiersz tabeli. Własny jest zakreślony i ma dopisek „you”, żeby nie odróżniał go tylko kolor.
class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.score,
    required this.place,
    required this.mine,
    required this.owner,
    required this.kickColumn,
    this.onKick,
  });

  final GroupMember member;
  final GroupScore score;
  final int? place; // null = jeszcze bez punktów
  final bool mine;
  final bool owner;
  final bool kickColumn;
  final VoidCallback? onKick;

  @override
  Widget build(BuildContext context) {
    final ink = mine ? context.palette.inkA : context.palette.text;
    final notes = [if (mine) 'you', if (owner) 'owner'].join(' · ');
    final wins = score.wins == 1 ? '1 win' : '${score.wins} wins';
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration:
          mine ? BoxDecoration(color: context.palette.highlight, borderRadius: BorderRadius.circular(6)) : null,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              label: '${place == null ? 'No place yet' : 'Place $place'}, ${member.nick}'
                  '${notes.isEmpty ? '' : ', $notes'}, ${pointsText(score.points)}, $wins',
              excludeSemantics: true,
              child: Row(
                children: [
                  _Cell(place == null ? '–' : '$place', _placeWidth, hand(22, color: context.palette.pencil),
                      alignment: Alignment.centerLeft),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(member.nick,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: hand(22, color: ink)),
                        if (notes.isNotEmpty)
                          Text(notes, maxLines: 1, overflow: TextOverflow.ellipsis, style: hand(16, color: context.palette.pencil)),
                      ],
                    ),
                  ),
                  _Cell('${score.points}', _pointsWidth, hand(22, color: ink)),
                  if (_showWins(context)) _Cell('${score.wins}', _winsWidth, hand(22, color: context.palette.pencil)),
                ],
              ),
            ),
          ),
          if (kickColumn)
            SizedBox(
              width: _kickWidth,
              child: onKick == null
                  ? null
                  : IconButton(
                      tooltip: 'Remove ${member.nick}',
                      onPressed: onKick,
                      icon: InkIcon(Icons.close, color: context.palette.danger),
                    ),
            ),
        ],
      ),
    );
  }
}
