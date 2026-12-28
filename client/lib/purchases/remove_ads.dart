// Zakup „Bez reklam” (ADR 0033): stan dla sklepu, kupowanie, przywracanie i dokańczanie zerwanych zakupów.
// Uprawnienie daje tylko serwer, a zakup w Google Play potwierdzamy dopiero po jego odpowiedzi.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../ads/game_ads.dart';
import '../feedback/settings.dart';
import '../net/purchases.dart';
import 'billing.dart';

enum RemoveAdsState {
  checking,
  comingSoon, // serwer bez kluczy, brak produktu w sklepie albo nie Android
  offline,
  ready, // można kupić za [RemoveAds.price]
  busy, // okno Google Play albo potwierdzanie na serwerze
  pending, // gracz wybrał płatność, która jeszcze nie doszła
  owned,
}

class RemoveAds extends ChangeNotifier {
  /// [billing]: null = na tej platformie nie ma zakupów. Prawdziwy sklep rusza dopiero, gdy serwer przyjmuje zakupy.
  RemoveAds({Billing? billing}) : _billing = billing ?? (PlayBilling.supported ? PlayBilling() : null);

  final Billing? _billing;
  PurchasesSource Function()? _source;
  StreamSubscription<List<PurchaseDetails>>? _updates;
  ProductDetails? _product;
  RemoveAdsState _state = RemoveAdsState.checking;
  String? _message;

  /// Numer sprawdzenia i profilu: spóźniona odpowiedź nie nadpisuje nowszego stanu ani nie trafia do innego profilu.
  int _check = 0;
  int _profile = 0;

  RemoveAdsState get state => gameSettings.adsRemoved ? RemoveAdsState.owned : _state;

  /// Cena z Google Play, w walucie gracza.
  String get price => _product?.price ?? '';

  /// Co poszło nie tak albo co gracz ma zrobić; null = nic.
  String? get message => _message;

  /// Pierwsze sprawdzenie. [source] daje źródło dla bieżącego adresu serwera.
  void start(PurchasesSource Function() source) {
    _source = source;
    unawaited(refresh());
  }

  /// Pyta serwer o uprawnienie i dokańcza zakupy, których sklep nie ma jeszcze za potwierdzone.
  /// Bez serwera obowiązuje uprawnienie zapamiętane na telefonie, chyba że [forgetOffline].
  Future<void> refresh({bool forgetOffline = false}) async {
    final source = _source;
    if (source == null) return;
    final check = ++_check;
    final Purchases server;
    try {
      server = await source().load();
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      if (check != _check) return;
      if (forgetOffline) gameAds.setRemoved(false);
      _show(RemoveAdsState.offline);
      return;
    }
    if (check != _check) return;
    gameAds.setRemoved(server.removeAds);
    final billing = _billing;
    if (billing == null || !server.available) return _show(RemoveAdsState.comingSoon);
    try {
      _updates ??= billing.updates.listen(_onUpdates);
      final product = await billing.product(removeAdsProduct);
      final owned = await billing.owned();
      if (check != _check) return;
      _product = product;
      _show(_idle);
      for (final p in owned) {
        // Potwierdzony zakup może należeć do innego profilu: przenosi go tylko „Restore purchases”.
        if (p.productID == removeAdsProduct && p.pendingCompletePurchase) await _claim(p, quiet: true);
      }
    } catch (e) {
      debugPrint('Purchases: check failed (${e.runtimeType})');
      if (check == _check) _show(RemoveAdsState.offline);
    }
  }

  RemoveAdsState get _idle => _product == null ? RemoveAdsState.comingSoon : RemoveAdsState.ready;

  Future<void> buy() async {
    final product = _product;
    if (state != RemoveAdsState.ready || product == null) return;
    _show(RemoveAdsState.busy);
    var opened = false;
    try {
      opened = await _billing!.buy(product);
    } catch (e) {
      debugPrint('Purchases: buy failed (${e.runtimeType})');
    }
    if (!opened) _show(_idle, _failed);
  }

