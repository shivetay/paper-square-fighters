// Pytanie o zgodę na raporty awarii (ADR 0027): kartka z dwoma równorzędnymi przyciskami i linkiem do polityki.

import 'package:flutter/material.dart';

import '../legal_links.dart';
import '../ui/notebook.dart';
import '../ui/palette.dart';

/// null = gracz zamknął okno bez wyboru.
Future<bool?> askCrashConsent(BuildContext context) => showPanel<bool>(
      context,
      content: Builder(
        builder: (context) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Send crash reports?', style: bigHand(context.palette, 30, color: context.palette.inkB)),
            const SizedBox(height: 8),
            Text(
                'When the game breaks, it can tell us through Google Firebase: the error, game version, mode and screen, '
                'technical details of your phone and a random install ID.\n'
                'Never your nick or account. You can change this in Settings.',
                style: hand(20, color: context.palette.inkA)),
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48), padding: EdgeInsets.zero),
              onPressed: () => openPage(context, privacyPolicyUrl),
              child: Text('Privacy Policy',
                  style: hand(20, color: context.palette.inkA).copyWith(decoration: TextDecoration.underline)),
            ),
          ],
        ),
      ),
      buttons: [
        for (final (label, answer, seed) in const [('No, thanks', false, 37), ('Yes, send', true, 41)])
          Builder(
            builder: (context) =>
                InkButton(label: label, width: 150, seed: seed, onPressed: () => Navigator.pop(context, answer)),
          ),
      ],
    );
