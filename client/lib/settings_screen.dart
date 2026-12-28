// Ustawienia: dźwięk, wibracje, raporty awarii, polityka i regulamin, zgoda na reklamy, licencje, usuwanie konta
// i wersja gry, a w buildzie debug także adres serwera.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show appBuildName;

import 'ads/game_ads.dart';
import 'crash/crash_reports.dart';
import 'feedback/settings.dart';
import 'legal_links.dart';
import 'net/account.dart';
import 'net/device_id.dart';
import 'purchases/group_places.dart';
import 'purchases/shop_purchases.dart';
import 'ui/materials.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.host, required this.profile, this.forgetDevice, this.openLink});

  /// Adres serwera Nakamy, współdzielony z menu.
  final TextEditingController host;

  /// Profil na serwerze z [host].
  final ProfileSource Function() profile;

  /// Kasuje identyfikator konta z urządzenia; w testach atrapa.
  final Future<void> Function()? forgetDevice;

  /// Otwiera stronę w przeglądarce i mówi, czy się udało; w testach atrapa.
  final Future<bool> Function(Uri)? openLink;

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
      await gameSettings.setCosmetics(null);
      shopPurchases.profileDeleted();
      groupPlacesPack.profileChanged();
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      if (context.mounted) {
        await showNote(context,
            title: 'Something went wrong', message: 'Could not delete the account. Try again in a moment.');
      }
      return;
    }
    if (context.mounted) {
      await showNote(context,
          title: 'Account deleted', message: 'You will get a new account the next time you play online.');
    }
  }

  Future<bool> _confirm(BuildContext context,
          {required String title, required String message, required String action}) async =>
      await showPanel<bool>(
        context,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: bigHand(context.palette, 30, color: context.palette.inkB)),
            const SizedBox(height: 8),
            Text(message, style: hand(22, color: context.palette.inkA)),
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
                      icon: InkIcon(Icons.arrow_back, color: context.palette.inkA),
                    ),
                    Text('Settings', style: bigHand(context.palette, 34, color: context.palette.inkA)),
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
                      // Zgoda z ADR 0027; tylko tam, gdzie raporty w ogóle są.
                      if (crashReports.available)
                        _Toggle(
                          label: 'Crash reports',
                          value: gameSettings.crashReports ?? false,
                          onChanged: crashReports.setAllowed,
                        ),
                    ],
                  ),
                ),
                if (kDebugMode) ...[
                  const SizedBox(height: 16),
                  TextField(
                    controller: host,
                    style: hand(22, color: context.palette.text),
                    decoration: InputDecoration(labelText: 'Nakama server (debug)', labelStyle: hand(20, color: context.palette.pencil)),
                  ),
                ],
                const SizedBox(height: 24),
                _Link(label: 'Privacy Policy', onPressed: () => openPage(context, privacyPolicyUrl, openLink: openLink)),
                _Link(label: 'Terms of Service', onPressed: () => openPage(context, termsUrl, openLink: openLink)),
                ListenableBuilder(
                  listenable: gameAds,
                  builder: (context, _) => gameAds.privacyOptions
                      ? _Link(label: 'Ad privacy', onPressed: gameAds.changeConsent)
                      : const SizedBox.shrink(),
                ),
                _Link(
                  label: 'Licenses',
                  onPressed: () => showLicensePage(context: context, applicationName: 'Paper Square Fighters'),
                ),
                _Link(label: 'Delete account', color: context.palette.danger, onPressed: () => _deleteAccount(context)),
                // Wersję z pubspec.yaml wpisuje w aplikację Flutter przy budowaniu.
                if (appBuildName != null) ...[
                  const SizedBox(height: 16),
                  Text('Version $appBuildName',
                      textAlign: TextAlign.center, style: hand(20, color: context.palette.pencil)),
                ],
              ],
            ),
          ),
        ),
      );
}

/// Wiersz tekstowy, który coś otwiera. Cel dotyku ma co najmniej 48 dp.
class _Link extends StatelessWidget {
  const _Link({required this.label, required this.onPressed, this.color});

  final String label;
  final VoidCallback onPressed;
  final Color? color; // null = niebieski długopis

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: onPressed,
          child: Text(label, style: hand(22, color: color ?? context.palette.inkA)),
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
                Expanded(child: Text(label, style: bigHand(context.palette, 26, color: context.palette.inkA))),
                Switch(
                  value: value,
                  onChanged: onChanged,
                  activeTrackColor: context.palette.inkA,
                  inactiveThumbColor: context.palette.pencil,
                ),
              ],
            ),
          ),
        ),
      );
}
