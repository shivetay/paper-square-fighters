// Sklep (ADR 0022, 0023, 0025, 0033): „Bez reklam”, awatary, emotki, kartki, style rysowania i motywy.
// Posiadaną rzecz tap włącza; płatne kosmetyki czekają na zakupy.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'cosmetics_choice.dart';
import 'crash/crash_place.dart';
import 'feedback/settings.dart';
import 'net/account.dart';
import 'net/cosmetics.dart';
import 'purchases/remove_ads.dart';
import 'theme_preview_screen.dart';
import 'ui/avatars.dart';
import 'ui/cosmetic_tiles.dart';
import 'ui/materials.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';
import 'ui/remove_ads_card.dart';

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

  @override
  void initState() {
    super.initState();
    _sync();
    removeAds.refresh();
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
              listenable: gameSettings,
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
                  const RemoveAdsCard(),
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

  static String _note({required bool owned, required bool active}) =>
      active ? 'In use' : (owned ? 'Owned' : 'Coming soon');

  Widget _wrap(List<Widget> tiles) => Wrap(spacing: 12, runSpacing: 14, children: tiles);

  List<Widget> _avatars() => [
        _wrap([
          for (var i = 0; i < avatarCount; i++)
            _tile(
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
        Text('Pick your six in your profile, or tap one here.', style: hand(20, color: context.palette.pencil)),
        for (final c in EmoteCategory.values) ...[
          const SizedBox(height: 16),
          Semantics(header: true, child: Text(c.label, style: hand(24, color: context.palette.inkB))),
          const SizedBox(height: 6),
          _wrap([
            for (final e in c.emotes)
              _tile(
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
        Text('Only you see your board.', style: hand(20, color: context.palette.pencil)),
        if (gameSettings.cosmetics.theme != GameTheme.notebook)
          Text(boardThemeNote, style: hand(20, color: context.palette.pencil)),
        const SizedBox(height: 12),
        _wrap([
          for (final b in BoardPaper.values)
            _tile(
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
        Text('How your squares look. Your opponent sees it too.', style: hand(20, color: context.palette.pencil)),
        const SizedBox(height: 12),
        _wrap([
          for (final p in CellPen.values)
            _tile(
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
        Text('The look of the whole game. Only you see it. Tap one to preview it.',
            style: hand(20, color: context.palette.pencil)),
        const SizedBox(height: 12),
        _wrap([
          for (final t in GameTheme.values)
            _tile(
              label: 'Theme: ${t.label}',
              title: t.label,
              owned: gameSettings.cosmetics.hasTheme(t),
              active: gameSettings.cosmetics.theme == t,
              width: 120,
              always: true,
              onTap: () => _preview(t),
              child: BoardSample(theme: t, size: 104),
            ),
        ]),
      ];

  /// Podgląd niczego nie zapisuje; posiadany motyw włącza dopiero przycisk na dole podglądu.
  Future<void> _preview(GameTheme t) async {
    final use = await Navigator.push(
        context,
        MaterialPageRoute<bool>(
            settings: const CrashPlace(CrashScreen.themePreview),
            builder: (_) => ThemePreviewScreen(theme: t, owned: gameSettings.cosmetics.hasTheme(t))));
    if (use ?? false) await chooseTheme(widget.cosmetics, t);
  }

  /// [always]: tap działa także na rzecz, której gracz nie ma (podgląd).
  Widget _tile({
    required String label,
    required bool owned,
    required bool active,
    required VoidCallback onTap,
    required Widget child,
    String? title,
    double? width,
    bool always = false,
  }) {
    final note = _note(owned: owned, active: active);
    return PickTile(
      label: label,
      note: title == null ? note : '$title\n$note',
      selected: active,
      width: width,
      onTap: owned || always ? onTap : null,
      child: child,
    );
  }
}
