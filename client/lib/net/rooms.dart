// Wyzwanie przez link (ADR 0029): pokój z kodem na 24 godziny. O obecności, parze i meczu decyduje serwer, przez RPC.

import 'account.dart';
import 'codes.dart';
import 'nakama_service.dart' show GameMode;

const _linkHost = 'paperfighters.com';
final _linkPath = RegExp(r'^/c/([^/]+)/?$');

/// Link do pokoju; tę samą ścieżkę ma intent-filter w android/app/src/release/AndroidManifest.xml.
String roomLink(String code) => 'https://$_linkHost/c/$code';

String roomMessage(String code) => 'Think you can beat me? 40 seconds, one tap: ${roomLink(code)}';

/// Kod z linku otwartego w telefonie; null = to nie jest link do pokoju. System podaje cały adres albo samą ścieżkę.
String? roomCodeFromLink(Uri link) {
  if (link.hasScheme && (link.scheme != 'https' || link.host != _linkHost)) return null;
  final code = _linkPath.firstMatch(link.path)?.group(1);
  return code == null ? null : parseCode(code);
}

/// Własny aktywny pokój.
class Room {
  const Room({required this.code, required this.mode, required this.expiresIn, this.waiting});

  final String code;
  final GameMode mode;
  final Duration expiresIn;
  final String? waiting; // nick znajomego, który jest teraz w pokoju
}

/// Pokój, w którym gracz właśnie jest.
class RoomState {
  const RoomState({required this.host, required this.mode, required this.expiresIn, this.nick, this.matchId});

  final bool host; // czy to pokój tego gracza
  final GameMode mode;
  final Duration expiresIn;
  final String? nick; // druga osoba; null = autor nie ma jeszcze pary
  final String? matchId; // mecz, do którego trzeba wejść; null = czekanie
}

/// Powód odmowy; [taken] to stan pokoju, reszta to RoomError w server/src/room.ts.
enum RoomError {
  invalid('invalid'),
  limit('limit'),
  notFound('not_found'), // także wygasły, zastąpiony i zamknięty blokadą
  taken('taken');

  const RoomError(this.wire);

  final String wire;
}

class RoomRefused implements Exception {
  const RoomRefused(this.error);

  final RoomError error;
}

/// Źródło pokoju: Nakama albo atrapa w testach. Rzuca [RoomRefused], gdy serwer odmówi.
abstract interface class RoomsSource {
  /// Własny aktywny pokój; null = brak. Nie liczy się jako obecność.
  Future<Room?> load();

  /// Nowy pokój; poprzedni link przestaje działać.
  Future<Room> create(GameMode mode);

  /// Odpytanie z ekranu pokoju, liczy się jako obecność. [done]: mecz, który gracz ma już za sobą.
  /// Z [look] tylko podgląda pokój, więc mecz jeszcze nie ruszy.
  Future<RoomState> enter(String code, {String? done, bool look = false});
}

class NakamaRooms implements RoomsSource {
  NakamaRooms(this._api);

  final NakamaApi _api;

  Future<Map<String, dynamic>> _call(String rpc, [Map<String, dynamic> payload = const {}]) async {
    final b = await _api.rpc(rpc, payload);
    final error = b['error'] ?? (b['state'] == 'taken' ? 'taken' : null);
    if (error == null) return b;
    throw RoomRefused(RoomError.values.firstWhere((e) => e.wire == error, orElse: () => RoomError.invalid));
  }

  static GameMode _mode(Map<String, dynamic> b) => GameMode.values.byName(b['mode'] as String);
  static Duration _expiresIn(Map<String, dynamic> b) => Duration(milliseconds: (b['expiresInMs'] as num).toInt());

  static Room _room(Map<String, dynamic> b) =>
      Room(code: b['code'] as String, mode: _mode(b), expiresIn: _expiresIn(b), waiting: b['waiting'] as String?);

  @override
  Future<Room?> load() async {
    final room = (await _call('get_room'))['room'] as Map<String, dynamic>?;
    return room == null ? null : _room(room);
  }

  @override
  Future<Room> create(GameMode mode) async =>
      _room((await _call('create_room', {'mode': mode.name}))['room'] as Map<String, dynamic>);

  @override
  Future<RoomState> enter(String code, {String? done, bool look = false}) async {
    final b = await _call('enter_room', {'code': code, if (done != null) 'done': done, if (look) 'look': true});
    return RoomState(
      host: b['host'] as bool,
      mode: _mode(b),
      expiresIn: _expiresIn(b),
      nick: b['nick'] as String?,
      matchId: b['matchId'] as String?,
    );
  }
}
