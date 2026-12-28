// Konto urządzenia i profil gracza (ADR 0003, 0012, 0013): sesja REST, nick, awatar, Google, usuwanie konta.
// Bez Fluttera, bo używa go też tool/online_smoke.dart; zapis na urządzeniu jest w device_id.dart.

import 'dart:async';
import 'dart:convert';

import 'package:nakama/nakama.dart';

import 'server_endpoint.dart';

/// Zwraca identyfikator konta urządzenia.
typedef DeviceIdProvider = Future<String> Function();

/// Sesja na koncie urządzenia, wspólna dla menu i meczu online.
class NakamaApi {
  NakamaApi(this.host, this.deviceId);

  final String host;
  final DeviceIdProvider deviceId;
  late final NakamaBaseClient client = ServerEndpoint(host).client();

  /// Klient z nowym połączeniem: [client] po zmianie sieci może czekać na odpowiedź w martwym.
  NakamaBaseClient freshClient() => ServerEndpoint(host).freshClient();

  Session? _session;
  String? _sessionDevice;

  String? get userId => _session?.userId;

  /// Logowanie w toku. Żądania wysłane naraz (menu na starcie, wejście do meczu) czekają na jedno: równoległe zakładanie
  /// tego samego konta baza odrzuca.
  Future<Session>? _login;

  /// Tyle żądanie czeka na logowanie: martwe połączenie potrafi nie zgłosić błędu. Samo logowanie trwa dalej, bo
  /// serwer mógł je już dostać; następne żądanie czeka na nie, zamiast zakładać konto drugi raz.
  static const _loginTimeout = Duration(seconds: 10);

  /// Token żyje 60 s. Tyle przed końcem jest odnawiany, żeby na słabym zasięgu żądanie zdążyło dojść przed wygaśnięciem.
  static const _renewBefore = Duration(seconds: 10);

  /// Ważna sesja. Po usunięciu konta identyfikator jest nowy, więc stara sesja nie wraca.
  Future<Session> session() async {
    final device = await deviceId();
    final s = _session;
    if (s != null && !s.hasExpired(DateTime.now().add(_renewBefore)) && _sessionDevice == device) return s;
    var login = _login;
    if (login == null || _sessionDevice != device) {
      if (_sessionDevice != device) _session = null;
      _sessionDevice = device;
      login = _login = _authenticate(device);
      unawaited(_keep(login));
    }
    try {
      return await login.timeout(_loginTimeout);
    } catch (_) {
      // Dotychczasowy token może jeszcze działać: wtedy żądanie idzie z nim.
      final current = _session;
      if (current != null && !current.isExpired && _sessionDevice == device) return current;
      rethrow;
    }
  }

  // async, żeby także błąd adresu serwera trafił do czekających.
  Future<Session> _authenticate(String device) async => client.authenticateDevice(deviceId: device, create: true);

  /// Zapisuje wynik logowania, także spóźniony, gdy nikt już na niego nie czeka.
  Future<void> _keep(Future<Session> login) async {
    try {
      final fresh = await login;
      if (identical(_login, login)) _session = fresh;
    } catch (_) {
      // błąd dostają czekający w [session]
    } finally {
      if (identical(_login, login)) _login = null;
    }
  }

  /// Następne żądanie zaloguje urządzenie od nowa, bo mogło przejść na inne konto.
  void forgetSession() {
    _session = null;
    _login = null;
  }

  Future<Map<String, dynamic>> rpc(String id, [Map<String, dynamic> payload = const {}]) async {
    final res = await client.rpc(session: await session(), id: id, payload: jsonEncode(payload));
    return jsonDecode(res ?? '{}') as Map<String, dynamic>;
  }
}

class Profile {
  const Profile({required this.nick, this.avatar, this.nextNickAt = 0, this.google = false});

  final String nick;
  final int? avatar; // null = gracz jeszcze nie wybrał
  final int nextNickAt; // ms od epoki; 0 = nick można zmienić od razu
  final bool google; // konto powiązane z Google
}

/// Powód odmowy zmiany nicku; te same wartości co NickError w server/src/profile.ts.
enum NickError { invalid, profanity, taken, cooldown }

class NickRefused implements Exception {
  const NickRefused(this.error);

  final NickError error;
}

/// Serwer odmówił awatara, bo gracz go nie ma.
class AvatarRefused implements Exception {
  const AvatarRefused();
}

/// Powód odmowy powiązania z Google; te same wartości co GoogleError w server/src/google.ts.
enum GoogleError {
  unavailable('unavailable'),
  token('token'),
  inUse('in_use'),
  alreadyLinked('already_linked'),
  notFound('not_found');

  const GoogleError(this.wire);

  final String wire;
}

class GoogleRefused implements Exception {
  const GoogleRefused(this.error, {this.nick});

  final GoogleError error;
  final String? nick; // przy inUse: profil, który ma już to konto Google
}

/// Źródło profilu: Nakama albo atrapa w testach.
abstract interface class ProfileSource {
  Future<Profile> load();

  /// Rzuca [NickRefused], gdy serwer odmówi.
  Future<Profile> setNick(String nick);

  /// Rzuca [AvatarRefused], gdy gracz nie ma tego awatara.
  Future<void> setAvatar(int avatar);

  /// Powiązuje profil z kontem Google. Rzuca [GoogleRefused], gdy serwer odmówi.
  Future<Profile> linkGoogle(String token);

  /// Przechodzi na profil zapisany na koncie Google i usuwa dotychczasowy. Rzuca [GoogleRefused].
  Future<Profile> switchToGoogle(String token);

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
        google: b['google'] == true,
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
  Future<void> setAvatar(int avatar) async {
    final res = await _api.rpc('update_profile', {'avatar': avatar});
    if (res['error'] != null) throw const AvatarRefused();
  }

  Future<Profile> _google(String rpc, String token) async {
    final res = await _api.rpc(rpc, {'token': token});
    final error = res['error'];
    if (error == null) return _parse(res);
    throw GoogleRefused(
      GoogleError.values.firstWhere((e) => e.wire == error, orElse: () => GoogleError.unavailable),
      nick: res['nick'] as String?,
    );
  }

  @override
  Future<Profile> linkGoogle(String token) => _google('link_google', token);

  @override
  Future<Profile> switchToGoogle(String token) async {
    try {
      return await _google('switch_to_google', token);
    } finally {
      // Także po błędzie: serwer mógł przełączyć konto, a odpowiedź zginąć w sieci.
      _api.forgetSession();
    }
  }

  @override
  Future<void> deleteAccount() => _api.rpc('delete_account');
}
