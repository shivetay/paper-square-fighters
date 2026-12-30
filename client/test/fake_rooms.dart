// Atrapa pokoju wyzwania (ADR 0029) dla testów ekranów.

import 'dart:async';

import 'package:paper_square_fighters/net/nakama_service.dart' show GameMode;
import 'package:paper_square_fighters/net/rooms.dart';

const code = 'K7QX2MPA';

Room room({String? waiting, String code = code, GameMode mode = GameMode.moment}) =>
    Room(code: code, mode: mode, expiresIn: const Duration(hours: 24), waiting: waiting);

RoomState state({bool host = false, String? nick = 'Ola', String? matchId, GameMode mode = GameMode.moment}) =>
    RoomState(host: host, mode: mode, expiresIn: const Duration(hours: 23), nick: nick, matchId: matchId);

class FakeRooms implements RoomsSource {
  FakeRooms({this.own, RoomState? room}) : room = room ?? state();

  /// Własny pokój gracza.
  Room? own;

  /// Odpowiedź na odpytanie; [answer] ma pierwszeństwo.
  RoomState room;
  FutureOr<RoomState> Function(String? done)? answer;
  Object? fail;
  final calls = <String>[];

  T _do<T>(String call, T Function() result) {
    calls.add(call);
    final e = fail;
    if (e != null) throw e;
    return result();
  }

  @override
  Future<Room?> load() async => _do('load', () => own);

  @override
  Future<Room> create(GameMode mode) async => _do('create:${mode.name}', () {
        room = state(host: true, nick: null, mode: mode);
        return own = Room(code: code, mode: mode, expiresIn: const Duration(hours: 24));
      });

  @override
  Future<RoomState> enter(String code, {String? done, bool look = false}) async =>
      await _do('${look ? 'look' : 'enter'}:$code${done == null ? '' : ':$done'}', () => answer?.call(done) ?? room);
}
