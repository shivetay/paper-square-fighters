// Blokada gry do czasu aktualizacji (ADR 0021): kartka zeszytu z jednym przyciskiem.

import 'package:flutter/material.dart';

import 'ui/notebook.dart';
import 'ui/palette.dart';

class UpdateRequiredScreen extends StatelessWidget {
  const UpdateRequiredScreen({super.key, required this.onUpdate});

  final VoidCallback onUpdate;

  /// Cofnięcie nie wraca do gry; ekran zdejmuje tylko ForcedUpdate.
  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        child: Scaffold(
          body: PaperBackground(
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(marginX + 12, 24, 16, 24),
                  child: Column(
                    children: [
                      Text('Update required', textAlign: TextAlign.center, style: bigHand(context.palette, 40, color: context.palette.inkA)),
                      const ScribbleUnderline(width: 220),
                      const SizedBox(height: 20),
                      Text('A new version of the game is out. Update it to keep playing.',
                          textAlign: TextAlign.center, style: hand(24, color: context.palette.inkA)),
                      const SizedBox(height: 28),
                      InkButton(label: 'Update', primary: true, seed: 31, onPressed: onUpdate),
                      const SizedBox(height: 20),
                      Text('Nothing opens? Check your connection and try again.',
                          textAlign: TextAlign.center, style: hand(20, color: context.palette.pencil)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
