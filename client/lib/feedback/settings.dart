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

  set sound(bool on) {
    _sound = on;
    _prefs?.setBool(_soundKey, on);
    notifyListeners();
  }

  set vibration(bool on) {
    _vibration = on;
    _prefs?.setBool(_vibrationKey, on);
    notifyListeners();
  }
}

/// Ustawienia całej aplikacji. `main()` wczytuje je przed pierwszym ekranem.
final gameSettings = GameSettings();
