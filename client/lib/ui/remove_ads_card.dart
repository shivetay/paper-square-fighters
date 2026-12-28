// Pozycja „Remove ads” w sklepie (ADR 0033).

import 'package:flutter/material.dart';

import '../purchases/remove_ads.dart';
import 'notebook.dart';
import 'palette.dart';

class RemoveAdsCard extends StatelessWidget {
  const RemoveAdsCard({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: removeAds,
        builder: (context, _) {
          final palette = context.palette;
          final message = removeAds.message;
          return CustomPaint(
            painter: InkBoxPainter(seed: 53, fill: palette.paper, ink: palette.inkA, palette: palette, card: true),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(header: true, child: Text('Remove ads', style: bigHand(palette, 28, color: palette.inkA))),
                  const SizedBox(height: 4),
                  Text('No more banners. You pay once.', style: hand(20, color: palette.pencil)),
                  const SizedBox(height: 8),
                  ..._status(palette),
                  if (message != null) ...[
                    const SizedBox(height: 6),
                    Semantics(liveRegion: true, child: Text(message, style: hand(20, color: palette.inkB))),
                  ],
                ],
              ),
            ),
          );
        },
      );

  List<Widget> _status(GamePalette palette) {
    Widget line(String text) => Semantics(liveRegion: true, child: Text(text, style: hand(20, color: palette.inkB)));
    return switch (removeAds.state) {
      RemoveAdsState.checking => [line('Checking…')],
      RemoveAdsState.comingSoon => [line('Coming soon')],
      RemoveAdsState.offline => [line('No connection. Try again in a moment.')],
      RemoveAdsState.busy => [line('Waiting for Google Play…')],
      RemoveAdsState.pending => [line('Payment pending. Ads will go away when Google Play confirms it.')],
      RemoveAdsState.owned => [line('Owned. Thank you!')],
      RemoveAdsState.ready => [
          InkButton(label: 'Buy · ${removeAds.price}', width: 200, seed: 59, onPressed: removeAds.buy),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: removeAds.restore,
            child: Text('Restore purchases', style: hand(20, color: palette.inkA)),
          ),
        ],
    };
  }
}
