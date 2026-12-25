// Własne grupy (ADR 0014) z zakładaniem i wejściem kodem oraz znajomi i zaproszenia (ADR 0026).

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'crash/crash_place.dart';
import 'group_screen.dart';
import 'net/friends.dart';
import 'net/groups.dart';
import 'net/nakama_service.dart' show GameMode;
import 'tournament_screen.dart' show MatchScreenBuilder;
import 'ui/friend_notes.dart';
import 'ui/group_notes.dart';
import 'ui/materials.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';

class GroupsScreen extends StatefulWidget {
  const GroupsScreen(
      {super.key, required this.source, required this.friends, required this.match, this.mode = GameMode.moment});

  final GroupsSource source;
  final FriendsSource friends;

  /// Ekran meczu turniejowego.
  final MatchScreenBuilder match;

  /// Zakładka tabeli na starcie: tryb z przełącznika w menu.
  final GameMode mode;

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  List<GroupSummary>? _groups;

  /// null = jeszcze nie wiadomo; przy [_friendsFailed] nie udało się ich wczytać.
  Friends? _friends;
  bool _friendsFailed = false;
  bool _busy = false; // jedna zmiana naraz

  @override
  void initState() {
    super.initState();
    _load();
    _loadFriends();
  }

  Future<void> _load() async {
    try {
      final groups = await widget.source.list();
      if (mounted) setState(() => _groups = groups);
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      if (!mounted) return;
      await showNote(context, title: 'No connection', message: 'Could not load your groups. Try again in a moment.');
      if (mounted) Navigator.pop(context);
    }
  }

  /// Osobno od grup: serwer bez znajomych nie może zamknąć całego ekranu.
  Future<void> _loadFriends() async {
    setState(() => _friendsFailed = false);
    try {
      final friends = await widget.friends.load();
      if (mounted) setState(() => _friends = friends);
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      if (mounted) setState(() => _friendsFailed = _friends == null);
    }
  }

  Future<void> _invite() async {
    final friends = await askAndSend(context,
        title: 'Invite friend', label: 'Their nick', button: 'Invite', maxLength: 16, send: widget.friends.invite);
    if (friends != null && mounted) setState(() => _friends = friends);
  }

  Future<void> _change(Future<Friends> Function() send) async {
    if (_busy) return;
    _busy = true;
    try {
      final friends = await send();
      if (mounted) setState(() => _friends = friends);
    } on FriendRefused catch (e) {
      // Druga strona zdążyła zmienić zdanie: pokazujemy aktualną listę.
      if (e.error != FriendError.notFound && mounted) {
        await showNote(context, title: 'Not done', message: friendErrorText(e.error));
      }
      if (mounted) await _loadFriends();
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      if (mounted) await showNote(context, title: 'No connection', message: 'Try again in a moment.');
    } finally {
      _busy = false;
    }
  }

  Future<void> _remove(Friend f) async {
    if (await confirmNote(context,
        title: 'Remove ${f.nick}?', message: 'You will disappear from their friends too.', button: 'Remove')) {
      await _change(() => widget.friends.remove(f.userId));
    }
  }

  Future<void> _block(Friend f) async {
    if (await confirmNote(context,
        title: 'Block ${f.nick}?',
        message: 'You will not get invites from this player. To undo it, invite them yourself.',
        button: 'Block')) {
      await _change(() => widget.friends.block(f.userId));
    }
  }

  Future<void> _open(String id, [GroupDetails? group]) async {
    await Navigator.push(context,
        MaterialPageRoute<void>(
            settings: const CrashPlace(CrashScreen.group),
            builder: (_) => 
                GroupScreen(
                    source: widget.source, friends: widget.friends, id: id, initial: group, match: widget.match, mode: widget.mode)));
    if (mounted) await _load();
  }

  Future<void> _create() async {
    final group = await askAndSend(context,
        title: 'New group', label: 'Group name', button: 'Create', maxLength: 20, send: widget.source.create);
    if (group != null && mounted) await _open(group.id, group);
  }

