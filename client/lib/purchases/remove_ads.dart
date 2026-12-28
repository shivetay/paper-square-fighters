// Zakup „Bez reklam” (ADR 0033).

import '../ads/game_ads.dart';
import '../feedback/settings.dart';
import '../net/purchases.dart';
import 'permanent_item.dart';

class RemoveAds extends PermanentItem {
  RemoveAds({super.billing}) : super(removeAdsProduct);

  /// Bez serwera obowiązuje uprawnienie zapamiętane na telefonie.
  @override
  bool get owned => gameSettings.adsRemoved;

  @override
  void grant(bool granted) => gameAds.setRemoved(granted);

  @override
  void onServer(Purchases server) => grant(server.removeAds);
}
