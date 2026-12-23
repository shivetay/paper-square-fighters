// Elementy ekranu meczu w stylu zeszytu: awatary graczy, szybkie wiadomości i dymki.
// Wiadomości są tylko z gotowej listy: bez wolnego tekstu nie ma czego moderować.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../ads/ad_banner.dart';
import '../net/cosmetics.dart';
import 'avatars.dart';
import 'combo_badge.dart';
import 'emotes.dart';
import 'notebook.dart';
import 'palette.dart';

/// Dymek jednego gracza: pokazuje wiadomość przez [showFor] i pilnuje limitu: najwyżej [maxInWindow]
/// wiadomości w czasie [window] (ADR 0022). Ten sam limit ma serwer (server/src/tap.ts).
class ChatController extends ChangeNotifier {
  ChatController({this.showFor = const Duration(milliseconds: 2500), this.window = const Duration(seconds: 10)});

  static const maxInWindow = 3;

  final Duration showFor;
  final Duration window;

  Emote? _current;
  Timer? _hide;
  final List<Timer> _sent = []; // po jednym na wiadomość z ostatniego okna

  /// Wiadomość widoczna teraz w dymku albo null.
  Emote? get current => _current;

  /// Czy zostało miejsce w limicie. Chroni przed zasypaniem rywala dymkami.
  bool get canSend => _sent.length < maxInWindow;

  /// Pokazuje własną wiadomość w dymku. Zwraca false, gdy limit jest wyczerpany.
  bool say(Emote message) {
    if (!canSend) return false;
    late final Timer timer;
    // Przycisk wiadomości odświeża się, gdy zwolni się miejsce.
    timer = Timer(window, () {
      _sent.remove(timer);
      notifyListeners();
    });
    _sent.add(timer);
    show(message);
    return true;
  }

  /// Pokazuje wiadomość bez limitu: emotki rywala ogranicza serwer.
  void show(Emote message) {
    _current = message;
    _hide?.cancel();
    _hide = Timer(showFor, () {
      _current = null;
      notifyListeners();
    });
    notifyListeners();
  }

  @override
  void dispose() {
    _hide?.cancel();
    for (final t in _sent) {
      t.cancel();
    }
    super.dispose();
  }
}

/// Układ ekranu meczu: pasek u góry, plansza, pasek u dołu.
/// Plansza zajmuje cały ekran (kratka zeszytu ciągnie się pod paskami), a pole gry dostaje odstępy
/// [field] od pasków. Paski rysują się nad planszą, więc dymki przy awatarach mogą na nią zachodzić.
class MatchLayout extends StatelessWidget {
  const MatchLayout({
    super.key,
    required this.top,
    required this.board,
    this.overlay,
    required this.bottom,
    this.topHeight = 76,
    required this.bottomHeight,
  });

  final Widget top;
  final Widget Function(EdgeInsets field) board;

  /// Rysunek nad planszą, np. odliczanie. Nie przechwytuje dotyku.
  final Widget? overlay;
  final Widget bottom;
  final double topHeight;
  final double bottomHeight;

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          Positioned.fill(child: board(EdgeInsets.only(top: topHeight, bottom: bottomHeight))),
          if (overlay case final o?) Positioned(left: 0, right: 0, top: topHeight, bottom: bottomHeight, child: o),
          Positioned(left: 0, right: 0, bottom: 0, height: bottomHeight, child: bottom),
          Positioned(left: 0, right: 0, top: 0, height: topHeight, child: top),
        ],
      );
}

/// Awatar gracza z dymkiem wiadomości. Dymek gracza wyskakuje nad awatarem, rywala pod nim.
class PlayerBadge extends StatelessWidget {
  const PlayerBadge({
    super.key,
    required this.avatar,
    required this.ink,
    required this.label,
    this.chat,
    this.bubbleBelow = false,
    this.combo = 1,
    this.size = 52,
  });

  /// Rysunek awatara w rozmiarze [size], np. [DoodleAvatar] albo [BotAvatar].
  final Widget avatar;
  final Color ink;

