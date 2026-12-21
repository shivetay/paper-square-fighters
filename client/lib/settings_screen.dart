// Ustawienia: dźwięk, wibracje, licencje, a w buildzie debug także adres serwera.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'feedback/settings.dart';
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
                      tooltip: 'Back',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back, color: inkA),
                    ),
                    Text('Settings', style: hand(34, color: inkA)),
                  ],
                ),
                const SizedBox(height: 16),
                ListenableBuilder(
                  listenable: gameSettings,
                  builder: (context, _) => Column(
                    children: [
                      _Toggle(
                        label: 'Sound',
                        value: gameSettings.sound,
                        onChanged: (on) => gameSettings.sound = on,
                      ),
                      _Toggle(
                        label: 'Vibration',
                        value: gameSettings.vibration,
                        onChanged: (on) => gameSettings.vibration = on,
                      ),
                    ],
                  ),
                ),
                if (kDebugMode) ...[
                  const SizedBox(height: 16),
                  TextField(
                    controller: host,
                    style: hand(22),
                    decoration: InputDecoration(labelText: 'Nakama server (debug)', labelStyle: hand(20, color: pencil)),
                  ),
                ],
                const SizedBox(height: 24),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    onPressed: () => showLicensePage(context: context, applicationName: 'Paper Square Fighters'),
                    child: Text('Licenses', style: hand(22, color: inkA)),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// Wiersz z przełącznikiem. Cały wiersz ma co najmniej 48 dp i reaguje na dotyk.
class _Toggle extends StatelessWidget {
  const _Toggle({required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: InkWell(
          onTap: () => onChanged(!value),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Row(
              children: [
                // Wcięcie jak tekst przycisku „Licenses”, żeby napis nie dotykał marginesu.
                const SizedBox(width: 8),
                Expanded(child: Text(label, style: hand(26, color: inkA))),
                Switch(
                  value: value,
                  onChanged: onChanged,
                  activeTrackColor: inkA,
                  inactiveThumbColor: pencil,
                ),
              ],
            ),
          ),
        ),
      );
}
