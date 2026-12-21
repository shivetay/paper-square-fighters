// Ustawienia gracza zapisane na urządzeniu: dźwięk i wibracje.

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class GameSettings extends ChangeNotifier {
  static const _soundKey = 'sound';
  static const _vibrationKey = 'vibration';

  SharedPreferences? _prefs;
  bool _sound = true;
  bool _vibration = true;

  bool get sound => _sound;
  bool get vibration => _vibration;

  /// Wczytuje zapisane ustawienia. Bez zapisu oba są włączone.
  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    _sound = _prefs!.getBool(_soundKey) ?? true;
    _vibration = _prefs!.getBool(_vibrationKey) ?? true;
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
}

/// Ustawienia całej aplikacji. `main()` wczytuje je przed pierwszym ekranem.
final gameSettings = GameSettings();
