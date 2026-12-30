// Wymuszona aktualizacja z Google Play (ADR 0021): gdy sklep ma dla gracza nowszą wersję, gra jest zablokowana,
// dopóki jej nie zainstaluje. Blokada czeka na menu, więc nigdy nie przerywa meczu ani treningu.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:url_launcher/url_launcher.dart';

import '../menu_gate.dart';
import '../update_required_screen.dart';

/// Sklep z aktualizacjami; w testach atrapa.
abstract interface class UpdateStore {
  /// Czy jest nowsza wersja (także zaczęta i przerwana). Rzuca, gdy nie da się tego ustalić.
  Future<bool> updateAvailable();

  /// Pełnoekranowa aktualizacja, a gdy Google jej nie otworzy, strona gry w sklepie. Kończy się, gdy gracz ją zamknie.
  Future<void> startUpdate();
}

class PlayUpdateStore implements UpdateStore {
  static final storePage =
      Uri.parse('https://play.google.com/store/apps/details?id=com.papersquare.paper_square_fighters');

  bool _canStart = false;

  @override
  Future<bool> updateAvailable() async {
    final info = await InAppUpdate.checkForUpdate();
    _canStart = info.immediateUpdateAllowed;
    return switch (info.updateAvailability) {
      UpdateAvailability.updateAvailable || UpdateAvailability.developerTriggeredUpdateInProgress => true,
      UpdateAvailability.updateNotAvailable => false,
      UpdateAvailability.unknown => throw StateError('update availability unknown'),
    };
  }

  @override
  Future<void> startUpdate() async {
    // Play nie otwiera wtedy okna, a wtyczka nigdy nie kończy wywołania. To samo grozi przy drugim użyciu
    // tego samego sprawdzenia. Strona sklepu jest wtedy jedynym wyjściem z blokady.
    if (_canStart) {
      _canStart = false;
      if (await InAppUpdate.performImmediateUpdate() != AppUpdateResult.inAppUpdateFailed) return;
    }
    await launchUrl(storePage, mode: LaunchMode.externalApplication);
  }
}

class ForcedUpdate {
  ForcedUpdate(this._store, this._gate);

  final UpdateStore _store;
  final MenuGate _gate;

  /// Tylko wersja ze sklepu; debug i inne platformy nie sprawdzają.
  static bool get supported => kReleaseMode && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Ekran blokady; null = gra działa.
  Route<void>? _block;

  /// Jedno sprawdzenie i jedno okno sklepu naraz.
  bool _running = false;

  /// Czy po sprawdzeniu otworzyć okno sklepu: przy nowej blokadzie albo po przycisku. Samo wznowienie aplikacji
  /// go nie otwiera, bo następuje też po anulowaniu i okno wracałoby w kółko.
  bool _openStore = false;

  /// Sprawdza teraz i po każdym powrocie aplikacji na pierwszy plan. Zwrócony obiekt kończy nasłuch.
  AppLifecycleListener start() {
    unawaited(_check());
    return AppLifecycleListener(onShow: _check);
  }

  Future<void> _check() async {
    if (_running) return;
    _running = true;
    try {
      if (!await _store.updateAvailable()) return _unblock();
      if (_block == null) {
        await _gate.onMenu(() async => _showBlock());
        _openStore = true;
      }
      if (_openStore) await _store.startUpdate();
    } catch (e) {
      // Bez sieci albo spoza sklepu gra działa dalej, a blokada, która już stoi, zostaje.
      debugPrint('Update: failed (${e.runtimeType})');
    } finally {
      _openStore = false;
      _running = false;
    }
  }

  /// Przycisk na ekranie blokady. Gdy sprawdzenie już trwa, okno otworzy się po nim.
  void _update() {
    _openStore = true;
    unawaited(_check());
  }

  void _showBlock() {
    final block = MaterialPageRoute<void>(
        settings: const LockedScreen(), builder: (_) => UpdateRequiredScreen(onUpdate: _update));
    unawaited(_gate.navigator!.push(block));
    _block = block;
  }

  void _unblock() {
    final block = _block;
    if (block == null) return;
    _block = null;
    block.navigator?.removeRoute(block);
  }
}
