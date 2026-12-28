// Reklamy AdMob w czterech stałych miejscach, bez nagród (ADR 0016): menu, profil, szukanie rywala
// i kartka wyniku. Przed startem SDK zbieramy zgodę (ADR 0018). Na iOS tylko build debug.
// Po zakupie „Bez reklam” (ADR 0033) nie ma ani banerów, ani pytania o zgodę, ani startu SDK.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../feedback/settings.dart';
import '../menu_gate.dart';

/// off = bez reklam; starting = zbieramy zgodę i startuje SDK, banery trzymają już miejsce; ready = można ładować.
enum AdsStatus { off, starting, ready }

class GameAds extends ChangeNotifier {
  // Prawdziwa jednostka tylko w release na Androidzie. Poza tym testowe jednostki Google
  // (developers.google.com/admob/android/test-ads i /ios/test-ads), bo klikanie własnych reklam grozi blokadą konta.
  static bool get _android => defaultTargetPlatform == TargetPlatform.android;
  static String get _bannerId => switch (_android) {
        true when kReleaseMode => 'ca-app-pub-2144729765788406/9597162998',
        true => 'ca-app-pub-3940256099942544/6300978111',
        false => 'ca-app-pub-3940256099942544/2934735716',
      };

  // Tylko niespersonalizowane, także za zgodą gracza (ADR 0018).
  static const _request = AdRequest(nonPersonalizedAds: true);

  static bool get _supported =>
      !kIsWeb && (_android || (kDebugMode && defaultTargetPlatform == TargetPlatform.iOS));

  AdsStatus _status = AdsStatus.off;

  AdsStatus get status => _status;

  bool _sdkStarted = false;

  bool _privacyOptions = false;

  /// Czy prawo gracza wymaga przycisku do zmiany zgody (np. w UE).
  bool get privacyOptions => _privacyOptions && !gameSettings.adsRemoved;

  /// Zbiera zgodę i uruchamia SDK w tle. Miejsce na baner jest zarezerwowane od pierwszej klatki, żeby menu nie skakało.
  /// Wołaj po wczytaniu ustawień: z zapamiętanym zakupem nic nie robi.
  Future<void> init() async {
    if (!_supported || gameSettings.adsRemoved) return;
    _setStatus(AdsStatus.starting);
    try {
      await _askForConsent();
      await _applyConsent();
    } catch (e) {
      debugPrint('Ads: init failed (${e.runtimeType})');
      _setStatus(AdsStatus.off);
    }
  }

  /// Zapamiętuje, czy gracz ma „Bez reklam”, i od razu chowa banery albo je przywraca.
  void setRemoved(bool removed) {
    if (removed == gameSettings.adsRemoved) return;
    unawaited(gameSettings.setAdsRemoved(removed));
    if (removed) {
      _setStatus(AdsStatus.off);
    } else {
      unawaited(init());
    }
  }

  /// Okno Google ze zmianą zgody, otwierane z ustawień.
  Future<void> changeConsent() async {
    try {
      await ConsentForm.showPrivacyOptionsForm(_logFormError);
      await _applyConsent();
    } catch (e) {
      debugPrint('Ads: consent change failed (${e.runtimeType})');
    }
  }

  /// Pyta Google przy każdym starcie, czy zgoda jest potrzebna, i w razie potrzeby pokazuje formularz w menu.
  /// Po błędzie (np. bez sieci) obowiązuje zgoda z poprzedniego uruchomienia.
  Future<void> _askForConsent() async {
    final consent = ConsentInformation.instance;
    final updated = Completer<bool>();
    consent.requestConsentInfoUpdate(ConsentRequestParameters(), () => updated.complete(true), (error) {
      _logFormError(error);
      updated.complete(false);
    });
    if (!await updated.future || gameSettings.adsRemoved) return;
    if (await consent.getConsentStatus() != ConsentStatus.required || !await consent.isConsentFormAvailable()) return;
    final loaded = Completer<ConsentForm?>();
    ConsentForm.loadConsentForm(loaded.complete, (error) {
      _logFormError(error);
      loaded.complete(null);
    });
    final form = await loaded.future;
    if (form == null) return;
    await menuGate.onMenu(() async {
      if (gameSettings.adsRemoved) return; // kupione, gdy formularz czekał na menu
      final closed = Completer<void>();
      form.show((error) {
        _logFormError(error);
        closed.complete();
      });
      await closed.future;
    });
    await form.dispose();
  }

  /// Bez zgody, tam gdzie jest wymagana, SDK nie startuje, a działające przestaje dostawać zapytania.
  Future<void> _applyConsent() async {
    final consent = ConsentInformation.instance;
    _privacyOptions = await consent.getPrivacyOptionsRequirementStatus() == PrivacyOptionsRequirementStatus.required;
    if (!await consent.canRequestAds() || gameSettings.adsRemoved) return _setStatus(AdsStatus.off);
    if (!_sdkStarted) {
      await MobileAds.instance.initialize();
      _sdkStarted = true;
    }
    _setStatus(AdsStatus.ready);
  }

  void _logFormError(FormError? error) {
    if (error != null) debugPrint('Ads: consent form (code ${error.errorCode})');
  }

  void _setStatus(AdsStatus status) {
    _status = gameSettings.adsRemoved ? AdsStatus.off : status; // zakup mógł dojść w trakcie startu SDK
    notifyListeners();
  }

  /// Baner w rozmiarze [size]. Ładuje go i zwalnia AdBanner.
  BannerAd createBanner(
          {required AdSize size, required void Function(Ad) onLoaded, required void Function(Ad) onFailed}) =>
      BannerAd(
        adUnitId: _bannerId,
        size: size,
        request: _request,
        listener: BannerAdListener(
          onAdLoaded: onLoaded,
          onAdFailedToLoad: (ad, error) {
            debugPrint('Ads: banner failed (code ${error.code})');
            onFailed(ad);
          },
        ),
      );
}

/// Reklamy całej aplikacji. `main()` uruchamia je w tle; testy podstawiają świeży obiekt.
GameAds gameAds = GameAds();