  /// Opis dla czytnika ekranu, np. „Ty” albo „Przeciwnik: Bot”.
  final String label;
  final ChatController? chat;
  final bool bubbleBelow;

  /// Combo: mnożnik, który dostanie następny PERFECT tego gracza. 1 = bez znacznika.
  final int combo;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = chat;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Semantics(
            label: combo > 1 ? '$label, ${comboLabel(combo)}' : label, excludeSemantics: true, child: avatar),
        // Na rogu awatara: nie zabiera miejsca wynikowi i zegarowi.
        if (combo > 1) Positioned(left: -10, bottom: -8, child: ExcludeSemantics(child: ComboBadge(combo, ink: ink))),
        if (c != null)
          ListenableBuilder(
            listenable: c,
            builder: (context, _) {
              final m = c.current;
              if (m == null) return const SizedBox.shrink();
              return Positioned(
                // Dymek wyrównany do zewnętrznej krawędzi ekranu: gracz po lewej, rywal po prawej.
                left: bubbleBelow ? null : 0,
                right: bubbleBelow ? 0 : null,
                bottom: bubbleBelow ? null : size + 6,
                top: bubbleBelow ? size + 6 : null,
                child: SpeechBubble(message: m, ink: ink, tailUp: bubbleBelow),
              );
            },
          ),
      ],
    );
  }
}

/// Dymek z komiksu narysowany długopisem, z ogonkiem w stronę awatara.
class SpeechBubble extends StatelessWidget {
  const SpeechBubble({super.key, required this.message, required this.ink, this.tailUp = false});

  final Emote message;
  final Color ink;
  final bool tailUp;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        label: message.text,
        excludeSemantics: true,
        child: CustomPaint(
          painter: _BubblePainter(ink: ink, paper: context.palette.paper, tailUp: tailUp, seed: message.index),
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, tailUp ? 16 : 8, 14, tailUp ? 8 : 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                EmoteIcon(message, color: ink, size: 22),
                const SizedBox(width: 6),
                Text(message.text, style: hand(20, color: ink)),
              ],
            ),
          ),
        ),
      );
}

class _BubblePainter extends CustomPainter {
  const _BubblePainter({required this.ink, required this.paper, required this.tailUp, required this.seed});

  final Color ink;
  final Color paper;
  final bool tailUp;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    const tail = 9.0;
    final body = Rect.fromLTRB(2, tailUp ? tail : 2, size.width - 2, size.height - (tailUp ? 2 : tail));
    // Ogonek nad środkiem awatara (52 dp): przy lewej krawędzi dla gracza, przy prawej dla rywala.
    final tx = tailUp ? size.width - 26 : 26.0;
    final tailPath = tailUp
        ? (Path()
          ..moveTo(tx - 7, body.top + 1)
          ..lineTo(tx + 2, 1)
          ..lineTo(tx + 7, body.top + 1))
        : (Path()
          ..moveTo(tx - 7, body.bottom - 1)
          ..lineTo(tx - 2, size.height - 1)
          ..lineTo(tx + 7, body.bottom - 1));
    final outline = Path.combine(PathOperation.union, wobblyRect(body, 70 + seed, amp: 1.2), tailPath..close());
    canvas.drawPath(outline, Paint()..color = paper);
    canvas.drawPath(
        outline,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..color = ink);
  }

  @override
  bool shouldRepaint(_BubblePainter old) => old.ink != ink || old.paper != paper || old.tailUp != tailUp || old.seed != seed;
}

/// Przycisk szybkich wiadomości: dymek z kropkami. Otwiera listę gotowych wiadomości nad sobą.
class QuickChatButton extends StatefulWidget {
  const QuickChatButton(
      {super.key, required this.chat, required this.emotes, required this.above, this.onSend});

  final ChatController chat;

  /// Aktywne emotki gracza, po jednej z każdej kategorii.
  final List<Emote> emotes;

  /// Pas z awatarem i polem TAP. Lista wiadomości stoi w całości nad nim, więc nie zasłania pola TAP
  /// na żadnej szerokości ekranu.
  final GlobalKey above;

