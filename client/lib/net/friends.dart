// Znajomi (ADR 0026): lista, zaproszenia po nicku, przyjęcie, odmowa i blokada. Wszystko zmienia serwer, przez RPC.

import 'account.dart';

/// Limit do podpowiedzi na ekranie; pilnuje go serwer (FRIENDS_MAX w server/src/friends.ts).
const friendsMax = 50;

class Friend {
  const Friend({required this.userId, required this.nick, this.avatar});

  final String userId;
  final String nick;
  final int? avatar; // null = gracz jeszcze nie wybrał
}

class Friends {
  const Friends({this.friends = const [], this.received = const [], this.sent = const []});

  final List<Friend> friends;
  final List<Friend> received; // zaproszenia czekające na odpowiedź tego gracza
  final List<Friend> sent; // zaproszenia wysłane, bez odpowiedzi
}

/// Powód odmowy; te same wartości co FriendError w server/src/friends.ts.
enum FriendError {
  invalid('invalid'),
  notFound('not_found'),
  self('self'),
  already('already'),
  limit('limit'),
  sentLimit('sent_limit'),
  unavailable('unavailable');

  const FriendError(this.wire);

  final String wire;
}

class FriendRefused implements Exception {
  const FriendRefused(this.error);

  final FriendError error;
}

/// Źródło znajomych: Nakama albo atrapa w testach. Każda zmiana zwraca nową listę albo rzuca [FriendRefused].
abstract interface class FriendsSource {
  Future<Friends> load();
  Future<Friends> invite(String nick);
  Future<Friends> accept(String userId);

  /// Usuwa znajomego, odmawia zaproszenia albo cofa własne.
  Future<Friends> remove(String userId);

  /// Odmawia i nie przyjmuje kolejnych zaproszeń od tego gracza.
  Future<Friends> block(String userId);
}

class NakamaFriends implements FriendsSource {
  NakamaFriends(this._api);

  final NakamaApi _api;

  Future<Friends> _call(String rpc, [Map<String, dynamic> payload = const {}]) async {
    final b = await _api.rpc(rpc, payload);
    final error = b['error'];
    if (error != null) {
      throw FriendRefused(FriendError.values.firstWhere((e) => e.wire == error, orElse: () => FriendError.invalid));
    }
    List<Friend> list(String key) => [
          for (final f in (b[key] as List).cast<Map<String, dynamic>>())
            Friend(userId: f['userId'] as String, nick: f['nick'] as String, avatar: (f['avatar'] as num?)?.toInt()),
        ];
    return Friends(friends: list('friends'), received: list('received'), sent: list('sent'));
  }

  @override
  Future<Friends> load() => _call('list_friends');

  @override
  Future<Friends> invite(String nick) => _call('update_friends', {'action': 'invite', 'nick': nick});

  @override
  Future<Friends> accept(String userId) => _call('update_friends', {'action': 'accept', 'userId': userId});

  @override
  Future<Friends> remove(String userId) => _call('update_friends', {'action': 'remove', 'userId': userId});

  @override
  Future<Friends> block(String userId) => _call('update_friends', {'action': 'block', 'userId': userId});
}
