// Atrapa znajomych (ADR 0026) dla testów ekranów.

import 'package:paper_square_fighters/net/friends.dart';

Friend friend(String id, {int? avatar}) => Friend(userId: id, nick: 'Nick_$id', avatar: avatar);

class FakeFriends implements FriendsSource {
  FakeFriends({this.list = const Friends(), this.fail});

  Friends list;
  Object? fail;
  final calls = <String>[];

  Friends _do(String call) {
    calls.add(call);
    final e = fail;
    if (e != null) throw e;
    return list;
  }

  @override
  Future<Friends> load() async => _do('load');
  @override
  Future<Friends> invite(String nick) async => _do('invite:$nick');
  @override
  Future<Friends> accept(String userId) async => _do('accept:$userId');
  @override
  Future<Friends> remove(String userId) async => _do('remove:$userId');
  @override
  Future<Friends> block(String userId) async => _do('block:$userId');
}