  /// Wywoływane po pokazaniu wiadomości w dymku gracza, np. żeby bot mógł odpowiedzieć.
  final ValueChanged<Emote>? onSend;

  @override
  State<QuickChatButton> createState() => _QuickChatButtonState();
}

class _QuickChatButtonState extends State<QuickChatButton> {
  final _portal = OverlayPortalController();
  final _group = Object();

  void _pick(Emote m) {
    _portal.hide();
    if (widget.chat.say(m)) widget.onSend?.call(m);
  }

  /// Kartka przy lewej krawędzi, dołem tuż nad pasem z polem TAP, górą najwyżej pod bezpieczną krawędzią.
  /// Gdy miejsca jest mało (niski ekran, duży tekst), lista się przewija.
  Widget _sheet(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final bar = widget.above.currentContext?.findRenderObject() as RenderBox?;
    final barTop = bar == null ? screen.height - safe.bottom : bar.localToGlobal(Offset.zero).dy;
    return Positioned(
      left: safe.left + 8,
      top: safe.top + 8,
      bottom: screen.height - barTop + 8,
      width: min(215, screen.width - safe.horizontal - 16),
      child: Align(
        alignment: Alignment.bottomLeft,
        child: TapRegion(groupId: _group, child: _QuickChatSheet(emotes: widget.emotes, onPick: _pick)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => TapRegion(
        groupId: _group,
        // Dotknięcie poza listą zamyka ją, ale nie zjada dotyku: TAP w Momencie działa dalej.
        onTapOutside: (_) => _portal.hide(),
        child: OverlayPortal(
          controller: _portal,
          overlayChildBuilder: _sheet,
          child: ListenableBuilder(
            listenable: widget.chat,
            builder: (context, _) {
              final ready = widget.chat.canSend;
              return Semantics(
                button: true,
                enabled: ready,
                label: 'Quick messages',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: ready ? _portal.toggle : null,
                  child: SizedBox.square(
                    dimension: 48,
                    child: CustomPaint(painter: _ChatIconPainter(ready ? context.palette.inkA : context.palette.inkA.withValues(alpha: 0.35))),
                  ),
                ),
              );
            },
          ),
        ),
      );
}

/// Lista wiadomości na wąskiej wydartej kartce po lewej, żeby nie zasłaniała przycisku TAP.
/// Każda pozycja ma co najmniej 48 dp wysokości.
class _QuickChatSheet extends StatelessWidget {
  const _QuickChatSheet({required this.emotes, required this.onPick});

  final List<Emote> emotes;
  final ValueChanged<Emote> onPick;

  @override
  Widget build(BuildContext context) {
    Widget item(Emote m) => Semantics(
          button: true,
          label: m.text,
          excludeSemantics: true,
          child: InkWell(
            onTap: () => onPick(m),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    EmoteIcon(m, color: context.palette.inkA, size: 24),
                    const SizedBox(width: 6),
                    Expanded(child: Text(m.text, style: hand(19, color: context.palette.inkA))),
                  ],
                ),
              ),
            ),
          ),
        );
    // Ta sama wydarta kartka co komunikat „Brak połączenia”, lekko przekrzywiona.
    return Transform.rotate(
      angle: -0.02,
      child: Material(
        type: MaterialType.transparency,
        child: SizedBox(
          width: double.infinity,
          child: CustomPaint(
            painter: TornPagePainter(seed: 9, palette: context.palette),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(marginX + 6, 24, 8, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 6, bottom: 2),
                    child: Text('Messages', style: hand(24, color: context.palette.inkB)),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(children: [for (final m in emotes) item(m)]),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dymek z trzema kropkami: ikona przycisku wiadomości.
class _ChatIconPainter extends CustomPainter {
  const _ChatIconPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 48;
    canvas.scale(s);
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = color;
    final body = wobblyOval(const Rect.fromLTWH(7, 9, 34, 24), 5);
    canvas.drawPath(body, ink);
    canvas.drawPath(
        Path()
          ..moveTo(15, 30)
          ..lineTo(11, 39)
          ..lineTo(21, 32),
        ink);
    final dot = Paint()..color = color;
    for (final x in [17.0, 24.0, 31.0]) {
      canvas.drawCircle(Offset(x, 21), 2.2, dot);
    }
  }

  @override
  bool shouldRepaint(_ChatIconPainter old) => old.color != color;
}

/// Pasek u góry: wynik w kratkach i czas po lewej, rywal w prawym górnym rogu.
class MatchTopBar extends StatelessWidget {
  const MatchTopBar({
    super.key,
    required this.myScore,
    required this.theirScore,
    required this.label,
    required this.rivalAvatar,
    required this.rivalName,
    this.rivalChat,
    this.rivalCombo = 1,
  });

  final int myScore;
  final int theirScore;

  /// Odliczanie, czas walki, „FINAŁ” albo „KONIEC”.
  final String label;

  /// Awatar rywala w rozmiarze 52 dp.
  final Widget rivalAvatar;
  final String rivalName;
  final ChatController? rivalChat;

  /// Combo: mnożnik następnego PERFECTA rywala.
  final int rivalCombo;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
        child: Row(
          children: [
            Semantics(
              label: 'Score: you $myScore, $rivalName $theirScore',
              excludeSemantics: true,
              child: Text.rich(TextSpan(style: hand(30, color: context.palette.text), children: [
                TextSpan(text: '$myScore', style: TextStyle(color: context.palette.inkA)),
                TextSpan(text: ' : ', style: TextStyle(color: context.palette.pencil)),
                TextSpan(text: '$theirScore', style: TextStyle(color: context.palette.inkB)),
              ])),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text(label, style: hand(26, color: context.palette.pencil), overflow: TextOverflow.ellipsis)),
            Text(rivalName, style: hand(20, color: context.palette.inkB)),
            const SizedBox(width: 8),
            PlayerBadge(
              avatar: rivalAvatar,
              ink: context.palette.inkB,
              label: 'Opponent: $rivalName',
              chat: rivalChat,
              bubbleBelow: true,
              combo: rivalCombo,
            ),
          ],
        ),
      );
}

/// Pasek u dołu: wynik ostatniego Momentu nad paskiem, awatar gracza z wiadomościami w lewym dolnym rogu
/// Wysokość miejsca na wynik Momentu nad przyciskiem TAP: dwa wiersze `hand(19)` przy skali tekstu 1,3.
const resultSlotHeight = 60.0;

/// Wynik Momentu albo meczu nad przyciskiem TAP. Za długi lub za wysoki tekst zmniejsza się, zamiast znikać.
class MatchResultText extends StatelessWidget {
  const MatchResultText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) =>
      Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, textAlign: TextAlign.center, style: style)));
}

