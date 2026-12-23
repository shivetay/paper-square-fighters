// Lista własnych grup (ADR 0014) z zakładaniem grupy i wejściem kodem.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'group_screen.dart';
import 'net/groups.dart';
import 'net/nakama_service.dart' show GameMode;
import 'tournament_screen.dart' show MatchScreenBuilder;
import 'ui/group_notes.dart';
import 'ui/materials.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key, required this.source, required this.match, this.mode = GameMode.moment});

  final GroupsSource source;

  /// Ekran meczu turniejowego.
  final MatchScreenBuilder match;

  /// Zakładka tabeli na starcie: tryb z przełącznika w menu.
  final GameMode mode;

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  List<GroupSummary>? _groups;

  @override
  void initState() {
    super.initState();
    _load();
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

  Future<void> _open(String id, [GroupDetails? group]) async {
    await Navigator.push(context,
        MaterialPageRoute<void>(
            builder: (_) => 
                GroupScreen(source: widget.source, id: id, initial: group, match: widget.match, mode: widget.mode)));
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
    return [
      if (groups.isEmpty)
        Text('Start a group and share its code with friends, or join one with a code.', style: hand(22, color: context.palette.pencil)),
      for (final g in groups) _GroupRow(group: g, onTap: () => _open(g.id)),
      const SizedBox(height: 24),
      if (groups.length >= groupsPerPlayer)
        Text('You are in $groupsPerPlayer groups, which is the limit. Leave one to join another.',
            style: hand(20, color: context.palette.pencil))
      else
        Align(
          alignment: Alignment.centerLeft,
          child: Column(
            children: [
              InkButton(label: 'Create group', primary: true, seed: 53, onPressed: _create),
              const SizedBox(height: 18),
              InkButton(label: 'Join with code', seed: 59, onPressed: _join),
            ],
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
