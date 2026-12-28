// Dokupowanie miejsc na ekranie grupy (ADR 0034): 6 miejsc na stałe, za cenę z Google Play.

import 'package:flutter/material.dart';

import '../net/groups.dart';
import '../purchases/group_places.dart';
import '../purchases/store_item.dart';
import 'group_notes.dart';
import 'notebook.dart';
import 'store_line.dart';

class MorePlaces extends StatelessWidget {
  const MorePlaces({super.key, required this.group});

  final GroupDetails group;

  static const _terms = 'They belong to the group, not to you: they stay if you leave, '
      'and they are gone if the group is deleted.';

  Future<void> _buy(BuildContext context) async {
    if (await confirmNote(context,
        title: '$groupPackPlaces more places',
        message: '${group.name} gets $groupPackPlaces more places for good, for ${groupPlacesPack.price}. $_terms',
        button: 'Buy')) {
      await groupPlacesPack.buyFor(group.id);
    }
  }

  Future<void> _use(BuildContext context) async {
    if (await confirmNote(context,
        title: 'Add $groupPackPlaces places here?',
        message: '${group.name} gets the $groupPackPlaces places you paid for, for good. $_terms',
        button: 'Add')) {
      await groupPlacesPack.useFor(group.id);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: groupPlacesPack,
        builder: (context, _) {
          final message = groupPlacesPack.message;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (group.canGrow) ..._offer(context),
                if (message != null) StoreLine(message),
              ],
            ),
          );
        },
      );

  List<Widget> _offer(BuildContext context) {
    final state = groupPlacesPack.state;
    return switch (state) {
      StoreState.ready => [
          InkButton(
              label: '+$groupPackPlaces places · ${groupPlacesPack.price}',
              width: 240,
              seed: 103,
              onPressed: () => _buy(context)),
        ],
      StoreState.owned => [
          const StoreLine('You paid for $groupPackPlaces places that are not in any group yet. '
              'If you do not use them, Google Play gives the money back after 3 days.'),
          const SizedBox(height: 6),
          InkButton(label: 'Add $groupPackPlaces places here', width: 240, seed: 103, onPressed: () => _use(context)),
        ],
      StoreState.pending => [const StoreLine('Payment pending. The places will come when Google Play confirms it.')],
      StoreState.comingSoon => [const StoreLine('More places: coming soon')],
      _ => [StoreLine(StoreLine.waiting(state)!)],
    };
  }
}
