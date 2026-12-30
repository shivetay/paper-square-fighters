// Linki do pokoju wyzwania (ADR 0029), odebrane przez samego Fluttera: przy starcie aplikacji i w trakcie jej działania.

import 'package:flutter/widgets.dart';

import 'net/rooms.dart';

/// Trzyma kod z ostatniego linku, dopóki menu nie otworzy pokoju. Link w trakcie meczu czeka na jego koniec.
class RoomLinks extends ChangeNotifier with WidgetsBindingObserver {
  String? _pending;

  String? get pending => _pending;

  /// Przed `runApp`, żeby link trafił tutaj, zanim aplikacja potraktuje go jak nazwę ekranu.
  void start() {
    final binding = WidgetsBinding.instance..addObserver(this);
    final link = Uri.tryParse(binding.platformDispatcher.defaultRouteName);
    if (link != null) open(link);
  }

  /// Adres, który nie jest linkiem do pokoju, niczego nie zmienia.
  void open(Uri link) {
    final code = roomCodeFromLink(link);
    if (code == null) return;
    _pending = code;
    notifyListeners();
  }

  String? take() {
    final code = _pending;
    _pending = null;
    return code;
  }

  /// Mecz nad innym ekranem się skończył: czekający link może się otworzyć.
  void remind() {
    if (_pending != null) notifyListeners();
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    open(routeInformation.uri);
    return true; // także zły link: gra nie ma ekranów pod adresami
  }
}

/// Wspólne dla całej aplikacji.
final roomLinks = RoomLinks();
