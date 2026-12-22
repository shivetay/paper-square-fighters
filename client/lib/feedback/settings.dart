// Ustawienia gracza zapisane na urządzeniu: dźwięk, wibracje i wybrany awatar (działa też offline).

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class GameSettings extends ChangeNotifier {
  static const _soundKey = 'sound';
  static const _vibrationKey = 'vibration';
  static const _avatarKey = 'avatar';

  SharedPreferences? _prefs;
  bool _sound = true;
  bool _vibration = true;
  int? _avatar;

  bool get sound => _sound;
  bool get vibration => _vibration;

  /// null, dopóki gracz nic nie wybrał.
  int? get avatar => _avatar;

  /// Wczytuje zapisane ustawienia. Bez zapisu oba są włączone.
  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    _sound = _prefs!.getBool(_soundKey) ?? true;
    _vibration = _prefs!.getBool(_vibrationKey) ?? true;
    _avatar = _prefs!.getInt(_avatarKey);
    notifyListeners();
  }

  /// Zmienia ustawienie od razu, a kończy się, gdy zapis na urządzeniu się powiedzie.
  Future<void> setSound(bool on) async {
    _sound = on;
    notifyListeners();
    await _prefs?.setBool(_soundKey, on);
  }

  Future<void> setVibration(bool on) async {
    _vibration = on;
    notifyListeners();
    await _prefs?.setBool(_vibrationKey, on);
  }

  /// null kasuje wybór (po usunięciu konta).
  Future<void> setAvatar(int? index) async {
    _avatar = index;
    notifyListeners();
    await (index == null ? _prefs?.remove(_avatarKey) : _prefs?.setInt(_avatarKey, index));
  }
}

/// Ustawienia całej aplikacji. `main()` wczytuje je przed pierwszym ekranem.
final gameSettings = GameSettings();
