// Wspólna część produktów z Google Play: sprawdzenie serwera i sklepu, okno zakupu, stan i komunikat dla gracza.
// Co zakup daje i kiedy uznać go w sklepie, decyduje konkretny produkt (permanent_item.dart, group_places.dart).

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../net/purchases.dart';
import 'billing.dart';

enum StoreState {
  checking,
  comingSoon, // serwer bez kluczy, brak produktu w sklepie albo nie Android
  offline,
  ready, // można kupić za [StoreItem.price]
  busy, // okno Google Play albo potwierdzanie na serwerze
  pending, // gracz wybrał płatność, która jeszcze nie doszła
  owned, // zakup na stałe: działa; miejsca w grupie: zapłacone, ale jeszcze nie dodane do grupy
}

abstract class StoreItem extends ChangeNotifier {
  /// [billing]: null = na tej platformie nie ma zakupów. Prawdziwy sklep rusza dopiero, gdy serwer przyjmuje zakupy.
  StoreItem(this.id, {Billing? billing}) : billing = billing ?? PlayBilling.instance;

  /// Identyfikator produktu w Google Play.
  final String id;

  @protected
  final Billing? billing;
  PurchasesSource Function()? _source;
  StreamSubscription<List<PurchaseDetails>>? _updates;
  ProductDetails? _product;
  StoreState _state = StoreState.checking;
  String? _message;

  /// Numer sprawdzenia i profilu: spóźniona odpowiedź nie nadpisuje nowszego stanu ani nie trafia do innego profilu.
  int _check = 0;
  int _profile = 0;

  StoreState get state => _state;

  /// Otwarte okno Google Play albo potwierdzanie na serwerze, także gdy gracz ma już ten produkt.
  bool get busy => _state == StoreState.busy;

  /// Cena z Google Play, w walucie gracza.
  String get price => _product?.price ?? '';

  /// Co poszło nie tak albo co gracz ma zrobić; null = nic.
  String? get message => _message;

  @protected
  StoreState get idle => _product == null ? StoreState.comingSoon : StoreState.ready;

  /// Sklep ma ten produkt i przyjmuje zakupy, także gdy akurat trwa inny zakup albo nie ma sieci.
  bool get onSale => _product != null && _state != StoreState.comingSoon;

  /// [source] daje źródło dla bieżącego adresu serwera.
  void useSource(PurchasesSource Function() source) => _source = source;

  /// Odpowiedź serwera przy sprawdzeniu.
  @protected
  void onServer(Purchases server) {}

  /// Serwer nie odpowiedział. [forget]: nie wolno polegać na tym, co pamięta telefon, bo profil jest inny.
  @protected
  void onOffline({required bool forget}) {}

  /// Zakupy tego produktu z konta Google Play.
  @protected
  Future<void> onOwned(List<PurchaseDetails> owned);

  /// Pyta serwer i sklep raz o wszystkie produkty [items]; mają to samo źródło i ten sam sklep.
  static Future<void> check(List<StoreItem> items, {bool forgetOffline = false}) async {
    final StoreItem(_source: source, billing: play) = items.first;
    if (source == null) return;
    final asked = [for (final i in items) (i, ++i._check)];
    List<StoreItem> current() => [for (final (i, check) in asked) if (check == i._check) i];
    final Purchases server;
    try {
      server = await source().load();
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      for (final i in current()) {
        i
          ..onOffline(forget: forgetOffline)
          ..show(StoreState.offline);
      }
      return;
    }
    for (final i in current()) {
      i.onServer(server);
      if (play == null || !server.available) i.show(StoreState.comingSoon);
    }
    if (play == null || !server.available) return;
    try {
      for (final i in items) {
        i._updates ??= play.updates.listen(i._onUpdates);
      }
      final products = {for (final p in await play.products({for (final i in items) i.id})) p.id: p};
      final owned = await play.owned();
      final answered = current();
      for (final i in answered) {
        i._product = products[i.id];
        i.show(i.idle);
      }
      for (final i in answered) {
        await i.onOwned([for (final p in owned) if (p.productID == i.id) p]);
      }
    } catch (e) {
      debugPrint('Purchases: check failed (${e.runtimeType})');
      for (final i in current()) {
        i.show(StoreState.offline);
      }
    }
  }

  /// Odpowiedź na wcześniejsze pytanie mogła jeszcze nie widzieć nowego stanu, więc już się nie liczy.
  @protected
  void dropCheck() => _check++;

  /// Otwiera okno zakupu; wynik przychodzi do [onPaid], [onPending], [onCanceled] albo [onFailed].
  Future<void> buy() async {
    final product = _product;
    if (state != StoreState.ready || product == null) return;
    show(StoreState.busy);
    var opened = false;
    try {
      opened = await billing!.buy(product);
    } catch (e) {
      debugPrint('Purchases: buy failed (${e.runtimeType})');
    }
    if (!opened) onFailed();
  }

  void _onUpdates(List<PurchaseDetails> updates) {
    for (final p in updates) {
      if (!_isMine(p)) continue;
      switch (p.status) {
        case PurchaseStatus.pending:
          show(StoreState.pending);
        case PurchaseStatus.canceled:
          onCanceled();
        case PurchaseStatus.purchased when p.productID == id:
          show(StoreState.busy);
          unawaited(onPaid(p));
        default:
          onFailed();
      }
    }
  }

  /// Wszystkie produkty mają jeden strumień, a anulowanie i błąd przychodzą bez produktu: dotyczą ostatniego okna.
  /// Gdy gra nie otworzyła jeszcze żadnego, obsługuje je „Bez reklam”.
  bool _isMine(PurchaseDetails p) => (p.productID.isEmpty ? billing!.lastOpened ?? removeAdsProduct : p.productID) == id;

  @protected
  Future<void> onPaid(PurchaseDetails purchase);
  @protected
  void onCanceled() => show(idle);
  @protected
  void onFailed();

  /// Zgłasza zakup serwerowi. `current` = false, gdy profil w tym czasie się zmienił i odpowiedź już go nie dotyczy.
  @protected
  Future<({PurchaseError? error, bool current})> send(Future<void> Function(PurchasesSource source) claim) async {
    final profile = _profile;
    PurchaseError? error;
    try {
      await claim(_source!());
    } on PurchaseRefused catch (e) {
      error = e.error;
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      error = PurchaseError.later;
    }
    return (error: error, current: profile == _profile);
  }

  /// Zgłoszenia w toku należą do poprzedniego profilu.
  void leaveProfile() => _profile++;

  @protected
  void show(StoreState state, [String? message]) {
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
