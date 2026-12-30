// Kartki ekranów grup i pokoju: pytanie o nazwę albo kod, potwierdzenie i opis odmowy serwera.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../net/friends.dart';
import '../net/groups.dart';
import '../net/rooms.dart';
import '../net/tournament.dart' show tournamentMinPlayers;
import 'friend_notes.dart';
import 'notebook.dart';
import 'palette.dart';

String groupErrorText(GroupError e) => switch (e) {
      GroupError.invalid => 'Use 3–20 letters, digits, spaces, - or _.',
      GroupError.profanity => 'Please pick a different name.',
      GroupError.limit => 'You are already in $groupsPerPlayer groups.',
      GroupError.full => 'This group is full.',
      GroupError.notFound => 'No group with this code.',
      GroupError.notOwner => 'Only the owner can do this.',
      GroupError.notFriend => 'You can only add your friends.',
      GroupError.friendLimit => 'This player is already in $groupsPerPlayer groups.',
      GroupError.busy => 'This group already has a tournament.',
      GroupError.noTournament => 'This tournament is no longer open.',
      GroupError.started => 'The tournament has already started.',
      GroupError.notCreator => 'Only the player who made the tournament can start it.',
      GroupError.tooFew => 'A tournament needs at least $tournamentMinPlayers players.',
    };

/// Pyta o jeden tekst i wysyła go przez [send]. Po odmowie pyta ponownie, z tym samym tekstem i powodem.
/// Zwraca null, gdy gracz zrezygnował. [invalid] zastępuje opis błędu `invalid` (zasady nazwy).
Future<T?> askAndSend<T>(
  BuildContext context, {
  required String title,
  required String label,
  required String button,
  required int maxLength,
  required Future<T> Function(String text) send,
  String initial = '',
  bool capitals = false,
  String? invalid,
}) async {
  var text = initial;
  String? error;
  while (context.mounted) {
    final typed = await showPanel<String>(
      context,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: bigHand(context.palette, 30, color: context.palette.inkB)),
          const SizedBox(height: 8),
          TextFormField(
            initialValue: text,
            autofocus: true,
            autocorrect: false,
            maxLength: maxLength,
            textCapitalization: capitals ? TextCapitalization.characters : TextCapitalization.sentences,
            style: bigHand(context.palette, 26, color: context.palette.inkA),
            onChanged: (value) => text = value,
            decoration: InputDecoration(
              labelText: label,
              labelStyle: hand(20, color: context.palette.pencil),
              counterStyle: hand(16, color: context.palette.pencil),
              errorText: error,
              errorMaxLines: 3,
              errorStyle: hand(18, color: context.palette.inkB),
            ),
          ),
        ],
      ),
      buttons: [
        Builder(
            builder: (context) =>
                InkButton(label: 'Cancel', width: 100, seed: 61, onPressed: () => Navigator.pop(context))),
        Builder(
            builder: (context) =>
                InkButton(label: button, width: 100, seed: 67, onPressed: () => Navigator.pop(context, text))),
      ],
    );
    if (typed == null) return null;
    text = typed.trim();
    try {
      return await send(text);
    } on GroupRefused catch (e) {
      error = e.error == GroupError.invalid && invalid != null ? invalid : groupErrorText(e.error);
    } on RoomRefused {
      error = invalid;
    } on FriendRefused catch (e) {
      error = friendErrorText(e.error);
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      error = 'No connection. Try again in a moment.';
    }
  }
  return null;
}

/// Pytanie przed zmianą, której nie da się cofnąć.
Future<bool> confirmNote(BuildContext context,
        {required String title, required String message, required String button}) async =>
    await showPanel<bool>(
      context,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: bigHand(context.palette, 30, color: context.palette.inkB)),
          const SizedBox(height: 8),
          Text(message, style: hand(22, color: context.palette.inkA)),
        ],
      ),
      buttons: [
        Builder(
            builder: (context) =>
                InkButton(label: 'Cancel', width: 100, seed: 61, onPressed: () => Navigator.pop(context, false))),
        Builder(
            builder: (context) =>
                InkButton(label: button, width: 100, seed: 71, onPressed: () => Navigator.pop(context, true))),
      ],
    ) ??
    false;
