// Tryb Combo: znacznik „×4” z mnożnikiem, który dostanie następny PERFECT gracza.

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
