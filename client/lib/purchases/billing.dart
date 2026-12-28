// Google Play Billing za wąskim interfejsem: tylko to, czego potrzebuje „Bez reklam”.

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

abstract interface class Billing {
  /// Zakupy zrobione w trakcie działania aplikacji, także anulowane i nieudane. Bez wyników [owned].
  Stream<List<PurchaseDetails>> get updates;

  /// Produkt z ceną z Google Play; null = sklep go nie ma albo nie działa.
  Future<ProductDetails?> product(String id);

  /// Zakupy na koncie Google Play tego telefonu, także te czekające na zapłatę.
  Future<List<PurchaseDetails>> owned();

  /// Otwiera okno zakupu; wynik przychodzi w [updates]. false = okno się nie otworzyło.
  Future<bool> buy(ProductDetails product);

  /// Potwierdza zakup w sklepie. Niepotwierdzony w 3 dni Google zwraca sam.
  Future<void> complete(PurchaseDetails purchase);
}

/// Prawdziwy sklep. Pierwsze użycie łączy z Google Play, więc nie sięgaj po niego, gdy zakupy są wyłączone.
class PlayBilling implements Billing {
  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  InAppPurchase get _play => InAppPurchase.instance;

  /// Wtyczka oddaje [owned] tym samym strumieniem, zawsze ze statusem restored (także pustą listę).
  static bool _isOwnedAnswer(List<PurchaseDetails> list) => list.every((p) => p.status == PurchaseStatus.restored);

  @override
  Stream<List<PurchaseDetails>> get updates => _play.purchaseStream.where((list) => !_isOwnedAnswer(list));

  @override
  Future<ProductDetails?> product(String id) async {
    if (!await _play.isAvailable()) return null;
    return (await _play.queryProductDetails({id})).productDetails.firstOrNull;
  }

  @override
  Future<List<PurchaseDetails>> owned() async {
    final answer = _play.purchaseStream.firstWhere(_isOwnedAnswer);
    await _play.restorePurchases();
    return answer;
  }

  /// Bez applicationUserName: Google nie dostaje identyfikatora gracza.
  @override
  Future<bool> buy(ProductDetails product) => _play.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: product));

  @override
  Future<void> complete(PurchaseDetails purchase) => _play.completePurchase(purchase);
}
