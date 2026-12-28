// Oferta zakupu na stałe w sklepie (ADR 0033, ADR 0036).

import 'package:flutter/material.dart';

import '../purchases/permanent_item.dart';
import '../purchases/shop_purchases.dart';
import '../purchases/store_item.dart';
import 'notebook.dart';
import 'palette.dart';
import 'store_line.dart';

/// Ramka z nazwą i opisem zakupu. Odświeża ją ekran, który słucha [shopPurchases].
class StoreCard extends StatelessWidget {
  const StoreCard({
    super.key,
    required this.item,
    required this.title,
    required this.description,
    required this.pending,
    required this.seed,
  });

  final PermanentItem item;
  final String title;
  final String description;

  /// Co się stanie, gdy płatność dojdzie.
  final String pending;
  final int seed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return CustomPaint(
      painter: InkBoxPainter(seed: seed, fill: palette.paper, ink: palette.inkA, palette: palette, card: true),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(header: true, child: Text(title, style: bigHand(palette, 28, color: palette.inkA))),
            const SizedBox(height: 4),
            Text(description, style: hand(20, color: palette.pencil)),
            const SizedBox(height: 8),
            StoreStatus(item: item, pending: pending, seed: seed + 6),
          ],
        ),
      ),
    );
  }
}

/// Przycisk kupowania z ceną z Google Play albo stan zakupu, pod nim powód niepowodzenia.
class StoreStatus extends StatelessWidget {
  const StoreStatus({super.key, required this.item, required this.pending, required this.seed});

  final PermanentItem item;
  final String pending;
  final int seed;

  @override
  Widget build(BuildContext context) {
    final state = item.state;
    final message = item.message;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        switch (state) {
          StoreState.pending => StoreLine('Payment pending. $pending'),
          StoreState.owned => const StoreLine('Owned. Thank you!'),
          StoreState.ready => InkButton(
              label: 'Buy · ${item.price}', width: 200, seed: seed, onPressed: () => shopPurchases.buy(item)),
          _ => StoreLine(StoreLine.waiting(state)!),
        },
        if (message != null) ...[
          const SizedBox(height: 6),
          StoreLine(message),
        ],
      ],
    );
  }
}

/// Jedno przywracanie dla wszystkich zakupów na stałe.
class RestorePurchases extends StatelessWidget {
  const RestorePurchases({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: shopPurchases,
        builder: (context, _) {
          final message = shopPurchases.message;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (shopPurchases.restoring)
                StoreLine(StoreLine.waiting(StoreState.busy)!)
              else if (shopPurchases.canRestore)
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: shopPurchases.restore,
                  child: Text('Restore purchases', style: hand(20, color: context.palette.inkA)),
                ),
              if (message != null) StoreLine(message),
            ],
          );
        },
      );
}
