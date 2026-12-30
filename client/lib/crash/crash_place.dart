// Gdzie jest gracz, gdy gra się psuje: ekran i tryb do raportu awarii (ADR 0027). Tylko nazwy z zamkniętych list.

import 'package:flutter/widgets.dart';

import '../net/nakama_service.dart' show GameMode;

enum CrashScreen { menu, training, online, room, tournament, groups, group, ranking, hallOfFame, profile, shop, themePreview, settings }

/// Ustawienia trasy, które mówią, jaki to ekran. Bez nazwy trasy, bo w przeglądarce zmieniałaby adres strony.
class CrashPlace extends RouteSettings {
  const CrashPlace(this.screen, [this.mode]);

  final CrashScreen screen;

  /// Tryb trwającego meczu; null = ekran bez meczu.
  final GameMode? mode;

  bool get inMatch => screen == CrashScreen.training || screen == CrashScreen.online;
}

/// Pilnuje, który ekran jest na wierzchu. Kartki i okna bez [CrashPlace] należą do ekranu pod nimi.
class CrashPlaceObserver extends NavigatorObserver with ChangeNotifier {
  static const _menu = CrashPlace(CrashScreen.menu);

  final _routes = <Route<dynamic>>[];

  CrashPlace get _place => _routes.isEmpty ? _menu : _routes.last.settings as CrashPlace;
  String get screen => _place.screen.name;
  String get mode => _place.mode?.name ?? 'none';

  void _change(Route<dynamic>? gone, Route<dynamic>? shown) {
    final at = gone == null ? -1 : _routes.indexOf(gone);
    if (at >= 0) _routes.removeAt(at);
    if (shown?.settings is CrashPlace) _routes.insert(at >= 0 ? at : _routes.length, shown!);
    notifyListeners();
  }

  /// Pierwsza trasa to menu.
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null) _routes.clear();
    _change(null, route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _change(route, null);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _change(route, null);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _change(oldRoute, newRoute);
}

/// Wspólny dla całej aplikacji; podpina go MaterialApp.
final crashPlace = CrashPlaceObserver();
