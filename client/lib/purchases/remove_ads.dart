// Zakup „Bez reklam” (ADR 0033): stan dla sklepu, kupowanie, przywracanie i dokańczanie zerwanych zakupów.
// Uprawnienie daje tylko serwer, a zakup w Google Play potwierdzamy dopiero po jego odpowiedzi.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../ads/game_ads.dart';
import '../feedback/settings.dart';
import '../net/purchases.dart';
import 'store_item.dart';

class RemoveAds extends StoreItem {
  RemoveAds({super.billing}) : super(removeAdsProduct);

  @override
  StoreState get state => gameSettings.adsRemoved ? StoreState.owned : super.state;

  /// Pyta serwer o uprawnienie i dokańcza zakupy, których sklep nie ma jeszcze za potwierdzone.
  /// Bez serwera obowiązuje uprawnienie zapamiętane na telefonie, chyba że [forgetOffline].
  @override
  Future<void> refresh({bool forgetOffline = false}) => check(
        onServer: (server) => gameAds.setRemoved(server.removeAds),
        onOffline: forgetOffline ? () => gameAds.setRemoved(false) : null,
        onOwned: (owned) async {
          for (final p in owned) {
            // Potwierdzony zakup może należeć do innego profilu: przenosi go tylko „Restore purchases”.
            if (p.pendingCompletePurchase) await _claim(p, quiet: true);
          }
        },
      );

  /// Przenosi na ten profil zakup z konta Google Play gracza.
  Future<void> restore() async {
    if (state != StoreState.ready) return;
    show(StoreState.busy);
    try {
      final owned = (await billing!.owned()).where((p) => p.productID == id);
      if (owned.isEmpty) return show(idle, 'No purchase found on this Google Play account.');
      for (final p in owned) {
        await _claim(p, restore: true);
      }
    } catch (e) {
      debugPrint('Purchases: restore failed (${e.runtimeType})');
      show(idle, 'Could not restore purchases. Try again in a moment.');
    }
  }

  @override
  Future<void> onPaid(PurchaseDetails purchase) => _claim(purchase);

  @override
  void onFailed() => show(idle, 'The purchase did not go through. If you already own it, tap Restore purchases.');

  /// Zgłasza zakup serwerowi. [quiet]: bez pytania gracza, więc i bez komunikatów o odmowie.
  Future<void> _claim(PurchaseDetails purchase, {bool restore = false, bool quiet = false}) async {
    final (:error, :current) = await send(
        (source) => source.claimRemoveAds(purchase.verificationData.serverVerificationData, restore: restore));
    // Konto zniknęło w trakcie: niepotwierdzony zakup dokończy następny start, już na nowym profilu.
    if (!current) return;
    if (error == null) {
      dropCheck();
      gameAds.setRemoved(true);
      show(idle);
    } else if (error == PurchaseError.pending) {
      show(StoreState.pending);
    } else {
      show(idle, quiet ? null : _refusal(error, restore: restore));
    }
    // in_use też znaczy, że serwer sprawdził zakup w Google; bez potwierdzenia Google zwróciłby pieniądze.
    if ((error == null || error == PurchaseError.inUse) && purchase.pendingCompletePurchase) {
      try {
        await billing!.complete(purchase);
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
    leaveProfile();
    dropCheck();
    gameAds.setRemoved(false);
    show(idle == StoreState.ready ? idle : super.state);
  }

  /// Po przejściu na inny profil obowiązuje jego uprawnienie, także gdy serwer akurat nie odpowiada.
  Future<void> profileSwitched() {
    leaveProfile();
    return refresh(forgetOffline: true);
  }
}

/// Zakup całej aplikacji; testy podstawiają świeży obiekt.
RemoveAds removeAds = RemoveAds();
