// Zakupy (ADR 0033, ADR 0034): uprawnienia z serwera i zgłaszanie zakupów z Google Play. Potwierdza je i zapisuje tylko serwer.
// Bez Fluttera, bo używa go też tool/profile_smoke.dart.

import 'account.dart';

/// Identyfikatory produktów w Google Play; te same co w server/src/purchases.ts i group_places.ts.
const removeAdsProduct = 'remove_ads';
const groupPlacesProduct = 'group_places_6';

class Purchases {
  const Purchases({required this.available, required this.removeAds});

  final bool available; // serwer może przyjąć zakup
  final bool removeAds;
}

/// Powód odmowy; te same wartości co PurchaseError w server/src/google_purchases.ts.
enum PurchaseError {
  unavailable('unavailable'),
  invalid('invalid'),
  pending('pending'), // gracz jeszcze nie zapłacił
  refunded('refunded'),
  inUse('in_use'), // zakup jest prawdziwy, ale korzysta z niego inny profil
  later('later'), // chwilowy błąd, trzeba ponowić
  // Tylko miejsca w grupie:
  notFound('not_found'), // grupy już nie ma albo gracz z niej wyszedł
  limit('limit'), // grupa nie zmieści kolejnego pakietu
  used('used'); // ten zakup dodał już miejsca, być może innej grupie

  const PurchaseError(this.wire);

  final String wire;
}

class PurchaseRefused implements Exception {
  const PurchaseRefused(this.error);

  final PurchaseError error;
}

/// Źródło uprawnień: Nakama albo atrapa w testach.
abstract interface class PurchasesSource {
  Future<Purchases> load();

  /// Zgłasza zakup „Bez reklam”. [restore]: gracz sam poprosił o przeniesienie go na ten profil.
  /// Rzuca [PurchaseRefused], gdy serwer odmówi.
  Future<void> claimRemoveAds(String token, {required bool restore});

  /// Zgłasza zakup 6 miejsc dla grupy [groupId], do której gracz należy. Rzuca [PurchaseRefused], gdy serwer odmówi.
  Future<void> claimGroupPlaces(String token, String groupId);
}

class NakamaPurchases implements PurchasesSource {
  NakamaPurchases(this._api);

  final NakamaApi _api;

  @override
  Future<Purchases> load() async {
    final b = await _api.rpc('get_purchases');
    return Purchases(available: b['available'] == true, removeAds: b['removeAds'] == true);
  }

  @override
  Future<void> claimRemoveAds(String token, {required bool restore}) =>
      _claim({'product': removeAdsProduct, 'token': token, 'restore': restore});

  @override
  Future<void> claimGroupPlaces(String token, String groupId) =>
      _claim({'product': groupPlacesProduct, 'token': token, 'groupId': groupId});

  Future<void> _claim(Map<String, dynamic> purchase) async {
    final res = await _api.rpc('claim_purchase', purchase);
    final error = res['error'];
    if (error == null) return;
    throw PurchaseRefused(PurchaseError.values.firstWhere((e) => e.wire == error, orElse: () => PurchaseError.later));
  }
}
