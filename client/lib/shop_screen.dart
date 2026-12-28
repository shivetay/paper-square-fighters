// Sklep (ADR 0022, 0023, 0025, 0033, 0036): „Bez reklam”, awatary, emotki, kartki, style rysowania i motywy.
// Posiadaną rzecz tap włącza. Płatne sprzedajemy pakietami, a motywy także osobno, w podglądzie.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'cosmetics_choice.dart';
import 'crash/crash_place.dart';
import 'feedback/settings.dart';
import 'net/account.dart';
import 'net/cosmetics.dart';
import 'purchases/shop_purchases.dart';
import 'purchases/store_item.dart';
import 'purchases/style_pack.dart';
import 'theme_preview_screen.dart';
import 'ui/avatars.dart';
import 'ui/cosmetic_tiles.dart';
import 'ui/materials.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';
import 'ui/store_card.dart';

enum _Tab { avatars, emotes, boards, pens, themes }

class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key, required this.profile, required this.cosmetics});

  final ProfileSource profile;
  final CosmeticsSource cosmetics;

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  _Tab _tab = _Tab.avatars;

  /// Kupione pakiety, po których rzeczy ekran już posłał zapytanie.
  final _synced = <StylePack>{};

  @override
  void initState() {
    super.initState();
    _sync();
    shopPurchases.addListener(_unlockBought);
    shopPurchases.refresh();
  }

  @override
  void dispose() {
    shopPurchases.removeListener(_unlockBought);
    super.dispose();
  }

  /// Po zakupie albo przywróceniu pakietu pobiera listę posiadanych rzeczy, żeby odblokowały się od razu.
  void _unlockBought() {
    final missing = {for (final p in shopPurchases.packs.values) if (p.needsSync) p};
    _synced.retainAll(missing);
    if (_synced.containsAll(missing)) return;
    _synced.addAll(missing);
    _sync();
  }

  Future<void> _sync() async {
    try {
      await syncCosmetics(widget.cosmetics);
    } catch (e) {
      // Bez serwera widać rzeczy znane z ostatniego połączenia.
      if (kDebugMode) debugPrint('Nakama: $e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: PaperBackground(
          child: SafeArea(
            child: ListenableBuilder(
              listenable: Listenable.merge([gameSettings, shopPurchases]),
              builder: (context, _) => ListView(
                padding: const EdgeInsets.fromLTRB(marginX + 12, 4, 20, 24),
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Back',
                        onPressed: () => Navigator.pop(context),
                        icon: InkIcon(Icons.arrow_back, color: context.palette.inkA),
                      ),
                      Semantics(header: true, child: Text('Shop', style: bigHand(context.palette, 34, color: context.palette.inkA))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  StoreCard(
                    item: shopPurchases.removeAds,
                    title: 'Remove ads',
                    description: 'No more banners. You pay once.',
                    pending: 'Ads will go away when Google Play confirms it.',
                    seed: 53,
                  ),
                  const RestorePurchases(),
                  const SizedBox(height: 14),
                  CircledChoice<_Tab>(
                    options: const [
                      (_Tab.avatars, 'Avatars'),
                      (_Tab.emotes, 'Emotes'),
                      (_Tab.boards, 'Boards'),
                      (_Tab.pens, 'Pens'),
                      (_Tab.themes, 'Themes'),
                    ],
                    value: _tab,
                    gap: 8,
                    onChanged: (t) => setState(() => _tab = t),
                  ),
                  const SizedBox(height: 14),
                  ...switch (_tab) {
                    _Tab.avatars => _avatars(),
                    _Tab.emotes => _emotes(),
                    _Tab.boards => _boards(),
                    _Tab.pens => _pens(),
                    _Tab.themes => _themes(),
                  },
                ],
              ),
            ),
          ),
        ),
      );

  /// Podpis rzeczy z pakietu [pack]: posiadanej, do kupienia albo jeszcze niedostępnej.
  static String _note(StylePack pack, {required bool owned, required bool active}) {
    if (active) return 'In use';
    if (owned) return 'Owned';
    return pack.onSale ? 'In the pack' : 'Coming soon';
  }

  /// Pod motywem jest jego własna cena.
  static String _themeNote(GameTheme t, {required bool owned, required bool active}) {
    if (owned || active) return active ? 'In use' : 'Owned';
    final pack = shopPurchases.theme(t);
    return switch (pack.state) {
      StoreState.pending => 'Payment pending',
      _ => pack.onSale ? pack.price : 'Coming soon',
    };
  }

  /// Oferta pakietu nad rzeczami, które zawiera.
  List<Widget> _offer(StylePack pack, String title, String what) => [
        StoreCard(
          item: pack,
          title: title,
          description: '$what You pay once and keep them.',
          pending: 'They will unlock when Google Play confirms it.',
          seed: 71,
        ),
        const SizedBox(height: 14),
      ];

  Widget _wrap(List<Widget> tiles) => Wrap(spacing: 12, runSpacing: 14, children: tiles);

  List<Widget> _avatars() => [
        ..._offer(shopPurchases.avatars, 'All avatars', '${shopPurchases.avatars.contents.length} more avatars.'),
        _wrap([
          for (var i = 0; i < avatarCount; i++)
            _tile(
              pack: shopPurchases.avatars,
              label: 'Avatar: ${avatarNames[i]}',
              owned: gameSettings.cosmetics.hasAvatar(i) || i == currentAvatar,
              active: i == currentAvatar,
              width: 88,
              onTap: () => chooseAvatar(widget.profile, i),
              child: DoodleAvatar(index: i, size: 68),
            ),
        ]),
      ];

  List<Widget> _emotes() => [
        ..._offer(shopPurchases.emotes, 'All emotes', '${shopPurchases.emotes.contents.length} more emotes.'),
        Text('Pick your six in your profile, or tap one here.', style: hand(20, color: context.palette.pencil)),
        for (final c in EmoteCategory.values) ...[
          const SizedBox(height: 16),
          Semantics(header: true, child: Text(c.label, style: hand(24, color: context.palette.inkB))),
          const SizedBox(height: 6),
          _wrap([
            for (final e in c.emotes)
              _tile(
                pack: shopPurchases.emotes,
                label: 'Emote: ${e.text}',
                owned: gameSettings.cosmetics.hasEmote(e),
                active: gameSettings.cosmetics.emotes.contains(e),
                onTap: () => chooseEmote(widget.cosmetics, e),
                child: EmoteSample(e),
              ),
          ]),
        ],
      ];

  List<Widget> _boards() => [
        ..._offer(shopPurchases.boards, 'All boards', '${shopPurchases.boards.contents.length} more boards.'),
        Text('Only you see your board.', style: hand(20, color: context.palette.pencil)),
        if (gameSettings.cosmetics.theme != GameTheme.notebook)
          Text(boardThemeNote, style: hand(20, color: context.palette.pencil)),
        const SizedBox(height: 12),
        _wrap([
          for (final b in BoardPaper.values)
            _tile(
              pack: shopPurchases.boards,
              label: 'Board: ${b.label}',
              title: b.label,
              owned: gameSettings.cosmetics.hasBoard(b),
              active: gameSettings.cosmetics.board == b,
              width: 120,
              onTap: () => chooseBoard(widget.cosmetics, b),
              child: BoardSample(theme: GameTheme.notebook, paper: b, size: 104),
            ),
        ]),
      ];

  List<Widget> _pens() => [
        ..._offer(shopPurchases.pens, 'All pens', '${shopPurchases.pens.contents.length} more pens.'),
        Text('How your squares look. Your opponent sees it too.', style: hand(20, color: context.palette.pencil)),
        const SizedBox(height: 12),
        _wrap([
          for (final p in CellPen.values)
            _tile(
              pack: shopPurchases.pens,
              label: 'Pen: ${p.label}',
              title: p.label,
              owned: gameSettings.cosmetics.hasPen(p),
              active: gameSettings.cosmetics.pen == p,
              width: 120,
              onTap: () => choosePen(widget.cosmetics, p),
              child: BoardSample(pen: p, size: 104),
            ),
        ]),
      ];

  List<Widget> _themes() => [
        if (shopPurchases.showThemeSet)
          ..._offer(shopPurchases.themeSet, 'All themes',
              '${StylePack.paidThemes.map((t) => t.label).join(', ')} in one pack.'),
        Text('The look of the whole game. Only you see it. Tap one to preview it.',
            style: hand(20, color: context.palette.pencil)),
        const SizedBox(height: 12),
        _wrap([
          for (final t in GameTheme.values)
            _themeTile(t, owned: gameSettings.cosmetics.hasTheme(t), active: gameSettings.cosmetics.theme == t),
        ]),
      ];

  /// Tap działa także na motyw, którego gracz nie ma.
  Widget _themeTile(GameTheme t, {required bool owned, required bool active}) => PickTile(
        label: 'Theme: ${t.label}',
        note: '${t.label}\n${_themeNote(t, owned: owned, active: active)}',
        selected: active,
        width: 120,
        onTap: () => _preview(t),
        child: BoardSample(theme: t, size: 104),
      );

  /// Podgląd niczego nie zapisuje; posiadany motyw włącza dopiero przycisk na dole podglądu.
  Future<void> _preview(GameTheme t) async {
    final use = await Navigator.push(
        context,
        MaterialPageRoute<bool>(
            settings: const CrashPlace(CrashScreen.themePreview),
            builder: (_) => ThemePreviewScreen(theme: t)));
    if (use ?? false) await chooseTheme(widget.cosmetics, t);
  }

  Widget _tile({
    required StylePack pack,
    required String label,
    required bool owned,
    required bool active,
    required VoidCallback onTap,
    required Widget child,
    String? title,
    double? width,
  }) {
    final note = _note(pack, owned: owned, active: active);
    return PickTile(
      label: label,
      note: title == null ? note : '$title\n$note',
      selected: active,
      width: width,
      onTap: owned ? onTap : null,
      child: child,
    );
  }
}
