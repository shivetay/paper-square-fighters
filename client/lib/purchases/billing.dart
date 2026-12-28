// Google Play Billing za wąskim interfejsem: tylko to, czego potrzebują zakupy w grze.

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart' show BillingResponse;
import 'package:in_app_purchase_android/in_app_purchase_android.dart' show InAppPurchaseAndroidPlatformAddition;

abstract interface class Billing {
  /// Zakupy zrobione w trakcie działania aplikacji, także anulowane i nieudane. Bez wyników [owned].
  Stream<List<PurchaseDetails>> get updates;

  /// Produkt z ceną z Google Play; null = sklep go nie ma albo nie działa.
  Future<ProductDetails?> product(String id);

  /// Zakupy na koncie Google Play tego telefonu, także te czekające na zapłatę.
  Future<List<PurchaseDetails>> owned();

  /// Otwiera okno zakupu; wynik przychodzi w [updates]. false = okno się nie otworzyło.
  Future<bool> buy(ProductDetails product);

  /// Produkt, którego okno zakupu było otwarte ostatnio; null = żadnego od startu aplikacji.
  String? get lastOpened;

  /// Potwierdza zakup w sklepie. Niepotwierdzony w 3 dni Google zwraca sam.
  Future<void> complete(PurchaseDetails purchase);

  /// Zużywa zakup (i go potwierdza), żeby dało się kupić ten sam produkt jeszcze raz.
  Future<void> consume(PurchaseDetails purchase);
}

/// Prawdziwy sklep. Pierwsze użycie łączy z Google Play, więc nie sięgaj po niego, gdy zakupy są wyłączone.
class PlayBilling implements Billing {
  PlayBilling._();

  /// Jeden dla wszystkich produktów, bo pamięta ostatnie okno; null = na tej platformie nie ma zakupów.
  static PlayBilling? get instance =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android ? _instance ??= PlayBilling._() : null;
  static PlayBilling? _instance;

  @override
  String? lastOpened;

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
  Future<bool> buy(ProductDetails product) {
    lastOpened = product.id;
    // Na Androidzie to samo okno dla każdego produktu; zużywa dopiero [consume], po zgodzie serwera.
    return _play.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: product));
  }

  @override
  Future<void> complete(PurchaseDetails purchase) => _play.completePurchase(purchase);

  @override
  Future<void> consume(PurchaseDetails purchase) async {
    final play = _play.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>();
    final result = await play.consumePurchase(purchase);
    if (result.responseCode != BillingResponse.ok) throw Exception('consume: ${result.responseCode.name}');
  }
}