/// i przycisk [action] (TAP albo „Rewanż”/„Menu”) po prawej, z dala od krawędzi ekranu.
class MatchBottomBar extends StatefulWidget {
  const MatchBottomBar({
    super.key,
    required this.result,
    required this.avatar,
    required this.chat,
    this.emotes = defaultEmotes,
    this.onSend,
    this.combo = 1,
    this.nextCombo = 1,
    required this.action,
    required this.actionSize,
  });

  final Widget result;
  final int avatar;
  final ChatController chat;
  final List<Emote> emotes;
  final ValueChanged<Emote>? onSend;

  /// Combo: mnożnik ostatniego PERFECTA gracza (1 = combo nie trwa) i mnożnik następnego.
  final int combo;
  final int nextCombo;
  final Widget action;
  final double actionSize;

  @override
  State<MatchBottomBar> createState() => _MatchBottomBarState();
}

class _MatchBottomBarState extends State<MatchBottomBar> {
  final _row = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final MatchBottomBar(:result, :avatar, :chat, :emotes, :onSend, :combo, :nextCombo, :action, :actionSize) = widget;
    return Column(
      children: [
        Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: result)),
        SizedBox(
          key: _row,
          height: actionSize + 8,
          child: Stack(clipBehavior: Clip.none, children: [
            // Wolne miejsce nad awatarem, obok pola TAP. Pod wierszem, więc dymek wiadomości go zasłania.
            if (combo > 1)
              Positioned(
                left: 16,
                right: actionSize + 16,
                top: 0,
                bottom: 18 + 52 + 4,
                child: IgnorePointer(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: ComboCard(multiplier: combo, next: nextCombo),
                  ),
                ),
              ),
            Positioned.fill(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 4, 18),
                    child:
                        PlayerBadge(avatar: DoodleAvatar(index: avatar, size: 52), ink: context.palette.inkA, label: 'You', chat: chat),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: QuickChatButton(chat: chat, emotes: emotes, above: _row, onSend: onSend),
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.only(right: 12, bottom: 8),
                    child: SizedBox(width: actionSize, height: actionSize, child: Center(child: action)),
                  ),
                ],
              ),
            ),
          ]),
        ),
      ],
    );
  }
}

