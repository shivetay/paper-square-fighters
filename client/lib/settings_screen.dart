// Ustawienia: licencje, a w buildzie debug także adres serwera.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'ui/notebook.dart';
import 'ui/painters.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.host});

  /// Adres serwera Nakamy, współdzielony z menu.
  final TextEditingController host;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: PaperBackground(
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(marginX + 4, 4, 20, 24),
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Wróć',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back, color: inkA),
                    ),
                    Text('Ustawienia', style: hand(34, color: inkA)),
                  ],
                ),
                const SizedBox(height: 16),
                if (kDebugMode)
                  TextField(
                    controller: host,
                    style: hand(22),
                    decoration: InputDecoration(labelText: 'Serwer Nakama (debug)', labelStyle: hand(20, color: pencil)),
                  )
                else
                  Text('Dźwięk, wibracje i tryb dla leworęcznych pojawią się tu wkrótce.', style: hand(22, color: pencil)),
                const SizedBox(height: 24),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    onPressed: () => showLicensePage(context: context, applicationName: 'Paper Square Fighters'),
                    child: Text('Licencje', style: hand(22, color: inkA)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