  Future<void> _join() async {
    final group = await askAndSend(context,
        title: 'Join a group',
        label: 'Group code',
        button: 'Join',
        maxLength: 9,
        capitals: true,
        send: widget.source.join,
        invalid: 'A code has 8 letters and digits, like K7QX-2MPA.');
    if (group != null && mounted) await _open(group.id, group);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
                    Semantics(header: true, child: Text('Groups', style: bigHand(context.palette, 34, color: context.palette.inkA))),
                  ],
                ),
                const SizedBox(height: 12),
                ..._body(),
              ],
            ),
          ),
        ),
      );

  List<Widget> _body() {
    final groups = _groups;
    if (groups == null) return [Text('Loading…', style: hand(22, color: context.palette.pencil))];
    final palette = context.palette;
    final full = groups.length >= groupsPerPlayer;
    return [
      if (full)
        Text('You are in $groupsPerPlayer groups, which is the limit. Leave one to join another.',
            style: hand(20, color: palette.pencil))
      else
        _left(InkButton(label: 'Create group', primary: true, seed: 53, onPressed: _create)),
      const SizedBox(height: 14),
      if (groups.isEmpty)
        Text('Start a group and add your friends, or join one with a code.', style: hand(22, color: palette.pencil)),
      for (final g in groups) _GroupRow(group: g, onTap: () => _open(g.id)),
      const SizedBox(height: 22),
      ..._friendList(),
      if (!full) ...[
        const SizedBox(height: 28),
        _left(InkButton(label: 'Join with code', seed: 59, onPressed: _join)),
      ],
    ];
  }

  Widget _left(Widget child) => Align(alignment: Alignment.centerLeft, child: child);

  Widget _header(String text) =>
      Semantics(header: true, child: Text(text, style: bigHand(context.palette, 26, color: context.palette.inkA)));

  List<Widget> _friendList() {
    final palette = context.palette;
    final all = _friends;
    if (all == null) {
      return [
        _header('Friends'),
        Text(_friendsFailed ? 'Could not load your friends. Come back in a moment.' : 'Loading…',
            style: hand(20, color: palette.pencil)),
      ];
    }
    return [
      if (all.received.isNotEmpty) ...[
        _header('Invites'),
        for (final f in all.received) ...[
          FriendRow(friend: f, note: 'wants to be your friend'),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              InkButton(
                  label: 'Accept', width: 96, seed: 97, onPressed: () => _change(() => widget.friends.accept(f.userId))),
              InkButton(
                  label: 'Decline', width: 96, seed: 101, onPressed: () => _change(() => widget.friends.remove(f.userId))),
              InkButton(label: 'Block', width: 84, seed: 103, onPressed: () => _block(f)),
            ],
          ),
          const SizedBox(height: 16),
        ],
      ],
      _header(all.friends.isEmpty ? 'Friends' : 'Friends ${all.friends.length}/$friendsMax'),
      const SizedBox(height: 6),
      _left(InkButton(label: 'Invite friend', width: 200, seed: 107, onPressed: _invite)),
      const SizedBox(height: 10),
      if (all.friends.isEmpty)
        Text('Invite a friend by nick. Yours is in your profile.', style: hand(20, color: palette.pencil)),
      for (final f in all.friends)
        FriendRow(
          friend: f,
          action: IconButton(
            tooltip: 'Remove ${f.nick}',
            onPressed: () => _remove(f),
            icon: InkIcon(Icons.close, color: palette.danger),
          ),
        ),
      for (final f in all.sent)
        FriendRow(
          friend: f,
          note: 'invite sent',
          action: IconButton(
            tooltip: 'Cancel invite to ${f.nick}',
            onPressed: () => _change(() => widget.friends.remove(f.userId)),
            icon: InkIcon(Icons.close, color: palette.pencil),
          ),
        ),
    ];
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow({required this.group, required this.onTap});

  final GroupSummary group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final players = group.members == 1 ? '1 player' : '${group.members} players';
    return Semantics(
      button: true,
      label: '${group.name}, $players${group.owner ? ', you are the owner' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(group.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: bigHand(context.palette, 26, color: context.palette.inkA)),
                    Text(group.owner ? '$players · owner' : players, style: hand(18, color: context.palette.pencil)),
                  ],
                ),
              ),
              InkIcon(Icons.chevron_right, color: context.palette.inkA),
            ],
          ),
        ),
      ),
    );
  }
}
