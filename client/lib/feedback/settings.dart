// Ustawienia gracza zapisane na urządzeniu: dźwięk, wibracje, wybrany awatar i kosmetyki (działają też offline).

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../net/cosmetics.dart';

class GameSettings extends ChangeNotifier {
  static const _soundKey = 'sound';
  static const _vibrationKey = 'vibration';
  static const _avatarKey = 'avatar';
  static const _ownedKey = 'cosmetics_owned';
  static const _emotesKey = 'cosmetics_emotes';
  static const _boardKey = 'cosmetics_board';
  static const _penKey = 'cosmetics_pen';
  static const _themeKey = 'cosmetics_theme';

  SharedPreferences? _prefs;
  bool _sound = true;
  bool _vibration = true;
  int? _avatar;
  Cosmetics? _cosmetics;

  bool get sound => _sound;
  bool get vibration => _vibration;

  /// null, dopóki gracz nic nie wybrał.
  int? get avatar => _avatar;

  /// Wybrane emotki, kartka, styl rysowania i motyw oraz ostatnio znane posiadane rzeczy.
  Cosmetics get cosmetics => _cosmetics ?? const Cosmetics();

  /// false na nowym urządzeniu: wybór trzeba wziąć z serwera.
  bool get cosmeticsChosen => _cosmetics != null;

  /// Wczytuje zapisane ustawienia. Bez zapisu oba są włączone.
  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    _sound = _prefs!.getBool(_soundKey) ?? true;
    _vibration = _prefs!.getBool(_vibrationKey) ?? true;
    _avatar = _prefs!.getInt(_avatarKey);
    final emotes = _prefs!.getStringList(_emotesKey);
    _cosmetics = emotes == null
        ? null
        : Cosmetics.parse(
            owned: _prefs!.getStringList(_ownedKey) ?? const [],
            emotes: emotes,
            board: _prefs!.getString(_boardKey),
            pen: _prefs!.getString(_penKey),
            theme: _prefs!.getString(_themeKey));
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

  /// null kasuje wybór (po usunięciu konta albo przejściu na inne).
  Future<void> setCosmetics(Cosmetics? c) async {
    _cosmetics = c;
    notifyListeners();
    if (c == null) {
      for (final key in [_ownedKey, _emotesKey, _boardKey, _penKey, _themeKey]) {
        await _prefs?.remove(key);
      }
      return;
    }
    await _prefs?.setStringList(_ownedKey, c.owned.toList());
    await _prefs?.setString(_boardKey, c.board.name);
    await _prefs?.setString(_penKey, c.pen.name);
    await _prefs?.setString(_themeKey, c.theme.name);
    await _prefs?.setStringList(_emotesKey, [for (final e in c.emotes) e.name]);
  }
}

/// Ustawienia całej aplikacji. `main()` wczytuje je przed pierwszym ekranem.
final gameSettings = GameSettings();
