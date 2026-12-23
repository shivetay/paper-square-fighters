// Elementy ekranu meczu w stylu zeszytu: awatary graczy, szybkie wiadomości i dymki.
// Wiadomości są tylko z gotowej listy: bez wolnego tekstu nie ma czego moderować.

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../ads/ad_banner.dart';
import 'avatars.dart';
import 'combo_badge.dart';
import 'notebook.dart';
import 'painters.dart';

enum QuickMessage { hello, niceMove, oops, haha, fast, gg }

const quickMessageText = {
  QuickMessage.hello: 'Hi!',
  QuickMessage.niceMove: 'Nice move!',
  QuickMessage.oops: 'Oops!',
  QuickMessage.haha: 'Ha ha!',
  QuickMessage.fast: 'You are fast!',
  QuickMessage.gg: 'GG',
};

/// Dymek jednego gracza: pokazuje wiadomość przez [showFor] i pilnuje odstępu między wysłaniami.
class ChatController extends ChangeNotifier {
  ChatController({this.showFor = const Duration(milliseconds: 2500), this.cooldown = const Duration(seconds: 2)});

  final Duration showFor;
  final Duration cooldown;

  QuickMessage? _current;
  Timer? _hide;
  Timer? _cooling;

  /// Wiadomość widoczna teraz w dymku albo null.
  QuickMessage? get current => _current;

  /// Czy minął odstęp od ostatniej wiadomości. Chroni przed zasypaniem rywala dymkami.
  bool get canSend => !(_cooling?.isActive ?? false);

  /// Pokazuje wiadomość w dymku. Zwraca false, gdy odstęp jeszcze nie minął.
  bool say(QuickMessage message) {
    if (!canSend) return false;
    _current = message;
    _hide?.cancel();
    _hide = Timer(showFor, () {
      _current = null;
      notifyListeners();
    });
    // Przycisk wiadomości odświeża się, gdy odstęp minie.
    _cooling = Timer(cooldown, notifyListeners);
    notifyListeners();
    return true;
  }

  @override
  void dispose() {
    _hide?.cancel();
    _cooling?.cancel();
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

  final QuickMessage message;
  final Color ink;
  final bool tailUp;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        label: quickMessageText[message],
        excludeSemantics: true,
        child: CustomPaint(
          painter: _BubblePainter(ink: ink, tailUp: tailUp, seed: message.index),
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, tailUp ? 16 : 8, 14, tailUp ? 8 : 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                QuickMessageIcon(message, color: ink, size: 22),
                const SizedBox(width: 6),
                Text(quickMessageText[message]!, style: hand(20, color: ink)),
              ],
            ),
          ),
        ),
      );
}

class _BubblePainter extends CustomPainter {
  const _BubblePainter({required this.ink, required this.tailUp, required this.seed});

  final Color ink;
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
  bool shouldRepaint(_BubblePainter old) => old.ink != ink || old.tailUp != tailUp || old.seed != seed;
}

/// Przycisk szybkich wiadomości: dymek z kropkami. Otwiera listę gotowych wiadomości nad sobą.
class QuickChatButton extends StatefulWidget {
  const QuickChatButton({super.key, required this.chat, required this.above, this.onSend});

  final ChatController chat;

  /// Pas z awatarem i polem TAP. Lista wiadomości stoi w całości nad nim, więc nie zasłania pola TAP
  /// na żadnej szerokości ekranu.
  final GlobalKey above;

  /// Wywoływane po pokazaniu wiadomości w dymku gracza, np. żeby bot mógł odpowiedzieć.
  final ValueChanged<QuickMessage>? onSend;

  @override
  State<QuickChatButton> createState() => _QuickChatButtonState();
}

class _QuickChatButtonState extends State<QuickChatButton> {
  final _portal = OverlayPortalController();
  final _group = Object();

