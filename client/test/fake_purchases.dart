// Atrapy zakupów (ADR 0033, ADR 0034, ADR 0036): serwer i Google Play.

import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:paper_square_fighters/net/purchases.dart';
import 'package:paper_square_fighters/purchases/billing.dart';

class FakePurchases implements PurchasesSource {
  FakePurchases({this.available = true, this.removeAds = false, this.fail = false});

  bool available;
  bool removeAds;
  bool fail;
  final packs = <String>{};
  int loads = 0;
  PurchaseError? refuse;

  /// Ustawione = odpowiedź na zgłoszenie czeka na test.
  Completer<void>? claiming;
  final claims = <String>[];

  @override
  Future<Purchases> load() async {
    loads++;
    if (fail) throw Exception('brak serwera');
    return Purchases(available: available, removeAds: removeAds, packs: {...packs});
  }

  @override
  Future<void> claimPermanent(String product, String token, {required bool restore}) async {
    claims.add(restore ? 'restore:$token' : token);
    await claiming?.future;
    if (fail) throw Exception('brak serwera');
    if (refuse != null) throw PurchaseRefused(refuse!);
    product == removeAdsProduct ? removeAds = true : packs.add(product);
  }

  @override
  Future<void> claimGroupPlaces(String token, String groupId) async {
    claims.add('$groupId:$token');
    await claiming?.future;
    if (fail) throw Exception('brak serwera');
    if (refuse != null) throw PurchaseRefused(refuse!);
  }
}

class FakeBilling implements Billing {
  final _updates = StreamController<List<PurchaseDetails>>.broadcast(sync: true);
  bool inStore = true;

  /// Zapytania o ceny: zbiór produktów z każdego.
  final asked = <Set<String>>[];
  int ownedCalls = 0;
  bool opens = true;
  bool fail = false;
  List<PurchaseDetails> onAccount = [];
  int calls = 0;
  int bought = 0;
  final completed = <String>[];
  final consumed = <String>[];
  bool consumes = true;
  @override
  String? lastOpened;

  void send(PurchaseDetails purchase) => _updates.add([purchase]);

  @override
  Stream<List<PurchaseDetails>> get updates {
    calls++;
    return _updates.stream;
  }

  @override
  Future<List<ProductDetails>> products(Set<String> ids) async {
    calls++;
    asked.add(ids);
    if (fail) throw Exception('sklep');
    if (!inStore) return [];
    return [
      for (final id in ids)
        ProductDetails(id: id, title: '', description: '', price: prices[id]!, rawPrice: 1, currencyCode: 'PLN'),
    ];
  }

  static const prices = {
    removeAdsProduct: '14,99 zł',
    groupPlacesProduct: '4,99 zł',
    emotesProduct: '2,99 zł',
    avatarsProduct: '6,99 zł',
    boardsProduct: '7,99 zł',
    pensProduct: '14,98 zł', // w Google Play tyle co „Bez reklam”; tu inna, żeby test je odróżnił
    themesProduct: '19,99 zł',
    'theme_chalkboard': '9,99 zł',
    'theme_wood': '9,99 zł',
    'theme_brick': '9,99 zł',
  };

  @override
  Future<List<PurchaseDetails>> owned() async {
    ownedCalls++;
    if (fail) throw Exception('sklep');
    return onAccount;
  }

  @override
  Future<bool> buy(ProductDetails product) async {
    bought++;
    lastOpened = product.id;
    return opens;
  }

  @override
  Future<void> complete(PurchaseDetails purchase) async =>
      completed.add(purchase.verificationData.serverVerificationData);

  /// Zużyty zakup znika z konta, jak w Google Play.
  @override
  Future<void> consume(PurchaseDetails purchase) async {
    if (!consumes) throw Exception('sklep');
    consumed.add(purchase.verificationData.serverVerificationData);
    onAccount = [for (final p in onAccount) if (p != purchase) p];
  }
}

/// [acknowledged]: Google ma już zakup za potwierdzony.
PurchaseDetails purchase(String token,
        {PurchaseStatus status = PurchaseStatus.purchased, bool acknowledged = false, String id = removeAdsProduct}) =>
    PurchaseDetails(
      productID: id,
      verificationData:
          PurchaseVerificationData(localVerificationData: '', serverVerificationData: token, source: 'google_play'),
      transactionDate: null,
      status: status,
    )..pendingCompletePurchase = !acknowledged;
