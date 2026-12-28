// Linijka stanu zakupu, wspólna dla „Remove ads” i miejsc w grupie.

import 'package:flutter/material.dart';

import '../purchases/store_item.dart';
import 'notebook.dart';
import 'palette.dart';

class StoreLine extends StatelessWidget {
  const StoreLine(this.text, {super.key});

  final String text;

  /// Stany, w których gracz tylko czeka, brzmią tak samo dla każdego produktu; null = opisuje je produkt.
  static String? waiting(StoreState state) => switch (state) {
        StoreState.checking => 'Checking…',
        StoreState.comingSoon => 'Coming soon',
        StoreState.offline => 'No connection. Try again in a moment.',
        StoreState.busy => 'Waiting for Google Play…',
        _ => null,
      };

  @override
  Widget build(BuildContext context) =>
      Semantics(liveRegion: true, child: Text(text, style: hand(20, color: context.palette.inkB)));
}
