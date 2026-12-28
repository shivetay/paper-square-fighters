// Zakup na stałe dla jednego profilu naraz (ADR 0033, ADR 0036): zgłaszanie i dokańczanie zerwanych zakupów.
// Uprawnienie daje tylko serwer, a zakup w Google Play potwierdzamy dopiero po jego odpowiedzi.
// Sprawdzanie i przywracanie wszystkich takich zakupów naraz jest w shop_purchases.dart.

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../net/purchases.dart';
import 'store_item.dart';

abstract class PermanentItem extends StoreItem {
  PermanentItem(super.id, {super.billing});

  /// Czy ten profil ma już wszystko, co daje zakup.
  bool get owned;

  /// Zapamiętuje, czy serwer przyznaje zakup temu profilowi.
  @protected
  void grant(bool granted);

  @override
  StoreState get state => owned ? StoreState.owned : super.state;

  /// Czeka na zapłatę albo na okno Google Play, także gdy gracz ma to już z innego zakupu.
  bool get inProgress => super.state == StoreState.busy || super.state == StoreState.pending;

  @override
  void onOffline({required bool forget}) {
    if (forget) grant(false);
  }

  /// Dokańcza zakupy, których sklep nie ma jeszcze za potwierdzone. Potwierdzony może należeć do innego profilu:
  /// przenosi go tylko „Restore purchases”.
  @override
  Future<void> onOwned(List<PurchaseDetails> owned) async {
    for (final p in owned) {
      if (p.pendingCompletePurchase) await claim(p, quiet: true);
    }
  }

  @override
  Future<void> onPaid(PurchaseDetails purchase) => claim(purchase);

  @override
  void onFailed() => show(idle, 'The purchase did not go through. If you already own it, tap Restore purchases.');

  /// Zgłasza zakup serwerowi. [quiet]: bez komunikatu o odmowie przy tym produkcie. `current` = false, gdy profil
  /// w tym czasie się zmienił.
  Future<({PurchaseError? error, bool current})> claim(PurchaseDetails purchase,
      {bool restore = false, bool quiet = false}) async {
    final answer = await send(
        (source) => source.claimPermanent(id, purchase.verificationData.serverVerificationData, restore: restore));
    // Konto zniknęło w trakcie: niepotwierdzony zakup dokończy następny start, już na nowym profilu.
    if (!answer.current) return answer;
    final error = answer.error;
    if (error == null) {
      dropCheck();
      grant(true);
      show(idle);
    } else if (error == PurchaseError.pending) {
      show(StoreState.pending);
    } else {
      show(idle, quiet ? null : refusal(error));
    }
    // in_use też znaczy, że serwer sprawdził zakup w Google; bez potwierdzenia Google zwróciłby pieniądze.
    if ((error == null || error == PurchaseError.inUse) && purchase.pendingCompletePurchase) {
      try {
        await billing!.complete(purchase);
      } catch (e) {
        debugPrint('Purchases: complete failed (${e.runtimeType})'); // ponowi następny start
      }
    }
    return answer;
  }

  static String refusal(PurchaseError error) => switch (error) {
        PurchaseError.refunded => 'This purchase was refunded.',
        PurchaseError.invalid => 'Google Play did not confirm this purchase.',
        PurchaseError.inUse => 'Another profile uses this purchase. Tap Restore purchases to move it here.',
        _ => 'We could not confirm the purchase yet. The game will try again the next time it starts.',
      };

  /// Po usunięciu konta: nowe konto nie ma zakupu, dopóki gracz go nie przywróci.
  void profileDeleted() {
    leaveProfile();
    dropCheck();
    grant(false);
    show(idle == StoreState.ready ? idle : super.state);
  }
}
