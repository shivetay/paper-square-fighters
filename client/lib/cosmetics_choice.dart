// Wybór kosmetyków: od razu na urządzeniu (działa offline), potem na serwerze, który sprawdza posiadanie.

import 'package:flutter/foundation.dart';

import 'feedback/settings.dart';
import 'net/account.dart';
import 'net/cosmetics.dart';

/// Awatar gracza; dopóki nic nie wybrał, pierwszy.
int get currentAvatar => gameSettings.avatar ?? 0;

/// Bierze z serwera posiadane rzeczy i zgrywa wybór. Wybór z urządzenia ma pierwszeństwo, bo mógł powstać
/// offline, chyba że gracz którejś rzeczy nie ma (np. po zwrocie pakietu). Rzuca wyjątek bez połączenia.
Future<void> syncCosmetics(CosmeticsSource source) async {
  final server = await source.load();
  final local = gameSettings.cosmetics;
  final keep = gameSettings.cosmeticsChosen && server.allows(local);
  final merged = keep ? local.withOwned(server.owned) : server;
  await gameSettings.setCosmetics(merged);
  if (!merged.hasAvatar(currentAvatar)) await gameSettings.setAvatar(null); // na serwerze też wrócił do darmowego
  if (!merged.sameChoice(server)) await source.save(merged);
}

Future<void> chooseEmote(CosmeticsSource source, Emote e) => _choose(source, gameSettings.cosmetics.withEmote(e));

Future<void> chooseBoard(CosmeticsSource source, BoardPaper b) => _choose(source, gameSettings.cosmetics.withBoard(b));

Future<void> choosePen(CosmeticsSource source, CellPen p) => _choose(source, gameSettings.cosmetics.withPen(p));

Future<void> chooseTheme(CosmeticsSource source, GameTheme t) => _choose(source, gameSettings.cosmetics.withTheme(t));

Future<void> _choose(CosmeticsSource source, Cosmetics next) async {
  await gameSettings.setCosmetics(next);
  await _push(() => source.save(next));
}

Future<void> chooseAvatar(ProfileSource source, int index) async {
  // Dawny darmowy awatar zostaje u gracza także po zmianie; na serwerze pilnuje tego update_profile.
  final keep = gameSettings.cosmetics.withOwnedAvatar(currentAvatar);
  if (keep != gameSettings.cosmetics) await gameSettings.setCosmetics(keep);
  await gameSettings.setAvatar(index);
  await _push(() => source.setAvatar(index));
}

/// Bez połączenia wybór zostaje na urządzeniu; serwer dostanie go przy następnym otwarciu profilu.
Future<void> _push(Future<void> Function() send) async {
  try {
    await send();
  } catch (e) {
    if (kDebugMode) debugPrint('Nakama: $e');
  }
}
