// Konto urządzenia i profil gracza (ADR 0003, ADR 0012): sesja REST, nick, awatar, usuwanie konta.
// Bez Fluttera, bo używa go też tool/online_smoke.dart; zapis na urządzeniu jest w device_id.dart.

import 'dart:convert';

import 'package:nakama/nakama.dart';

import 'nakama_service.dart';

/// Zwraca identyfikator konta urządzenia.
typedef DeviceIdProvider = Future<String> Function();

/// Sesja REST na koncie urządzenia, wspólna dla rankingu i profilu.
class NakamaApi {
  NakamaApi(this.host, this._deviceId);

  final String host;
  final DeviceIdProvider _deviceId;
  late final NakamaBaseClient client = getNakamaClient(host: host, ssl: false, serverKey: NakamaService.serverKey);
  Session? _session;
  String? _sessionDevice;

  String? get userId => _session?.userId;

  /// Ważna sesja. Po usunięciu konta identyfikator jest nowy, więc stara sesja nie wraca.
  Future<Session> session() async {
    final device = await _deviceId();
    final s = _session;
    if (s != null && !s.isExpired && _sessionDevice == device) return s;
    final fresh = await client.authenticateDevice(deviceId: device, create: true);
    _session = fresh;
    _sessionDevice = device;
    return fresh;
  }

  Future<Map<String, dynamic>> rpc(String id, [Map<String, dynamic> payload = const {}]) async {
    final res = await client.rpc(session: await session(), id: id, payload: jsonEncode(payload));
    return jsonDecode(res ?? '{}') as Map<String, dynamic>;
  }
}

class Profile {
  const Profile({required this.nick, this.avatar, this.nextNickAt = 0});

  final String nick;
  final int? avatar; // null = gracz jeszcze nie wybrał
  final int nextNickAt; // ms od epoki; 0 = nick można zmienić od razu
}

/// Powód odmowy zmiany nicku; te same wartości co NickError w server/src/profile.ts.
enum NickError { invalid, profanity, taken, cooldown }

class NickRefused implements Exception {
  const NickRefused(this.error);

  final NickError error;
}

/// Źródło profilu: Nakama albo atrapa w testach.
abstract interface class ProfileSource {
  Future<Profile> load();

  /// Rzuca [NickRefused], gdy serwer odmówi.
  Future<Profile> setNick(String nick);

  Future<void> setAvatar(int avatar);

  /// Usuwa konto na serwerze. Identyfikator na urządzeniu kasuje wywołujący.
  Future<void> deleteAccount();
}

class NakamaProfile implements ProfileSource {
  NakamaProfile(this._api);

  final NakamaApi _api;

  static Profile _parse(Map<String, dynamic> b) => Profile(
        nick: b['nick'] as String,
        avatar: (b['avatar'] as num?)?.toInt(),
        nextNickAt: (b['nextNickAt'] as num).toInt(),
      );

  @override
  Future<Profile> load() async => _parse(await _api.rpc('get_profile'));

  @override
  Future<Profile> setNick(String nick) async {
    final res = await _api.rpc('update_profile', {'nick': nick});
    final error = res['error'];
    if (error != null) throw NickRefused(NickError.values.asNameMap()[error] ?? NickError.invalid);
    return _parse(res);
  }

  @override
  Future<void> setAvatar(int avatar) => _api.rpc('update_profile', {'avatar': avatar});

  @override
  Future<void> deleteAccount() => _api.rpc('delete_account');
}
