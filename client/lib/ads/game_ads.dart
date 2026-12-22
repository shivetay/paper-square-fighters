// Reklamy AdMob w czterech stałych miejscach, bez nagród (ADR 0016): menu, profil, szukanie rywala
// i kartka wyniku. Poza buildem debug na telefonie nic tu nie wywołuje wtyczki,
// a start SDK z procesem Androida wycina manifest release.

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// off = bez reklam; starting = SDK startuje, banery trzymają już miejsce; ready = można ładować.
enum AdsStatus { off, starting, ready }

class GameAds extends ChangeNotifier {
  // Testowe jednostki Google (developers.google.com/admob/android/test-ads i /ios/test-ads).
  // Prawdziwe dopiero ze zgodą i polityką prywatności (ADR 0016).
  static bool get _android => defaultTargetPlatform == TargetPlatform.android;
  static String get _bannerId =>
      _android ? 'ca-app-pub-3940256099942544/6300978111' : 'ca-app-pub-3940256099942544/2934735716';

  // Bez formularza zgody tylko reklamy niespersonalizowane.
  static const _request = AdRequest(nonPersonalizedAds: true);

  static bool get _supported =>
      kDebugMode && !kIsWeb && (_android || defaultTargetPlatform == TargetPlatform.iOS);

  AdsStatus _status = AdsStatus.off;

  AdsStatus get status => _status;

  /// Uruchamia SDK w tle. Miejsce na baner jest zarezerwowane od pierwszej klatki, żeby menu nie skakało.
  Future<void> init() async {
    if (!_supported) return;
    _setStatus(AdsStatus.starting);
    try {
      await MobileAds.instance.initialize();
      _setStatus(AdsStatus.ready);
    } catch (e) {
      debugPrint('Ads: init failed (${e.runtimeType})');
      _setStatus(AdsStatus.off);
    }
  }

  void _setStatus(AdsStatus status) {
    _status = status;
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
