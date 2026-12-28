// Pakiet stylistyczny (ADR 0036): awatary, emotki, kartki, style rysowania albo motywy.

import '../feedback/settings.dart';
import '../net/cosmetics.dart';
import '../net/purchases.dart';
import '../ui/avatars.dart';
import 'permanent_item.dart';

class StylePack extends PermanentItem {
  StylePack(super.id, this.contents, {super.billing});

  /// Rzeczy z pakietu, zapisane jak w [Cosmetics.owned]; te same co w STYLE_PACKS w server/src/cosmetics.ts.
  final Set<String> contents;

  bool _granted = false;

  /// Czy gracz ma rzeczy z pakietu, choćby z innych zakupów. Bez serwera obowiązuje ostatnio znane posiadanie.
  @override
  bool get owned => _granted || unlocked;

  /// Czy telefon wie już, że gracz ma te rzeczy. Listę daje serwer (syncCosmetics), więc po zakupie trzeba ją pobrać.
  bool get unlocked => gameSettings.cosmetics.owned.containsAll(contents);

  /// Kupione, ale rzeczy nie ma jeszcze na telefonie.
  bool get needsSync => _granted && !unlocked;

  @override
  void grant(bool granted) => _granted = granted;

  @override
  void onServer(Purchases server) => grant(server.packs.contains(id));

  static final _avatars = {for (var i = freeAvatars; i < avatarCount; i++) 'avatar:$i'};
  static final _emotes = {for (final e in Emote.values) if (!e.free) 'emote:${e.name}'};
  static final _boards = {for (final b in BoardPaper.values) if (!b.free) 'board:${b.name}'};
  static final _pens = {for (final p in CellPen.values) if (!p.free) 'pen:${p.name}'};

  static Set<String> _theme(GameTheme t) => {'theme:${t.name}'};

  /// Motywy, które da się kupić.
  static final paidThemes = [for (final t in GameTheme.values) if (!t.free) t];

  static final packContents = {
    avatarsProduct: _avatars,
    emotesProduct: _emotes,
    boardsProduct: _boards,
    pensProduct: _pens,
    themesProduct: {for (final t in paidThemes) ..._theme(t)},
    for (final t in paidThemes) themeProduct(t.name): _theme(t),
  };
}
