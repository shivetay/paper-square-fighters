// Pilnuje, żeby formularz zgody nie wyskoczył w trakcie meczu: przepuszcza dopiero, gdy na wierzchu jest menu.

import 'dart:async';

import 'package:flutter/widgets.dart';

class MenuGate extends NavigatorObserver {
  /// Ekrany i kartki nad menu.
  int _above = 0;
  Completer<void>? _waiting;

  /// Kończy się od razu, gdy nic nie zasłania menu, a inaczej po powrocie do niego.
  Future<void> menuOnTop() => _above == 0 ? Future.value() : (_waiting ??= Completer<void>()).future;

  void _removed() {
    if (--_above > 0) return;
    _waiting?.complete();
    _waiting = null;
  }

  /// Pierwsza trasa to samo menu.
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) _above++;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _removed();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _removed();
}
