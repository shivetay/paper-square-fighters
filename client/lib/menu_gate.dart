// Pilnuje, żeby formularz zgody ani wymuszona aktualizacja nie wyskoczyły w trakcie meczu i nie nałożyły się na siebie:
// przepuszcza po jednym i dopiero, gdy na wierzchu jest menu.

import 'dart:async';

import 'package:flutter/widgets.dart';

class MenuGate extends NavigatorObserver {
  /// Ekrany i kartki nad menu; null = menu jeszcze nie ma.
  int? _above;
  bool _busy = false;
  Completer<void>? _waiting;

  bool get _open => _above == 0 && !_busy;

  /// Uruchamia [action] od razu, gdy nic nie zasłania menu, a inaczej po powrocie do niego.
  /// Następni czekają, aż [action] się skończy.
  Future<void> onMenu(Future<void> Function() action) async {
    while (!_open) {
      await (_waiting ??= Completer<void>()).future;
    }
    _busy = true;
    try {
      await action();
    } finally {
      _busy = false;
      _wake();
    }
  }

  void _wake() {
    if (!_open) return;
    _waiting?.complete();
    _waiting = null;
  }

  void _removed() {
    _above = _above! - 1;
    _wake();
  }

  /// Pierwsza trasa to samo menu.
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _above = previousRoute == null ? 0 : _above! + 1;
    _wake();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _removed();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _removed();
}

/// Wspólna dla całej aplikacji; podpina ją MaterialApp.
final menuGate = MenuGate();