  /// Przenosi na ten profil zakup z konta Google Play gracza.
  Future<void> restore() async {
    if (state != RemoveAdsState.ready) return;
    _show(RemoveAdsState.busy);
    try {
      final owned = (await _billing!.owned()).where((p) => p.productID == removeAdsProduct);
      if (owned.isEmpty) return _show(_idle, 'No purchase found on this Google Play account.');
      for (final p in owned) {
        await _claim(p, restore: true);
      }
    } catch (e) {
      debugPrint('Purchases: restore failed (${e.runtimeType})');
      _show(_idle, 'Could not restore purchases. Try again in a moment.');
    }
  }

  void _onUpdates(List<PurchaseDetails> updates) {
    for (final p in updates) {
      switch (p.status) {
        case PurchaseStatus.pending:
          _show(RemoveAdsState.pending);
        case PurchaseStatus.canceled:
          _show(_idle);
        case PurchaseStatus.purchased when p.productID == removeAdsProduct:
          _show(RemoveAdsState.busy);
          unawaited(_claim(p));
        default:
          _show(_idle, _failed);
      }
    }
  }

  static const _failed = 'The purchase did not go through. If you already own it, tap Restore purchases.';

  /// Zgłasza zakup serwerowi. [quiet]: bez pytania gracza, więc i bez komunikatów o odmowie.
  Future<void> _claim(PurchaseDetails purchase, {bool restore = false, bool quiet = false}) async {
    final profile = _profile;
    PurchaseError? error;
    try {
      await _source!().claimRemoveAds(purchase.verificationData.serverVerificationData, restore: restore);
    } on PurchaseRefused catch (e) {
      error = e.error;
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      error = PurchaseError.later;
    }
    // Konto zniknęło w trakcie: niepotwierdzony zakup dokończy następny start, już na nowym profilu.
    if (profile != _profile) return;
    if (error == null) {
      _check++; // wcześniejszy odczyt mógł jeszcze nie widzieć zakupu
      gameAds.setRemoved(true);
      _show(_idle);
    } else if (error == PurchaseError.pending) {
      _show(RemoveAdsState.pending);
    } else {
      _show(_idle, quiet ? null : _refusal(error, restore: restore));
    }
    // in_use też znaczy, że serwer sprawdził zakup w Google; bez potwierdzenia Google zwróciłby pieniądze.
    if ((error == null || error == PurchaseError.inUse) && purchase.pendingCompletePurchase) {
      try {
        await _billing!.complete(purchase);
      } catch (e) {
        debugPrint('Purchases: complete failed (${e.runtimeType})'); // ponowi następny start
      }
    }
  }

  static String _refusal(PurchaseError error, {required bool restore}) => switch (error) {
        PurchaseError.refunded => 'This purchase was refunded.',
        PurchaseError.invalid => 'Google Play did not confirm this purchase.',
        PurchaseError.inUse => 'Another profile uses this purchase. Tap Restore purchases to move it here.',
        _ when restore => 'Could not restore purchases. Try again in a moment.',
        _ => 'We could not confirm the purchase yet. The game will try again the next time it starts.',
      };

  /// Po usunięciu konta: nowe konto nie ma zakupu, dopóki gracz go nie przywróci.
  void profileDeleted() {
    _profile++;
    _check++;
    gameAds.setRemoved(false);
    _show(_product == null ? _state : RemoveAdsState.ready);
  }

  /// Po przejściu na inny profil obowiązuje jego uprawnienie, także gdy serwer akurat nie odpowiada.
  Future<void> profileSwitched() {
    _profile++;
    return refresh(forgetOffline: true);
  }

  void _show(RemoveAdsState state, [String? message]) {
    _state = state;
    _message = message;
    notifyListeners();
  }

  @override
  void dispose() {
    _updates?.cancel();
    super.dispose();
  }
}

/// Zakup całej aplikacji; testy podstawiają świeży obiekt.
RemoveAds removeAds = RemoveAds();
