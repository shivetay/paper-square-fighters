// Zakupy na stałe w sklepie: „Bez reklam” (ADR 0033) i pakiety stylistyczne (ADR 0036). Jedno sprawdzenie serwera
// i Google Play oraz jedno „Restore purchases” dla wszystkich.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../net/cosmetics.dart';
import '../net/purchases.dart';
import 'billing.dart';
import 'permanent_item.dart';
import 'remove_ads.dart';
import 'store_item.dart';
import 'style_pack.dart';

class ShopPurchases extends ChangeNotifier {
  /// [billing]: jak w [StoreItem].
  ShopPurchases({Billing? billing})
      : _billing = billing ?? PlayBilling.instance,
        removeAds = RemoveAds(billing: billing),
        packs = {
          for (final MapEntry(key: id, value: contents) in StylePack.packContents.entries)
            id: StylePack(id, contents, billing: billing),
        } {
    for (final i in _items) {
      i.addListener(notifyListeners);
    }
  }

  final Billing? _billing;
  final RemoveAds removeAds;

  /// Pakiety po identyfikatorze produktu.
  final Map<String, StylePack> packs;

  late final List<PermanentItem> _items = [removeAds, ...packs.values];
  bool _restoring = false;
  String? _message;

  /// Numer profilu: spóźnione przywracanie nie pisze komunikatu przy nowym profilu.
  int _profile = 0;

  StylePack get avatars => packs[avatarsProduct]!;
  StylePack get emotes => packs[emotesProduct]!;
  StylePack get boards => packs[boardsProduct]!;
  StylePack get pens => packs[pensProduct]!;
  StylePack get themeSet => packs[themesProduct]!;
  StylePack theme(GameTheme theme) => packs[themeProduct(theme.name)]!;

  Iterable<StylePack> get _themes => StylePack.paidThemes.map(theme);

  /// Zestaw motywów proponujemy tylko temu, kto nie ma i nie kupuje żadnego z nich, żeby nie płacił dwa razy (ADR 0036).
  /// Zaczęty, kupiony albo odrzucony zakup zestawu widać dalej.
  bool get showThemeSet =>
      themeSet.owned || themeSet.inProgress || themeSet.message != null || !_themes.any((t) => t.owned || t.inProgress);

  /// Czy jest co przywracać i dokąd.
  bool get canRestore => _items.any((i) => i.onSale) && !_items.every((i) => i.owned);

  bool get restoring => _restoring;

  /// Wynik przywracania; null = nic do powiedzenia.
  String? get message => _message;

  /// Pierwsze sprawdzenie. [source] daje źródło dla bieżącego adresu serwera.
  void start(PurchasesSource Function() source) {
    for (final i in _items) {
      i.useSource(source);
    }
    unawaited(refresh());
  }

  /// Pyta serwer o uprawnienia i dokańcza zerwane zakupy.
  Future<void> refresh() {
    _message = null;
    return StoreItem.check(_items);
  }

  /// Otwiera okno zakupu, o ile nie trwa inny zakup: anulowanie przychodzi bez produktu i dotyczy ostatniego okna.
  Future<void> buy(PermanentItem item) async {
    if (_restoring || _items.any((i) => i.busy)) return;
    _message = null;
    await item.buy();
  }

  /// Przenosi na ten profil wszystkie zakupy z konta Google Play gracza.
  Future<void> restore() async {
    if (!canRestore || _restoring || _items.any((i) => i.busy)) return;
    final profile = _profile;
    _show(restoring: true);
    String? result;
    try {
      final owned = await _billing!.owned();
      final errors = <PurchaseError?>[];
      for (final i in _items) {
        for (final p in owned) {
          if (p.productID != i.id || profile != _profile) continue;
          final (:error, :current) = await i.claim(p, restore: true, quiet: true);
          if (current) errors.add(error);
        }
      }
      result = _summary(errors);
    } catch (e) {
      debugPrint('Purchases: restore failed (${e.runtimeType})');
      result = _restoreFailed;
    }
    _show(restoring: false, message: profile == _profile ? result : null);
  }

  static const _restoreFailed = 'Could not restore purchases. Try again in a moment.';

  static String _summary(List<PurchaseError?> errors) {
    if (errors.isEmpty) return 'No purchase found on this Google Play account.';
    final failed = errors.nonNulls.toSet();
    if (failed.isEmpty) return 'Purchases restored.';
    if (errors.contains(null)) return 'Some purchases could not be restored. Try again in a moment.';
    return switch (failed.first) {
      PurchaseError.pending => 'Google Play is still waiting for the payment.',
      PurchaseError.refunded || PurchaseError.invalid when failed.length == 1 => PermanentItem.refusal(failed.first),
      _ => _restoreFailed,
    };
  }

  void _show({required bool restoring, String? message}) {
    _restoring = restoring;
    _message = message;
    notifyListeners();
  }

  /// Po usunięciu konta: nowe konto nie ma zakupów, dopóki gracz ich nie przywróci.
  void profileDeleted() {
    _profile++;
    _message = null;
    for (final i in _items) {
      i.profileDeleted();
    }
  }

  /// Po przejściu na inny profil obowiązują jego uprawnienia, także gdy serwer akurat nie odpowiada.
  Future<void> profileSwitched() {
    _profile++;
    _message = null;
    for (final i in _items) {
      i.leaveProfile();
    }
    return StoreItem.check(_items, forgetOffline: true);
  }
}

/// Zakupy całej aplikacji; testy podstawiają świeży obiekt.
ShopPurchases shopPurchases = ShopPurchases();
