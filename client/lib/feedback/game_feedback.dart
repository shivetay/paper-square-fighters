// Dźwięk i wibracje gry w jednym miejscu. Każde zdarzenie sprawdza ustawienia gracza,
// więc ekrany nie wołają HapticFeedback ani odtwarzacza bezpośrednio.
// To tylko odpowiedź na tap w kliencie: ocenę i kratki dalej daje serwer.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import 'settings.dart';

/// Efekty dźwiękowe z `assets/sounds/` (generuje je `tools/sounds.py`).
enum Sfx { tap, frenzyTap, perfect, pen, tick, start, win, lose, draw }

String _asset(Sfx s) => switch (s) {
      Sfx.frenzyTap => 'assets/sounds/frenzy_tap.wav',
      _ => 'assets/sounds/${s.name}.wav',
    };

/// Wyjście dźwięku. W testach i gdy silnik się nie uruchomi, gra jest cicha.
abstract class SoundOutput {
  void play(Sfx sfx);
}

class SilentOutput implements SoundOutput {
  const SilentOutput();
  @override
  void play(Sfx sfx) {}
}

/// SoLoud: małe opóźnienie, więc nadąża za 12 tapami/s w Szale.
class SoloudOutput implements SoundOutput {
  SoloudOutput._(this._sources);

  final Map<Sfx, AudioSource> _sources;

  static Future<SoloudOutput> start() async {
    final soloud = SoLoud.instance;
    await soloud.init();
    final sources = <Sfx, AudioSource>{};
    for (final s in Sfx.values) {
      sources[s] = await soloud.loadAsset(_asset(s));
    }
    return SoloudOutput._(sources);
  }

  @override
  void play(Sfx sfx) {
    final source = _sources[sfx];
    if (source != null) SoLoud.instance.play(source);
  }
}

class GameFeedback {
  GameFeedback(this.settings, [this.output = const SilentOutput()]);

  final GameSettings settings;
  SoundOutput output;

  int? _lastDigit;
  Timer? _secondPulse;

  /// Uruchamia silnik dźwięku. Gdy się nie uda (np. przeglądarka bez wsparcia), gra zostaje cicha.
  Future<void> init() async {
    try {
      output = await SoloudOutput.start();
    } catch (e) {
      if (kDebugMode) debugPrint('Dźwięk: $e');
    }
  }

  void _sound(Sfx sfx) {
    if (settings.sound) output.play(sfx);
  }

  void _haptic(Future<void> Function() pulse) {
    if (settings.vibration) pulse();
  }

  /// Tap w Momencie: od razu, zanim serwer oceni.
  void tap() {
    _haptic(HapticFeedback.lightImpact);
    _sound(Sfx.tap);
  }

  /// Tap w Szale: krótszy i lżejszy, bo tapów jest kilka na sekundę.
  void frenzyTap() {
    _haptic(HapticFeedback.selectionClick);
    _sound(Sfx.frenzyTap);
  }

  /// PERFECT!: mocna podwójna wibracja i dzwonek. Online przychodzi z wynikiem Momentu z serwera.
  void perfect() {
    _sound(Sfx.perfect);
    if (!settings.vibration) return;
    HapticFeedback.heavyImpact();
    _secondPulse?.cancel();
    _secondPulse = Timer(const Duration(milliseconds: 110), () {
      if (settings.vibration) HapticFeedback.heavyImpact();
    });
  }

  /// Wynik Momentu przysłany przez serwer (online). PERFECT! czuć dopiero tu, bo tap ocenia serwer;
  /// przy samym tapie jest tylko [tap].
  void momentResult({required bool perfect, required bool squaresWon}) {
    if (perfect) this.perfect();
    if (squaresWon) this.squaresWon();
  }

  /// Gracz wygrał Moment i jego kratki się zamalowują.
  void squaresWon() => _sound(Sfx.pen);

  /// Odliczanie przed walką. Woła się co klatkę; dźwięk gra tylko przy zmianie cyfry 3, 2, 1.
  void countdown(int leftMs) {
    if (leftMs <= 0) return;
    final digit = (leftMs / 1000).ceil().clamp(1, 3);
    if (digit == _lastDigit) return;
    _lastDigit = digit;
    _sound(Sfx.tick);
  }

  /// START!
  void fightStart() {
    _lastDigit = null;
    _haptic(HapticFeedback.mediumImpact);
    _sound(Sfx.start);
  }

  /// Rywal znaleziony: trzeba potwierdzić gotowość.
  void opponentFound() => _haptic(HapticFeedback.heavyImpact);

  /// Zwykłe potwierdzenie przycisku (np. „Ready!”).
  void confirm() => _haptic(HapticFeedback.lightImpact);

  /// Koniec meczu. [won]: null = remis.
  void matchEnd({required bool? won}) => _sound(won == null
      ? Sfx.draw
      : won
          ? Sfx.win
          : Sfx.lose);
}

/// Dźwięk i wibracje całej aplikacji. `main()` uruchamia silnik dźwięku.
final gameFeedback = GameFeedback(gameSettings);
