// Ekran grupy (ADR 0014): kod do wysłania znajomym, lista graczy i zarządzanie dla właściciela. Bez czatu.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'net/groups.dart';
import 'ui/group_notes.dart';
import 'ui/notebook.dart';
import 'ui/painters.dart';

class GroupScreen extends StatefulWidget {
  const GroupScreen({super.key, required this.source, required this.id, this.initial});

  final GroupsSource source;
  final String id;

  /// Grupa z odpowiedzi serwera po założeniu albo wejściu; null = trzeba ją pobrać.
  final GroupDetails? initial;

  @override
  State<GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends State<GroupScreen> {
  late GroupDetails? _group = widget.initial;
  bool _busy = false; // jedna zmiana naraz
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    if (_group == null) _refresh();
  }

  Future<void> _refresh() => _change(() => widget.source.load(widget.id));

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
  }

  void _show(GroupDetails group) => setState(() {
        _copied = _copied && group.code == _group?.code;
        _group = group;
      });

  Future<void> _failed(Object e) async {
    if (kDebugMode) debugPrint('Nakama: $e');
    if (!mounted) return;
    final gone = e is GroupRefused && e.error == GroupError.notFound;
    await showTornNote(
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

  Future<void> _copy(GroupDetails g) async {
    await Clipboard.setData(ClipboardData(text: g.displayCode));
    if (mounted) setState(() => _copied = true);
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
        title: 'Remove ${m.nick}?', message: 'The group will also get a new code.', button: 'Remove')) {
      await _change(() => widget.source.kick(g.id, m.userId));
    }
  }

  Future<void> _leave(GroupDetails g, bool owner) async {
    final message = g.members.length == 1
        ? 'You are the only player, so the group will be deleted.'
        : owner
            ? '${g.members[1].nick} will become the owner.'
            : 'You will need the code to come back.';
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
                        icon: const Icon(Icons.arrow_back, color: inkA),
                      ),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(_group?.name ?? 'Group',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: hand(34, color: inkA)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_group case final g?) ..._body(g) else Text('Loading…', style: hand(22, color: pencil)),
                ],
              ),
            ),
          ),
        ),
      );

  List<Widget> _body(GroupDetails g) {
    final me = widget.source.userId;
    final owner = g.ownerId == me;
    return [
      Text('Group code', style: hand(20, color: pencil)),
      Row(
        children: [
          Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(g.displayCode, style: hand(36, color: inkB)))),
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'Copy code',
            onPressed: () => _copy(g),
            icon: Icon(_copied ? Icons.check : Icons.copy, color: inkA),
          ),
          if (owner)
            IconButton(
              tooltip: 'New code',
              onPressed: () => _change(() => widget.source.newCode(g.id)),
              icon: const Icon(Icons.refresh, color: inkA),
            ),
        ],
      ),
      Semantics(
        liveRegion: true,
        child: Text(_copied ? 'Copied. Send it to your friends.' : 'Anyone with this code can join.',
            style: hand(18, color: pencil)),
      ),
      const SizedBox(height: 20),
      Semantics(
        header: true,
        child: Text('Players ${g.members.length}/$groupMembersMax', style: hand(26, color: inkA)),
      ),
      for (final m in g.members)
        _MemberRow(
          member: m,
          mine: m.userId == me,
          owner: m.userId == g.ownerId,
          onKick: owner && m.userId != me ? () => _kick(g, m) : null,
        ),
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

/// Wiersz gracza. Własny jest zakreślony i ma dopisek „(you)”, żeby nie odróżniał go tylko kolor.
class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.mine, required this.owner, this.onKick});

  final GroupMember member;
  final bool mine;
  final bool owner;
  final VoidCallback? onKick;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration:
            mine ? BoxDecoration(color: marker.withValues(alpha: 0.8), borderRadius: BorderRadius.circular(6)) : null,
        child: Row(
          children: [
            Expanded(
              child: Text(mine ? '${member.nick} (you)' : member.nick,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: hand(22, color: mine ? inkA : Colors.black87)),
            ),
            if (owner) Text('owner', style: hand(18, color: pencil)),
            if (onKick != null)
              IconButton(
                tooltip: 'Remove ${member.nick}',
                onPressed: onKick,
                icon: const Icon(Icons.close, color: inkB),
              ),
          ],
        ),
      );
}
