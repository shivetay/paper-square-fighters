// Ustawienia gracza zapisane na urządzeniu: dźwięk, wibracje, zgoda na raporty awarii, wybrany awatar,
// kosmetyki, zakup „Bez reklam”, grupę niedokończonego zakupu miejsc i postęp samouczka (działają też offline).

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../net/cosmetics.dart';

/// Ile meczów z botem trwa rozgrzewka, zanim „Quick match” zacznie szukać ludzi (ADR 0028).
const warmupGoal = 2;

/// Karteczki samouczka. Każda pokazuje się raz.
enum TutorialNote { moment, frenzy, combo, ko, ring, last }

class GameSettings extends ChangeNotifier {
  static const _soundKey = 'sound';
  static const _vibrationKey = 'vibration';
  static const _crashReportsKey = 'crash_reports';
  static const _crashCleanupKey = 'crash_reports_cleanup';
  static const _avatarKey = 'avatar';
  static const _ownedKey = 'cosmetics_owned';
  static const _emotesKey = 'cosmetics_emotes';
  static const _boardKey = 'cosmetics_board';
  static const _penKey = 'cosmetics_pen';
  static const _themeKey = 'cosmetics_theme';
  static const _adsRemovedKey = 'ads_removed';
  static const _placesGroupKey = 'group_places_for';
  static const _warmupKey = 'tutorial_matches';
  static const _notesKey = 'tutorial_notes';

  SharedPreferences? _prefs;
  bool _sound = true;
  bool _vibration = true;
  bool? _crashReports;
  bool _crashCleanup = false;
  int? _avatar;
  Cosmetics? _cosmetics;
  bool _adsRemoved = false;
  String? _placesGroup;
  int _warmupMatches = 0;
  Set<TutorialNote> _notes = {};

  bool get sound => _sound;
  bool get vibration => _vibration;

  /// Zgoda na raporty awarii (ADR 0027); null = gracz jeszcze nie odpowiedział.
  bool? get crashReports => _crashReports;

  /// Po wycofaniu zgody: na telefonie zostały raporty do skasowania przy następnym starcie.
  bool get crashCleanup => _crashCleanup;

  /// null, dopóki gracz nic nie wybrał.
  int? get avatar => _avatar;

  /// Wybrane emotki, kartka, styl rysowania i motyw oraz ostatnio znane posiadane rzeczy.
  Cosmetics get cosmetics => _cosmetics ?? const Cosmetics();

  /// false na nowym urządzeniu: wybór trzeba wziąć z serwera.
  bool get cosmeticsChosen => _cosmetics != null;

  /// Uprawnienie „Bez reklam” z ostatniej odpowiedzi serwera (ADR 0033). Zmienia je [GameAds.setRemoved].
  bool get adsRemoved => _adsRemoved;

  /// Grupa, dla której gracz otworzył okno zakupu miejsc (ADR 0034); null = nie ma czego dokańczać.
  String? get placesGroup => _placesGroup;

  /// Mecze z botem rozegrane do końca, najwyżej [warmupGoal].
  int get warmupMatches => _warmupMatches;
  bool get warmupDone => _warmupMatches >= warmupGoal;
  bool noteSeen(TutorialNote note) => _notes.contains(note);

  /// Wczytuje zapisane ustawienia. Bez zapisu oba są włączone.
  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    _sound = _prefs!.getBool(_soundKey) ?? true;
    _vibration = _prefs!.getBool(_vibrationKey) ?? true;
    _crashReports = _prefs!.getBool(_crashReportsKey);
    _crashCleanup = _prefs!.getBool(_crashCleanupKey) ?? false;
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
    _adsRemoved = _prefs!.getBool(_adsRemovedKey) ?? false;
    _placesGroup = _prefs!.getString(_placesGroupKey);
    _warmupMatches = _prefs!.getInt(_warmupKey) ?? 0;
    final notes = _prefs!.getStringList(_notesKey) ?? const [];
    _notes = {for (final n in TutorialNote.values) if (notes.contains(n.name)) n};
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

  Future<void> setCrashReports(bool on) async {
    _crashReports = on;
    notifyListeners();
    await _prefs?.setBool(_crashReportsKey, on);
  }

  Future<void> setCrashCleanup(bool needed) async {
    if (_crashCleanup == needed) return;
    _crashCleanup = needed;
    await _prefs?.setBool(_crashCleanupKey, needed);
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

  Future<void> setAdsRemoved(bool removed) async {
    _adsRemoved = removed;
    notifyListeners();
    await _prefs?.setBool(_adsRemovedKey, removed);
  }

  Future<void> setPlacesGroup(String? groupId) async {
    _placesGroup = groupId;
    await (groupId == null ? _prefs?.remove(_placesGroupKey) : _prefs?.setString(_placesGroupKey, groupId));
  }

  /// Mecz z botem skończony. Postęp samouczka zostaje na urządzeniu także po usunięciu konta.
  Future<void> countBotMatch() async {
    if (warmupDone) return;
    await _saveTutorial(_warmupMatches + 1, _notes);
  }

  Future<void> markNote(TutorialNote note) async {
    if (noteSeen(note)) return;
    await _saveTutorial(_warmupMatches, {..._notes, note});
  }

  /// Gracz z punktami w rankingu zna już grę: bez rozgrzewki i karteczek.
  Future<void> skipTutorial() => _saveTutorial(warmupGoal, TutorialNote.values.toSet());

  Future<void> _saveTutorial(int matches, Set<TutorialNote> notes) async {
    _warmupMatches = matches;
    _notes = notes;
    notifyListeners();
    await _prefs?.setInt(_warmupKey, matches);
    await _prefs?.setStringList(_notesKey, [for (final n in notes) n.name]);
  }
}

/// Ustawienia całej aplikacji. `main()` wczytuje je przed pierwszym ekranem.
final gameSettings = GameSettings();
