// Wspólna część produktów z Google Play: sprawdzenie serwera i sklepu, okno zakupu, stan i komunikat dla gracza.
// Co zakup daje i kiedy uznać go w sklepie, decyduje konkretny produkt (remove_ads.dart, group_places.dart).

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
  owned, // „Bez reklam”: działa; miejsca w grupie: zapłacone, ale jeszcze nie dodane do grupy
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

  /// Cena z Google Play, w walucie gracza.
  String get price => _product?.price ?? '';

  /// Co poszło nie tak albo co gracz ma zrobić; null = nic.
  String? get message => _message;

  @protected
  StoreState get idle => _product == null ? StoreState.comingSoon : StoreState.ready;

  /// Pierwsze sprawdzenie. [source] daje źródło dla bieżącego adresu serwera.
  void start(PurchasesSource Function() source) {
    useSource(source);
    unawaited(refresh());
  }

  @protected
  void useSource(PurchasesSource Function() source) => _source = source;

  Future<void> refresh();

  /// Pyta serwer i sklep. [onServer] dostaje odpowiedź serwera, a [onOwned] zakupy tego produktu z konta Google Play.
  @protected
  Future<void> check(
      {void Function(Purchases server)? onServer,
      VoidCallback? onOffline,
      required Future<void> Function(List<PurchaseDetails> owned) onOwned}) async {
    final source = _source;
    if (source == null) return;
    final check = ++_check;
    final Purchases server;
    try {
      server = await source().load();
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      if (check != _check) return;
      onOffline?.call();
      show(StoreState.offline);
      return;
    }
    if (check != _check) return;
    onServer?.call(server);
    final play = billing;
    if (play == null || !server.available) return show(StoreState.comingSoon);
    try {
      _updates ??= play.updates.listen(_onUpdates);
      final product = await play.product(id);
      final owned = await play.owned();
      if (check != _check) return;
      _product = product;
      show(idle);
      await onOwned([for (final p in owned) if (p.productID == id) p]);
    } catch (e) {
      debugPrint('Purchases: check failed (${e.runtimeType})');
      if (check == _check) show(StoreState.offline);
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
  @protected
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