enum MatchOutcome { win, loss, draw }

/// Jak skończył się mecz, z kodu `reason` serwera.
const matchHowText = {'ko': 'by knockout', 'cells': 'on squares', 'final': 'in the Final', 'forfeit': 'by forfeit'};

/// Tytuł wyniku i kolor długopisu, którym jest napisany.
(String, Color) matchOutcomeTitle(MatchOutcome outcome, GamePalette palette) => switch (outcome) {
      MatchOutcome.win => ('Victory!', palette.inkA),
      MatchOutcome.loss => ('Defeat', palette.inkB),
      MatchOutcome.draw => ('Draw', palette.text),
    };

/// Co gracz wybrał na kartce po meczu.
enum AfterMatch { menu, next }

/// Kartka po meczu: wynik, sposób, kratki obu stron, w meczu rankingowym [points] („+3 · 42 pts”)
/// i przyciski „Menu” oraz „Następny mecz”.
/// W turnieju ([tournament]) jest tylko powrót do drabinki. Nie zamyka się cofnięciem.
/// Pod kartką stoi baner reklamowy (ADR 0016).
Future<AfterMatch?> showMatchResult(
  BuildContext context, {
  required MatchOutcome outcome,
  required String how,
  required int myScore,
  required int theirScore,
  required Widget myAvatar,
  required Widget rivalAvatar,
  String? points,
  bool tournament = false,
}) {
  final (title, color) = matchOutcomeTitle(outcome, context.palette);
  return showTornPage<AfterMatch>(
    context,
    maxWidth: 360,
    allowBack: false,
    footer: const ResultBanner(),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: hand(36, color: color)),
        if (how.isNotEmpty) Text(how, style: hand(22, color: context.palette.pencil)),
        const SizedBox(height: 10),
        Semantics(
          label: 'Squares: you $myScore, opponent $theirScore',
          excludeSemantics: true,
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              myAvatar,
              Text.rich(TextSpan(style: hand(34, color: context.palette.text), children: [
                TextSpan(text: '$myScore', style: TextStyle(color: context.palette.inkA)),
                TextSpan(text: ' : ', style: TextStyle(color: context.palette.pencil)),
                TextSpan(text: '$theirScore', style: TextStyle(color: context.palette.inkB)),
              ])),
              rivalAvatar,
            ],
          ),
        ),
        if (points != null) ...[
          const SizedBox(height: 8),
          Semantics(
            label: 'Ranking: $points',
            excludeSemantics: true,
            child: Text(points, style: hand(26, color: context.palette.inkA)),
          ),
        ],
      ],
    ),
    buttons: [
      Builder(
        builder: (context) =>
            InkButton(
                label: tournament ? 'Bracket' : 'Menu', width: tournament ? 130 : 84, seed: 43, onPressed: () => Navigator.pop(context, AfterMatch.menu)),
      ),
      if (!tournament) Builder(
        builder: (context) => InkButton(
            label: 'Next match',
            primary: true,
            width: 190,
            seed: 47,
            onPressed: () => Navigator.pop(context, AfterMatch.next)),
      ),
    ],
  );
}