  void _pick(QuickMessage m) {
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
        child: TapRegion(groupId: _group, child: _QuickChatSheet(onPick: _pick)),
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
                    child: CustomPaint(painter: _ChatIconPainter(ready ? inkA : inkA.withValues(alpha: 0.35))),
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
  const _QuickChatSheet({required this.onPick});

  final ValueChanged<QuickMessage> onPick;

  @override
  Widget build(BuildContext context) {
    Widget item(QuickMessage m) => Semantics(
          button: true,
          label: quickMessageText[m],
          excludeSemantics: true,
          child: InkWell(
            onTap: () => onPick(m),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    QuickMessageIcon(m, color: inkA, size: 24),
                    const SizedBox(width: 6),
                    Expanded(child: Text(quickMessageText[m]!, style: hand(19, color: inkA))),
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
            painter: const TornPagePainter(seed: 9),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(marginX + 6, 24, 8, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 6, bottom: 2),
                    child: Text('Messages', style: hand(24, color: inkB)),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(children: [for (final m in QuickMessage.values) item(m)]),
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

/// Mała ikonka-bazgroł przy wiadomości.
class QuickMessageIcon extends StatelessWidget {
  const QuickMessageIcon(this.message, {super.key, required this.color, this.size = 22});

  final QuickMessage message;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _MessageIconPainter(message, color));
}

class _MessageIconPainter extends CustomPainter {
  const _MessageIconPainter(this.message, this.color);

  final QuickMessage message;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Rysunek w układzie 40×40.
    canvas.scale(size.width / 40);
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = color;
    final fill = Paint()..color = color;
    switch (message) {
      case QuickMessage.hello:
        // Machająca dłoń: dłoń, cztery palce, kciuk i kreski ruchu.
        canvas.drawPath(wobblyRect(const Rect.fromLTWH(11, 18, 16, 15), 3, amp: 0.8), ink);
        for (final x in [12.5, 17.0, 21.5, 26.0]) {
          canvas.drawLine(Offset(x, 18), Offset(x, x == 12.5 || x == 26 ? 11 : 8), ink);
        }
        canvas.drawLine(const Offset(11, 26), const Offset(6, 21), ink);
        canvas.drawArc(const Rect.fromLTWH(28, 6, 8, 10), -1.2, 1.4, false, ink);
        canvas.drawArc(const Rect.fromLTWH(31, 3, 8, 14), -1.2, 1.4, false, ink);
      case QuickMessage.niceMove:
        // Kciuk w górę.
        canvas.drawPath(wobblyRect(const Rect.fromLTWH(7, 19, 7, 15), 8, amp: 0.6), ink);
        canvas.drawPath(
            Path()
              ..moveTo(14, 20)
              ..lineTo(19, 13)
              ..lineTo(20, 5)
              ..quadraticBezierTo(25, 5, 24, 13)
              ..lineTo(23, 17)
              ..lineTo(32, 17)
              ..quadraticBezierTo(35, 18, 33, 22)
              ..lineTo(31, 32)
              ..quadraticBezierTo(30, 34, 27, 34)
              ..lineTo(14, 33),
            ink);
      case QuickMessage.oops:
        // Kropla potu.
        canvas.drawPath(
            Path()
              ..moveTo(20, 5)
              ..quadraticBezierTo(31, 19, 30, 25)
              ..arcToPoint(const Offset(10, 25), radius: const Radius.circular(10))
              ..quadraticBezierTo(9, 19, 20, 5)
              ..close(),
            ink);
        canvas.drawArc(const Rect.fromLTWH(14, 20, 8, 8), 1.8, 1.2, false, ink..strokeWidth = 2);
      case QuickMessage.haha:
        // Śmiejąca się buzia: zmrużone oczy i otwarte usta.
        canvas.drawPath(wobblyOval(const Rect.fromLTWH(4, 4, 32, 32), 9), ink);
        canvas.drawPath(
            Path()
              ..moveTo(11, 17)
              ..lineTo(15, 14)
              ..lineTo(18, 17)
              ..moveTo(22, 17)
              ..lineTo(25, 14)
              ..lineTo(29, 17),
            ink);
        canvas.drawPath(
            Path()
              ..moveTo(12, 22)
              ..lineTo(28, 22)
              ..quadraticBezierTo(27, 31, 20, 31)
              ..quadraticBezierTo(13, 31, 12, 22)
              ..close(),
            fill);
      case QuickMessage.fast:
        // Błyskawica.
        canvas.drawPath(
            Path()
              ..moveTo(24, 3)
              ..lineTo(10, 22)
              ..lineTo(19, 22)
              ..lineTo(15, 37)
              ..lineTo(30, 16)
              ..lineTo(21, 16)
              ..close(),
            ink);
      case QuickMessage.gg:
        // Serce.
        canvas.drawPath(
            Path()
              ..moveTo(20, 34)
              ..cubicTo(4, 24, 3, 12, 11, 9)
              ..cubicTo(16, 7, 19, 11, 20, 14)
              ..cubicTo(21, 11, 24, 7, 29, 9)
              ..cubicTo(37, 12, 36, 24, 20, 34)
              ..close(),
            ink);
    }
  }

  @override
  bool shouldRepaint(_MessageIconPainter old) => old.message != message || old.color != color;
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
              child: Text.rich(TextSpan(style: hand(30), children: [
                TextSpan(text: '$myScore', style: const TextStyle(color: inkA)),
                const TextSpan(text: ' : ', style: TextStyle(color: pencil)),
                TextSpan(text: '$theirScore', style: const TextStyle(color: inkB)),
              ])),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text(label, style: hand(26, color: pencil), overflow: TextOverflow.ellipsis)),
            Text(rivalName, style: hand(20, color: inkB)),
            const SizedBox(width: 8),
            PlayerBadge(
              avatar: rivalAvatar,
              ink: inkB,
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
    this.onSend,
    this.combo = 1,
    this.nextCombo = 1,
    required this.action,
    required this.actionSize,
  });

  final Widget result;
  final int avatar;
  final ChatController chat;
  final ValueChanged<QuickMessage>? onSend;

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
    final MatchBottomBar(:result, :avatar, :chat, :onSend, :combo, :nextCombo, :action, :actionSize) = widget;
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
                        PlayerBadge(avatar: DoodleAvatar(index: avatar, size: 52), ink: inkA, label: 'You', chat: chat),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: QuickChatButton(chat: chat, above: _row, onSend: onSend),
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
const matchOutcomeTitle = {
  MatchOutcome.win: ('Victory!', inkA),
  MatchOutcome.loss: ('Defeat', inkB),
  MatchOutcome.draw: ('Draw', Colors.black87),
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
  final (title, color) = matchOutcomeTitle[outcome]!;
  return showTornPage<AfterMatch>(
    context,
    maxWidth: 360,
    allowBack: false,
    footer: const ResultBanner(),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: hand(36, color: color)),
        if (how.isNotEmpty) Text(how, style: hand(22, color: pencil)),
        const SizedBox(height: 10),
        Semantics(
          label: 'Squares: you $myScore, opponent $theirScore',
          excludeSemantics: true,
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              myAvatar,
              Text.rich(TextSpan(style: hand(34), children: [
                TextSpan(text: '$myScore', style: const TextStyle(color: inkA)),
                const TextSpan(text: ' : ', style: TextStyle(color: pencil)),
                TextSpan(text: '$theirScore', style: const TextStyle(color: inkB)),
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
            child: Text(points, style: hand(26, color: inkA)),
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
