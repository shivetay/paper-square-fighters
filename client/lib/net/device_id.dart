// Trwały identyfikator konta urządzenia: losowy, trzymany w Keychain / Keystore. Kto go zna, ten ma konto.

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'account.dart';
import 'nakama_service.dart';

class DeviceId {
  DeviceId({FlutterSecureStorage? storage, this.persistent = !kIsWeb}) : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'device_id';

  final FlutterSecureStorage _storage;

  /// W przeglądarce (tylko testy) konto jest nowe przy każdym uruchomieniu, żeby dwie karty były dwoma graczami.
  final bool persistent;
  Future<String>? _id;

  /// Zapisany identyfikator, a przy pierwszym uruchomieniu nowy. Błąd magazynu nie tworzy po cichu nowego konta:
  /// wyjątek trafia do ekranu, a kolejne wywołanie próbuje jeszcze raz.
  Future<String> get() async {
    try {
      return await (_id ??= _load());
    } catch (_) {
      _id = null;
      rethrow;
    }
  }

  Future<String> _load() async {
    if (!persistent) return NakamaService.newDeviceId();
    final saved = await _storage.read(key: _key);
    if (saved != null) return saved;
    final fresh = NakamaService.newDeviceId();
    await _storage.write(key: _key, value: fresh);
    return fresh;
  }

  /// Po usunięciu konta: następne [get] zakłada nowe.
  Future<void> forget() async {
    if (persistent) await _storage.delete(key: _key);
    _id = null;
  }
}

/// Identyfikator całej aplikacji.
final appDeviceId = DeviceId();

final _apis = <String, NakamaApi>{};

/// Sesja tego urządzenia na serwerze [host], jedna na całą aplikację.
NakamaApi appApi(String host) => _apis[host] ??= NakamaApi(host, appDeviceId.get);
