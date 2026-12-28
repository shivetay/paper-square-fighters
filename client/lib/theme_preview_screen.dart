// Podgląd motywu ze sklepu: kawałek menu i plansza w kolorach motywu, na dole włączenie albo zakup. Zmienia tylko ten
// ekran i niczego nie zapisuje.

import 'package:flutter/material.dart';

import 'feedback/settings.dart';
import 'game/board.dart';
import 'net/cosmetics.dart';
import 'net/nakama_service.dart' show GameMode;
import 'purchases/shop_purchases.dart';
import 'purchases/store_item.dart';
import 'ui/avatars.dart';
import 'ui/board_paper.dart';
import 'ui/board_view.dart';
import 'ui/match_hud.dart';
import 'ui/mode_choice.dart';
import 'ui/materials.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';
import 'ui/store_card.dart';
import 'ui/tap_button.dart';

/// Wraca z true, gdy gracz chce włączyć motyw, który ma.
class ThemePreviewScreen extends StatefulWidget {
  const ThemePreviewScreen({super.key, required this.theme});

  final GameTheme theme;

  @override
  State<ThemePreviewScreen> createState() => _ThemePreviewScreenState();
}

class _ThemePreviewScreenState extends State<ThemePreviewScreen> {
  /// Obie strony po kilku ruchach.
  final _board = _sampleBoard();

  static Board _sampleBoard() {
    final board = Board();
    for (var i = 0; i < 24; i++) {
      board
        ..grow(playerA)
        ..grow(playerB);
    }
    return board;
  }

  @override
  Widget build(BuildContext context) =>
      Theme(data: gameThemeData(widget.theme), child: Builder(builder: _screen));

  Widget _screen(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      body: PaperBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(marginX + 12, 4, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      onPressed: () => Navigator.pop(context),
                      icon: InkIcon(Icons.arrow_back, color: p.inkA),
                    ),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(widget.theme.label,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: bigHand(p, 34, color: p.inkA)),
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: Semantics(
                    label: 'Preview of the menu and the board',
                    excludeSemantics: true,
                    child: SingleChildScrollView(
                      child: IgnorePointer(child: Column(children: [..._menu(), const SizedBox(height: 22), _match(p)])),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([gameSettings, shopPurchases]),
                    builder: (context, _) => _action(context, p),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _action(BuildContext context, GamePalette p) {
    final cosmetics = gameSettings.cosmetics;
    if (cosmetics.theme == widget.theme) return Text('In use', style: bigHand(p, 26, color: p.inkB));
    if (cosmetics.hasTheme(widget.theme)) {
      return InkButton(
          label: 'Use this theme',
          primary: true,
          width: 220,
          seed: 103,
          onPressed: () => Navigator.pop(context, true));
    }
    final single = shopPurchases.theme(widget.theme);
    // Zaczęty zakup zestawu obejmuje też ten motyw: osobno gracz zapłaciłby drugi raz.
    final item = shopPurchases.themeSet.inProgress ? shopPurchases.themeSet : single;
    if (item.state == StoreState.comingSoon) return Text('Coming soon', style: bigHand(p, 26, color: p.pencil));
    return StoreStatus(
      item: item,
      pending: 'The theme will unlock when Google Play confirms it.',
      seed: 107,
    );
  }

  List<Widget> _menu() => [
        const SizedBox(height: 8),
        const GameTitle(),
        const SizedBox(height: 14),
        ModeChoice(value: GameMode.moment, onChanged: (_) {}),
        const SizedBox(height: 12),
        InkButton(label: 'Quick match', primary: true, seed: 11, onPressed: () {}),
        const SizedBox(height: 16),
        InkButton(label: 'Play vs bot', seed: 23, onPressed: () {}),
      ];

  /// Mały ekran meczu w proporcjach telefonu, z prawdziwych elementów.
  Widget _match(GamePalette p) => AspectRatio(
        aspectRatio: 390 / 760,
        child: FittedBox(
          child: SizedBox(
            width: 390,
            height: 760,
            child: ClipRect(
              child: BoardBackground(
                paper: gameSettings.cosmetics.board,
                child: MatchLayout(
                  top: MatchTopBar(
                    myScore: _board.score(playerA),
                    theirScore: _board.score(playerB),
                    label: '0:18',
                    rivalAvatar: const BotAvatar(face: BotFace.neutral, size: 52),
                    rivalName: 'Bot',
                  ),
                  board: (field) => BoardView(
                    board: _board,
                    field: field,
                    paper: gameSettings.cosmetics.board,
                    myPen: gameSettings.cosmetics.pen,
                  ),
                  bottomHeight: 158,
                  bottom: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        DoodleAvatar(index: gameSettings.avatar ?? 0, size: 52),
                        DoodleTapButton(size: 150, onTap: () {}, active: true, ring: 0.4),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
