// Baner na dole ekranu (ADR 0014). Bez aktywnych reklam nie zajmuje miejsca.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'game_ads.dart';

/// Odstęp nad banerem, żeby palec sięgający do przycisku nie trafił w reklamę.
const adBannerGap = 12.0;

/// Baner pod kartką wyniku. Kartka wchodzi, gdy gracz Szału może jeszcze stukać w TAP w tym samym miejscu,
/// więc reklama pojawia się dopiero po [showAfter]. Na niskim ekranie (telefon poziomo) jest mniejsza.
class ResultBanner extends StatelessWidget {
  const ResultBanner({super.key});

  static const showAfter = Duration(milliseconds: 1500);
  static const _lowScreen = 440.0;

  @override
  Widget build(BuildContext context) => AdBanner(
        size: MediaQuery.sizeOf(context).height < _lowScreen ? AdSize.banner : AdSize.largeBanner,
        showAfter: showAfter,
      );
}

class AdBanner extends StatefulWidget {
  const AdBanner({super.key, this.size = AdSize.banner, this.showAfter = Duration.zero});

  final AdSize size;

  /// Przez tyle od wejścia na ekran miejsce jest puste, choć reklama już się ładuje.
  final Duration showAfter;

  @override
  State<AdBanner> createState() => _AdBannerState();
}

class _AdBannerState extends State<AdBanner> {
  final _ads = gameAds;
  BannerAd? _ad;
  bool _loaded = false;
  bool _onScreen = false;
  late bool _canShow = widget.showAfter == Duration.zero;
  Timer? _showTimer;

  @override
  void initState() {
    super.initState();
    _ads.addListener(_onStatus);
    if (!_canShow) _showTimer = Timer(widget.showAfter, () => setState(() => _canShow = true));
  }

  /// Obrót telefonu może zmienić rozmiar: stara reklama nie pasuje do nowego miejsca.
  @override
  void didUpdateWidget(AdBanner old) {
    super.didUpdateWidget(old);
    if (old.size == widget.size) return;
    _drop();
    _sync();
  }

  /// Ekran przykryty innym (menu w trakcie meczu) ma wyłączone tickery: wtedy zwalniamy reklamę,
  /// a po powrocie ładujemy nową.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _onScreen = TickerMode.valuesOf(context).enabled;
    _sync();
  }

  void _onStatus() => setState(_sync);

  void _sync() {
    if (!_onScreen || _ads.status != AdsStatus.ready) {
      _drop();
    } else {
      _ad ??= _ads.createBanner(size: widget.size, onLoaded: _onLoaded, onFailed: _onFailed)..load();
    }
  }

  void _drop() {
    final ad = _ad;
    if (ad == null) return;
    _ad = null;
    _loaded = false;
    // Reklamę wolno zwolnić dopiero, gdy AdWidget zniknie z drzewa.
    WidgetsBinding.instance.addPostFrameCallback((_) => ad.dispose());
  }

  void _onLoaded(Ad ad) {
    if (mounted && ad == _ad) setState(() => _loaded = true);
  }

  void _onFailed(Ad ad) {
    if (_loaded) return; // nieudane odświeżenie: na ekranie zostaje poprzednia reklama
    ad.dispose();
    if (ad == _ad) _ad = null;
  }

  @override
  void dispose() {
    _ads.removeListener(_onStatus);
    _showTimer?.cancel();
    _ad?.dispose();
    super.dispose();
  }

  /// Miejsce jest stałe od startu SDK, także po nieudanym ładowaniu: puste i przezroczyste, bez skoku układu.
  @override
  Widget build(BuildContext context) {
    if (_ads.status == AdsStatus.off) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: adBannerGap),
      child: SizedBox(
        width: widget.size.width.toDouble(),
        height: widget.size.height.toDouble(),
        child: _loaded && _canShow ? AdWidget(ad: _ad!) : null,
      ),
    );
  }
}
