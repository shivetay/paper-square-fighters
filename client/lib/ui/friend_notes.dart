// Znajomi na ekranach grup (ADR 0026): opis odmowy serwera, wiersz gracza i kartka z wyborem znajomych do grupy.

import 'package:flutter/material.dart';

import '../net/friends.dart';
import 'avatars.dart';
import 'materials.dart';
import 'notebook.dart';
import 'palette.dart';

String friendErrorText(FriendError e) => switch (e) {
      FriendError.invalid => 'A nick has 3–16 letters, digits or _.',
      FriendError.notFound => 'No player with this nick.',
      FriendError.self => 'This is your own nick.',
      FriendError.already => 'You are already friends.',
      FriendError.limit => 'You already have $friendsMax friends.',
      FriendError.sentLimit => 'Too many invites without an answer. Cancel one first.',
      FriendError.unavailable => 'This player cannot take more friends right now.',
    };

/// Awatar i nick gracza, z dopiskiem [note] i przyciskiem [action] po prawej.
class FriendRow extends StatelessWidget {
  const FriendRow({super.key, required this.friend, this.note, this.action});

  final Friend friend;
  final String? note;
  final Widget? action;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(
          children: [
            ExcludeSemantics(child: DoodleAvatar(index: friend.avatar ?? 0, size: 44)),
            const SizedBox(width: 10),
            Expanded(
              child: MergeSemantics(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(friend.nick,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: hand(24, color: context.palette.inkA)),
                    if (note case final n?) Text(n, style: hand(18, color: context.palette.pencil)),
                  ],
                ),
              ),
            ),
            if (action case final a?) a,
          ],
        ),
      );
}

/// Kartka z wyborem znajomych do grupy, najwyżej [free] naraz. null = rezygnacja.
Future<List<Friend>?> pickFriends(BuildContext context, {required List<Friend> friends, required int free}) {
  final picked = <Friend>{};
  return showPanel<List<Friend>>(
    context,
    content: StatefulBuilder(
      builder: (context, setState) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Add friends', style: bigHand(context.palette, 30, color: context.palette.inkB)),
          const SizedBox(height: 8),
          for (final f in friends)
            Semantics(
              checked: picked.contains(f),
              label: f.nick,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() {
                  if (!picked.remove(f) && picked.length < free) picked.add(f);
                }),
                child: FriendRow(
                  friend: f,
                  action: InkIcon(picked.contains(f) ? Icons.check_box_outlined : Icons.check_box_outline_blank,
                      color: context.palette.inkA),
                ),
              ),
            ),
          if (picked.length >= free)
            Text('No more free places in this group.', style: hand(18, color: context.palette.pencil)),
        ],
      ),
    ),
    buttons: [
      Builder(
          builder: (context) =>
              InkButton(label: 'Cancel', width: 100, seed: 61, onPressed: () => Navigator.pop(context))),
      Builder(
          builder: (context) =>
              InkButton(label: 'Add', width: 100, seed: 67, onPressed: () => Navigator.pop(context, picked.toList()))),
    ],
  );
}
