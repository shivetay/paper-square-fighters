// Ustawienia: dźwięk, wibracje, licencje, usuwanie konta, a w buildzie debug także adres serwera.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'feedback/settings.dart';
import 'net/account.dart';
import 'net/device_id.dart';
import 'ui/notebook.dart';
import 'ui/painters.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.host, required this.profile, this.forgetDevice});

  /// Adres serwera Nakamy, współdzielony z menu.
  final TextEditingController host;

  /// Profil na serwerze z [host].
  final ProfileSource Function() profile;

  /// Kasuje identyfikator konta z urządzenia; w testach atrapa.
  final Future<void> Function()? forgetDevice;

  /// Dwa potwierdzenia, potem usunięcie konta na serwerze i danych na urządzeniu.
  Future<void> _deleteAccount(BuildContext context) async {
    if (!await _confirm(context,
        title: 'Delete account?',
        message: 'Your nick, avatar and ranking points will be deleted, and you will leave your groups.',
        action: 'Delete')) {
      return;
    }
    if (!context.mounted ||
        !await _confirm(context,
            title: 'Are you sure?', message: 'This cannot be undone.', action: 'Delete forever')) {
      return;
    }
    try {
      await profile().deleteAccount();
      await (forgetDevice ?? appDeviceId.forget)();
      await gameSettings.setAvatar(null);
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      if (context.mounted) {
        await showTornNote(context,
            title: 'Something went wrong', message: 'Could not delete the account. Try again in a moment.');
      }
      return;
    }
    if (context.mounted) {
      await showTornNote(context,
          title: 'Account deleted', message: 'You will get a new account the next time you play online.');
    }
  }

  Future<bool> _confirm(BuildContext context,
          {required String title, required String message, required String action}) async =>
      await showTornPage<bool>(
        context,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: hand(30, color: inkB)),
            const SizedBox(height: 8),
            Text(message, style: hand(22, color: inkA)),
          ],
        ),
        buttons: [
          Builder(
              builder: (context) =>
                  InkButton(label: action, width: 150, seed: 29, onPressed: () => Navigator.pop(context, true))),
          Builder(
              builder: (context) => InkButton(
                  label: 'Keep it', width: 150, seed: 31, onPressed: () => Navigator.pop(context, false))),
        ],
      ) ??
      false;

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
                        onChanged: gameSettings.setSound,
                      ),
                      _Toggle(
                        label: 'Vibration',
                        value: gameSettings.vibration,
                        onChanged: gameSettings.setVibration,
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
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                    onPressed: () => _deleteAccount(context),
                    child: Text('Delete account', style: hand(22, color: inkB)),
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
