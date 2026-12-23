// Tryb Combo: znacznik „×4” z mnożnikiem, który dostanie następny PERFECT gracza, i kartonik trwającego combo.

import 'dart:math';

import 'package:flutter/material.dart';

import 'notebook.dart';
import 'palette.dart';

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
          painter: InkBoxPainter(seed: 61, fill: context.palette.paper, ink: ink, palette: context.palette, shadow: 0, card: true),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text('×$multiplier', style: hand(24, color: ink))),
          ),
        ),
      );
}

/// Wygląd kartonika dla mnożnika: im większe combo, tym cieplejszy kolor i mocniejszy ruch.
/// Bez czerwieni, bo to kolor rywala.
({Color ink, Color fill, double pop, double sway, int beatMs}) comboLook(int multiplier, GamePalette p) =>
    switch (multiplier) {
      >= 8 => (ink: p.combo8.ink, fill: p.combo8.fill, pop: 0.5, sway: 0.06, beatMs: 420),
      >= 4 => (ink: p.combo4.ink, fill: p.combo4.fill, pop: 0.35, sway: 0.035, beatMs: 600),
      _ => (ink: p.inkA, fill: p.paper, pop: 0.2, sway: 0.015, beatMs: 850),
    };

/// Kartonik „COMBO ×2 / next PERFECT ×4”: stoi na ekranie, dopóki trwa seria gracza.
/// Wskakuje przy każdym nowym mnożniku, a potem pulsuje i się kołysze. Przy wyłączonych animacjach
/// w systemie zmienia się tylko kolor.
class ComboCard extends StatefulWidget {
  const ComboCard({super.key, required this.multiplier, required this.next});

  /// Mnożnik ostatniego PERFECTA i mnożnik następnego.
  final int multiplier;
  final int next;

  @override
  State<ComboCard> createState() => _ComboCardState();
}

class _ComboCardState extends State<ComboCard> with TickerProviderStateMixin {
  late final _pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  late final _beat = AnimationController(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animate();
  }

  @override
  void didUpdateWidget(ComboCard old) {
    super.didUpdateWidget(old);
    if (old.multiplier != widget.multiplier) _animate();
  }

  void _animate() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pop.value = 1;
      _beat
        ..stop()
        ..value = 0;
      return;
    }
    _pop.forward(from: 0);
    _beat.repeat(period: Duration(milliseconds: comboLook(widget.multiplier, context.palette).beatMs * 2));
  }

  @override
  void dispose() {
    _pop.dispose();
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ComboCard(:multiplier, :next) = widget;
    final look = comboLook(multiplier, context.palette);
    return Semantics(
      label: 'Combo ×$multiplier, ${comboLabel(next)}',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: Listenable.merge([_pop, _beat]),
        builder: (_, child) {
          final wave = sin(_beat.value * 2 * pi);
          final pop = look.pop * (1 - Curves.elasticOut.transform(_pop.value));
          // Skala tylko w dół od pełnego rozmiaru, więc kartonik nie wchodzi na pole TAP ani awatar.
          return Transform.rotate(
            angle: look.sway * wave,
            child: Transform.scale(scale: 1 - pop.abs() - look.sway * (1 - cos(_beat.value * 4 * pi)) / 2, child: child),
          );
        },
        child: CustomPaint(
          painter: InkBoxPainter(seed: 67, fill: look.fill, ink: look.ink, palette: context.palette, shadow: 2, card: true),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('COMBO ×$multiplier', style: hand(28, color: look.ink)),
              Text(comboLabel(next), style: hand(17, color: context.palette.pencil)),
            ]),
          ),
        ),
      ),
    );
  }
}
