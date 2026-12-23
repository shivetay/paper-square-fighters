// Tryb Combo: znacznik „×4” z mnożnikiem, który dostanie następny PERFECT gracza, i kartonik trwającego combo.

import 'package:flutter/material.dart';

import 'notebook.dart';
import 'painters.dart';

/// Opis mnożnika dla czytnika ekranu.
String comboLabel(int multiplier) => 'next PERFECT ×$multiplier';

/// Kartonik o stałym rozmiarze: przy dużym tekście napis się zmniejsza, zamiast wejść na przycisk albo awatar.
class ComboBadge extends StatelessWidget {
  const ComboBadge(this.multiplier, {super.key, required this.ink});

  final int multiplier;
  final Color ink;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 36,
        height: 30,
        child: CustomPaint(
          painter: InkBoxPainter(seed: 61, fill: paper, ink: ink, shadow: 0),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text('×$multiplier', style: hand(24, color: ink))),
          ),
        ),
      );
}

/// Kartonik „COMBO ×2 / next PERFECT ×4”: stoi na ekranie, dopóki trwa seria gracza.
class ComboCard extends StatelessWidget {
  const ComboCard({super.key, required this.multiplier, required this.next});

  /// Mnożnik ostatniego PERFECTA i mnożnik następnego.
  final int multiplier;
  final int next;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Combo ×$multiplier, ${comboLabel(next)}',
        excludeSemantics: true,
        child: CustomPaint(
          painter: const InkBoxPainter(seed: 67, fill: paper, ink: inkA, shadow: 2),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('COMBO ×$multiplier', style: hand(28, color: inkA)),
              Text(comboLabel(next), style: hand(17, color: pencil)),
            ]),
          ),
        ),
      );
}
