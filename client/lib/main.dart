// Paper Square Fighters: menu, trening offline i mecz online przez Nakamę.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ads/game_ads.dart';
import 'crash/crash_place.dart';
import 'crash/crash_reports.dart';
import 'feedback/game_feedback.dart';
import 'feedback/settings.dart';
import 'menu_gate.dart';
import 'menu_screen.dart';
import 'room_links.dart';
import 'ui/palette.dart';
import 'update/forced_update.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicenses();
  await gameSettings.load();
  crashReports.start(); // za zgodą, w tle (ADR 0027)
  unawaited(gameFeedback.init()); // dźwięki ładują się w tle, menu nie czeka
  unawaited(gameAds.init()); // zgoda i reklamy też w tle (ADR 0016, ADR 0018)
  roomLinks.start();
  runApp(const PaperSquareFightersApp());
  // Sprawdzenie w tle; nasłuch działa do końca życia aplikacji (ADR 0021).
  if (ForcedUpdate.supported) ForcedUpdate(PlayUpdateStore(), menuGate).start();
}

/// Font Patrick Hand jest na licencji OFL, która wymaga dołączenia jej tekstu do każdej kopii fontu.
/// Tekst trafia do ekranu Licencje w ustawieniach.
void registerFontLicenses() => LicenseRegistry.addLicense(_fontLicenses);

Stream<LicenseEntry> _fontLicenses() async* {
  final ofl = await rootBundle.loadString('assets/fonts/OFL.txt');
  yield LicenseEntryWithLineBreaks(const ['Patrick Hand'], ofl);
}

class PaperSquareFightersApp extends StatelessWidget {
  const PaperSquareFightersApp({super.key});

  static Route<void> _menu(RouteSettings settings) =>
      MaterialPageRoute<void>(settings: settings, builder: (_) => const MenuScreen());

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: gameSettings,
        builder: (context, _) => MaterialApp(
          title: 'Paper Square Fighters',
          debugShowCheckedModeBanner: false,
          theme: gameThemeData(gameSettings.cosmetics.theme),
          themeAnimationStyle: AnimationStyle.noAnimation,
          navigatorObservers: [menuGate, crashPlace],
          // Zawsze menu: start z linku podaje adres zamiast nazwy ekranu, a pokój otwiera room_links.dart.
          onGenerateInitialRoutes: (_) => [_menu(const RouteSettings(name: Navigator.defaultRouteName))],
          onGenerateRoute: _menu,
        ),
      );
}
