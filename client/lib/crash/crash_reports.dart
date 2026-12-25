// Raporty awarii w Firebase Crashlytics, tylko za zgodą gracza i tylko w wersji ze sklepu (ADR 0027).
// Bez zgody Firebase w ogóle nie startuje. Raport ma typ błędu i stos, bez treści wyjątku, bo ta może zawierać
// adres z tokenem sesji albo wiadomość serwera.

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../feedback/settings.dart';
import '../menu_gate.dart';
import 'crash_consent.dart';
import 'crash_place.dart';

/// SDK raportów; w testach atrapa.
abstract interface class CrashSdk {
  /// Uruchamia SDK. Kolejne wywołania nic nie robią.
  Future<void> init();

  /// Czy SDK może wysyłać. Pamięta to między uruchomieniami; na nowym telefonie nie może.
  bool get enabled;
  Future<void> setEnabled(bool on);

  /// Czy na telefonie czekają raporty z poprzednich uruchomień. Tylko przy wyłączonym wysyłaniu.
  Future<bool> hasUnsent();
  Future<void> deleteUnsent();

  Future<void> setKey(String key, String value);
  Future<void> record(String error, StackTrace? stack);
}

class FirebaseCrashSdk implements CrashSdk {
  FirebaseCrashlytics get _sdk => FirebaseCrashlytics.instance;

  @override
  Future<void> init() => Firebase.initializeApp();

  @override
  bool get enabled => _sdk.isCrashlyticsCollectionEnabled;

  @override
  Future<void> setEnabled(bool on) => _sdk.setCrashlyticsCollectionEnabled(on);

  @override
  Future<bool> hasUnsent() => _sdk.checkForUnsentReports();

  @override
  Future<void> deleteUnsent() => _sdk.deleteUnsentReports();

  @override
  Future<void> setKey(String key, String value) => _sdk.setCustomKey(key, value);

  @override
  Future<void> record(String error, StackTrace? stack) => _sdk.recordError(error, stack, printDetails: false);
}

class CrashReports {
  /// [_sdk] = null: ta wersja gry nie wysyła raportów i nie pyta o zgodę.
  CrashReports(this._sdk, this._settings, this._place, this._gate);

  final CrashSdk? _sdk;
  final GameSettings _settings;
  final CrashPlaceObserver _place;
  final MenuGate _gate;

  /// Tylko wersja ze sklepu; debug, przeglądarka i iOS nie mają raportów.
  static bool get supported => kReleaseMode && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get available => _sdk != null;
  bool get _allowed => _settings.crashReports ?? false;

  /// Czy w tym uruchomieniu SDK mogło już ruszyć.
  bool _started = false;
  bool _recording = false;

  /// Gracz skończył mecz, a jeszcze nie odpowiedział.
  bool _askDue = false;

  /// Zmiany stanu SDK idą po kolei, także przy szybkim przełączaniu.
  Future<void> _work = Future.value();

  /// Klucze i błędy też idą po kolei, żeby raport miał ekran, na którym powstał błąd.
  Future<void> _reports = Future.value();

  /// Podpina się pod błędy Fluttera i Darta, a za wcześniejszą zgodą uruchamia SDK w tle.
  void start() {
    if (_sdk == null) return;
    final flutterError = FlutterError.onError;
    FlutterError.onError = (details) {
      flutterError?.call(details);
      _record(details.exception, details.stack);
    };
    final otherError = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stack) {
      _record(error, stack);
      return otherError?.call(error, stack) ?? false; // false = domyślne wypisanie błędu zostaje
    };
    _place.addListener(_sendPlace);
    unawaited(_apply());
  }

  /// Mecz rozegrany do końca. Pytanie pojawi się w menu, przez [askIfDue].
  void matchPlayed() => _askDue = _settings.crashReports == null;

  /// Pyta raz, po pierwszym meczu. Zamknięcie okna bez wyboru liczy się jako odmowa.
  Future<void> askIfDue() async {
    if (_sdk == null || !_askDue) return;
    _askDue = false;
    await _gate.onMenu(() async {
      if (_settings.crashReports != null) return;
      final allowed = await askCrashConsent(_gate.navigator!.context) ?? false;
      unawaited(setAllowed(allowed)); // start SDK nie zatrzymuje kolejki okien w menu
    });
  }

  /// Odpowiedź gracza z okna albo z ustawień. Działa od razu.
  Future<void> setAllowed(bool on) async {
    try {
      await _settings.setCrashReports(on);
    } finally {
      await _apply();
    }
  }

  /// Dopasowuje SDK do bieżącej zgody. Błąd Firebase nigdy nie dociera do gry.
  Future<void> _apply() => _work = _work.then((_) async {
        try {
          await (_allowed ? _turnOn(_sdk!) : _turnOff(_sdk!));
        } catch (e) {
          debugPrint('Crash reports: failed (${e.runtimeType})');
        }
      });

  Future<void> _turnOn(CrashSdk sdk) async {
    if (_recording) return;
    _started = true;
    await sdk.init();
    if (!sdk.enabled) {
      // Raporty sprzed zgody nie mogą wyjść z telefonu, a włączenie wysłałoby także je.
      await _deleteUnsent(sdk);
      if (!_allowed) return;
      await sdk.setEnabled(true);
    }
    _recording = true;
    await _settings.setCrashCleanup(false);
    await _setPlace(sdk, _place.screen, _place.mode);
  }

  Future<void> _turnOff(CrashSdk sdk) async {
    _recording = false;
    if (_started) {
      await sdk.setEnabled(false);
      // SDK umie skasować raporty tylko z poprzednich uruchomień, więc bieżące znikną przy następnym starcie.
      await _settings.setCrashCleanup(true);
    } else if (_settings.crashCleanup) {
      await sdk.init();
      await _deleteUnsent(sdk);
      await _settings.setCrashCleanup(false);
    }
  }

  Future<void> _deleteUnsent(CrashSdk sdk) async {
    // SDK nie odpowiada, gdy jego start się nie udał; wtedy wysyłanie zostaje wyłączone.
    if (await sdk.hasUnsent().timeout(const Duration(seconds: 10))) await sdk.deleteUnsent();
  }

  void _sendPlace() {
    final (screen, mode) = (_place.screen, _place.mode);
    _report((sdk) => _setPlace(sdk, screen, mode));
  }

  Future<void> _setPlace(CrashSdk sdk, String screen, String mode) async {
    await sdk.setKey('screen', screen);
    await sdk.setKey('mode', mode);
  }

  void _record(Object error, StackTrace? stack) =>
      _report((sdk) => sdk.record('${error.runtimeType}', stack));

  void _report(Future<void> Function(CrashSdk sdk) send) {
    if (!_allowed) return;
    _reports = _reports.then((_) async {
      try {
        await _work; // błąd ze startu gry czeka, aż SDK ruszy
        if (_recording && _allowed) await send(_sdk!);
      } catch (e) {
        debugPrint('Crash reports: failed (${e.runtimeType})');
      }
    });
  }
}

/// Raporty całej aplikacji. `main()` je uruchamia; testy podstawiają własny obiekt.
CrashReports crashReports =
    CrashReports(CrashReports.supported ? FirebaseCrashSdk() : null, gameSettings, crashPlace, menuGate);
