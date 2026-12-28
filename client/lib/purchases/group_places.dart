// Zakup 6 miejsc na stałe w grupie (ADR 0034): kupowanie, dodawanie do grupy i dokańczanie zerwanych zakupów.
// Miejsca daje tylko serwer. Zakup zużywamy w Google Play dopiero po jego zgodzie, a bez zużycia nie da się kupić
// następnego pakietu. Zakup, którego nie przyjęła żadna grupa, zostaje do użycia; po 3 dniach Google zwraca pieniądze.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../feedback/settings.dart';
import '../net/purchases.dart';
import 'store_item.dart';

class GroupPlacesPack extends StoreItem {
  GroupPlacesPack({super.billing}) : super(groupPlacesProduct);

  /// Zapłacony zakup, który czeka na grupę ([StoreState.owned]).
  PurchaseDetails? _unused;
  bool _claiming = false;
  int _added = 0;

  /// Ile razy serwer dodał miejsca; po zmianie ekran grupy pobiera nowy limit.
  int get added => _added;

  /// Przy starcie sięga po sklep tylko wtedy, gdy zakup dla konkretnej grupy mógł się zerwać.
  void start(PurchasesSource Function() source) {
    useSource(source);
    if (gameSettings.placesGroup != null) unawaited(refresh());
  }

  /// Dokańcza zakup dla zapamiętanej grupy. Zakup bez niej (np. z drugiego telefonu) czeka na decyzję gracza.
  Future<void> refresh() async {
    if (_claiming || state == StoreState.busy) return;
    await StoreItem.check([this]);
  }

  @override
  Future<void> onOwned(List<PurchaseDetails> owned) async {
    if (owned.isEmpty) return gameSettings.setPlacesGroup(null); // okno zakupu niczego nie zostawiło
    await onPaid(owned.first);
  }

  /// Otwiera okno zakupu dla grupy [groupId]. Grupę zapisujemy wcześniej, bo aplikacja może w tym czasie zniknąć.
  Future<void> buyFor(String groupId) async {
    if (state != StoreState.ready) return;
    dropCheck();
    await gameSettings.setPlacesGroup(groupId);
    await buy();
  }

  /// Dodaje grupie [groupId] miejsca z zakupu, który czeka na użycie.
  Future<void> useFor(String groupId) async {
    final purchase = _unused;
    if (state != StoreState.owned || purchase == null) return;
    await gameSettings.setPlacesGroup(groupId);
    await onPaid(purchase);
  }

  @override
  Future<void> onPaid(PurchaseDetails purchase) async {
    final groupId = gameSettings.placesGroup;
    if (groupId == null) return _keep(purchase);
    if (_claiming) return;
    _claiming = true;
    show(StoreState.busy);
    try {
      await _claim(purchase, groupId);
    } finally {
      _claiming = false;
    }
  }

  Future<void> _claim(PurchaseDetails purchase, String groupId) async {
    final (:error, :current) = await send(
        (source) => source.claimGroupPlaces(purchase.verificationData.serverVerificationData, groupId));
    // Inny profil: zakup zostaje na koncie Google Play i czeka na jego decyzję.
    if (!current) return _keep(purchase);
    dropCheck();
    switch (error) {
      case null || PurchaseError.used: // used: miejsca już są w grupie, a zużycie zakupu wtedy się nie udało
        final consumed = await _consume(purchase);
        _unused = null;
        if (error == null) _added++;
        show(idle, error == null ? null : 'This purchase already added its places. You can buy more now.');
        // Bez zużycia zostaje grupa: następne sprawdzenie zgłosi ten sam zakup i spróbuje znowu.
        if (consumed) await gameSettings.setPlacesGroup(null);
      case PurchaseError.pending:
        show(StoreState.pending);
      case PurchaseError.notFound || PurchaseError.limit:
        await gameSettings.setPlacesGroup(null);
        _keep(
            purchase,
            error == PurchaseError.limit
                ? 'That group has no room for 6 more places.'
                : 'You are not in that group any more, or it was deleted.');
      case PurchaseError.refunded || PurchaseError.invalid:
        await gameSettings.setPlacesGroup(null);
        _unused = null;
        show(
            idle,
            error == PurchaseError.refunded
                ? 'This purchase was refunded.'
                : 'Google Play did not confirm this purchase. You can buy more after Google refunds it, within 3 days.');
      default:
        _keep(purchase, 'We could not confirm the purchase yet. Try again in a moment.');
    }
  }

  Future<bool> _consume(PurchaseDetails purchase) async {
    try {
      await billing!.consume(purchase);
      return true;
    } catch (e) {
      debugPrint('Purchases: consume failed (${e.runtimeType})');
      return false;
    }
  }

  void _keep(PurchaseDetails purchase, [String? message]) {
    _unused = purchase;
    show(StoreState.owned, message);
  }

  @override
  void onCanceled() {
    unawaited(gameSettings.setPlacesGroup(null));
    super.onCanceled();
  }

  /// Sklep mógł odmówić, bo poprzedni zakup nie jest zużyty: sprawdzamy, czy jest co dokończyć.
  @override
  void onFailed() {
    show(idle);
    unawaited(refresh().then((_) {
      if (state == StoreState.ready && message == null) show(idle, 'The purchase did not go through. Try again.');
    }));
  }

  /// Po usunięciu konta albo przejściu na inne: nowy profil sam decyduje, do której grupy trafi nieużyty zakup.
  void profileChanged() {
    leaveProfile();
    unawaited(gameSettings.setPlacesGroup(null));
  }
}

/// Zakup całej aplikacji; testy podstawiają świeży obiekt.
GroupPlacesPack groupPlacesPack = GroupPlacesPack();
