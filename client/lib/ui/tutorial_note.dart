// Karteczki samouczka (ADR 0028): żółta karteczka przyklejona taśmą. Z przyciskiem zatrzymuje mecz z botem,
// bez przycisku tylko podpowiada i sama znika.

import 'package:flutter/material.dart';

import '../feedback/settings.dart';
import '../game/moment.dart';
import '../net/cosmetics.dart';
import '../net/nakama_service.dart' show GameMode;
import 'board_view.dart';
import 'match_hud.dart';
import 'materials.dart';
import 'notebook.dart';
import 'palette.dart';
import 'pens.dart';

/// Karteczka przed odliczaniem: najpierw o trybie, w następnym meczu o nokaucie. null = obie już widziane.
TutorialNote? startNote(TutorialNote mode) =>
    [mode, TutorialNote.ko].where((n) => !gameSettings.noteSeen(n)).firstOrNull;

/// Zdanie na kartce wyniku po ostatnim meczu rozgrzewki.
const warmupDoneLine = 'You’re ready! Real players next.';

/// Jak długo podpowiedź po pierwszym tapie zostaje na ekranie.
const tapTipMs = 3000;

const noTapTip = 'No tap!\nTap when the ring touches the button.';
const tooLateTip = 'Too late!\nWait for the ring to touch the button.';
const _tooEarlyTip = 'Too early!\nWait for the ring to touch the button.';

/// Podpowiedź po objaśnionym Momencie. null = obaj trafili co do milisekundy tak samo, nie ma czego tłumaczyć.
String? tapTip(MomentSpec m, int? tap, {required bool? iWon}) {
  if (tap == null) return noTapTip;
  if (power[gradeTap(m, tap).grade] == 0) return tap < m.perfectAt ? _tooEarlyTip : tooLateTip;
  return switch (iWon) {
    true => 'Nice! The closer tap takes the squares.',
    false => 'The bot was closer. The closer tap takes the squares.',
    null => null,
  };
}

/// Treść karteczki; słowo w gwiazdkach jest wyróżnione.
String _noteText(TutorialNote note, GamePalette palette, String rival) => switch (note) {
      TutorialNote.moment =>
        'You are blue.\nYour squares grow on their own. Have more than $rival after 30\u00A0s to win.',
      TutorialNote.frenzy => 'No waiting here.\nTap as *fast* as you can!',
      TutorialNote.combo => '*PERFECT* taps in a row multiply your squares:\n×2, ×4, ×8!',
      TutorialNote.ko =>
        'Surround the ${palette.theme == GameTheme.brick ? 'yellow' : 'red'} base and you win at once!',
      TutorialNote.ring => 'The ring is closing in.\nTap *once*, exactly when it touches the button.',
      TutorialNote.last => 'Last one\ncounts double!',
    };

/// Karteczka [note]. Bez [onClose] nie ma przycisku. [tailRight]: odległość ogonka od prawego boku.
class TutorialCard extends StatelessWidget {
  const TutorialCard(this.note, {super.key, this.rival = 'the bot', this.onClose, this.tailRight});

  final TutorialNote note;
  final String rival;
  final VoidCallback? onClose;
  final double? tailRight;

  @override
  Widget build(BuildContext context) => StickyNote(
        _noteText(note, context.palette, rival),
        picture: note == TutorialNote.ko ? const _KoPicture() : null,
        button: note == TutorialNote.ring ? 'Got it' : 'Let’s go',
        onButton: onClose,
        tailRight: tailRight,
      );
}

class StickyNote extends StatelessWidget {
  const StickyNote(this.text, {super.key, this.picture, this.button = '', this.onButton, this.tailRight});

  final String text;
  final Widget? picture;
  final String button;
  final VoidCallback? onButton;
  final double? tailRight;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Transform.rotate(
      angle: -0.02,
      child: CustomPaint(
        painter: _StickyPainter(palette: p, tailRight: tailRight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 14),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Na niskim ekranie przewija się tekst, a przycisk zostaje widoczny.
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        Semantics(
                          liveRegion: true,
                          child: Text.rich(
                            TextSpan(children: [
                              for (final (i, part) in text.split('*').indexed)
                                TextSpan(text: part, style: i.isOdd ? TextStyle(color: p.noteRed) : null),
                            ]),
                            textAlign: TextAlign.center,
                            style: hand(24, color: p.onMarker),
                          ),
                        ),
                        if (picture case final drawing?) ...[const SizedBox(height: 10), drawing],
                      ],
                    ),
                  ),
                ),
                if (onButton case final press?) ...[
                  const SizedBox(height: 10),
                  InkButton(label: button, width: 132, seed: 53, onPressed: press),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StickyPainter extends CustomPainter {
  const _StickyPainter({required this.palette, required this.tailRight});

  final GamePalette palette;
  final double? tailRight;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawPath(wobblyRect(r.shift(const Offset(3, 5)), 61), Paint()..color = Colors.black.withValues(alpha: 0.25));
    var shape = wobblyRect(r, 62);
    if (tailRight case final right?) {
      final x = size.width - right;
      final tail = Path()
        ..moveTo(x - 13, size.height - 4)
        ..lineTo(x, size.height + 20)
        ..lineTo(x + 13, size.height - 4)
        ..close();
      shape = Path.combine(PathOperation.union, shape, tail);
    }
    palette.material.fill(canvas, shape, palette.marker, seed: 62);
    // Taśma klejąca na górnej krawędzi.
    final tape = Rect.fromCenter(center: Offset.zero, width: 68, height: 20);
    canvas
      ..save()
      ..translate(size.width / 2, 0)
      ..rotate(-0.05)
      ..drawRect(tape, Paint()..color = Colors.white.withValues(alpha: 0.72))
      ..drawRect(
          tape,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.6
            ..color = Colors.black26)
      ..restore();
  }

  @override
  bool shouldRepaint(_StickyPainter old) => old.palette != palette || old.tailRight != tailRight;
}

/// Baza rywala otoczona trzema kratkami gracza i podpis „KO!”.
class _KoPicture extends StatelessWidget {
  const _KoPicture();

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(size: const Size(90, 64), painter: _KoPainter(context.palette)),
            const SizedBox(width: 16),
            Text('KO!', style: hand(32, color: context.palette.noteRed)),
          ],
        ),
      );
}

class _KoPainter extends CustomPainter {
  const _KoPainter(this.palette);

  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    // Jasna kreda ciemnych motywów zlałaby się z karteczką, więc dostaje kawałek tablicy.
    if (ThemeData.estimateBrightnessForColor(palette.paper) == Brightness.dark) {
      canvas.drawPath(wobblyRect(Offset.zero & size, 63), Paint()..color = palette.paper);
    }
    const cell = 26.0;
    Rect at(int x, int y) => Rect.fromLTWH(6 + x * cell, 6 + y * cell, cell, cell);
    for (final (x, y) in const [(0, 0), (2, 0), (1, 1)]) {
      cellDoodle(CellPen.hatch, at(x, y), 5 + x).paint(canvas, palette.inkA);
    }
    paintBase(canvas, at(1, 0), palette.inkB, 3, palette);
  }

  @override
  bool shouldRepaint(_KoPainter old) => old.palette != palette;
}

/// Pauza meczu z botem: ekran przygasa i nie przyjmuje dotyku, dopóki gracz nie zamknie karteczki.
/// Kładzie się na [MatchLayout]. Z [tapSize] pole TAP zostaje odsłonięte, a karteczka wskazuje je ogonkiem.
class TutorialPause extends StatelessWidget {
  const TutorialPause(this.note, {super.key, required this.onClose, this.tapSize});

  final TutorialNote note;
  final VoidCallback onClose;
  final double? tapSize;

  static const _side = 16.0;

  @override
  Widget build(BuildContext context) {
    final tap = tapSize;
    return BlockSemantics(
      child: Listener(
        behavior: HitTestBehavior.opaque,
        child: CustomPaint(
          painter: _DimPainter(tap),
          child: Padding(
            padding: EdgeInsets.fromLTRB(_side, 14, _side, tap == null ? 14 : tapInset.bottom + tap + 24),
            child: Align(
              alignment: tap == null ? Alignment.center : Alignment.bottomRight,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: TutorialCard(note,
                    onClose: onClose, tailRight: tap == null ? null : tapInset.right + tap / 2 - _side),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DimPainter extends CustomPainter {
  const _DimPainter(this.tapSize);

  final double? tapSize;

  @override
  void paint(Canvas canvas, Size size) {
    // Z zapasem, bo pauza leży w SafeArea, a przygasa cały ekran.
    final dim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect((Offset.zero & size).inflate(200));
    if (tapSize case final tap?) {
      final center = Offset(size.width - tapInset.right - tap / 2, size.height - tapInset.bottom - tap / 2);
      dim.addOval(Rect.fromCircle(center: center, radius: tap / 2 + 2));
    }
    canvas.drawPath(dim, Paint()..color = Colors.black38);
  }

  @override
  bool shouldRepaint(_DimPainter old) => old.tapSize != tapSize;
}

List<TutorialNote> _unseenNotes(GameMode mode) => switch (mode) {
      GameMode.moment => const [TutorialNote.moment, TutorialNote.ring],
      GameMode.frenzy => const [TutorialNote.frenzy],
      GameMode.combo => const [TutorialNote.combo, TutorialNote.ring],
    }.where((n) => !gameSettings.noteSeen(n)).toList();

/// Czy przed meczem online w trybie [mode] są jeszcze karteczki do pokazania.
bool modeNotesLeft(GameMode mode) => _unseenNotes(mode).isNotEmpty;

/// Karteczki trybu [mode] przed meczem online: na serwerze nie da się go zatrzymać. Zwraca false, gdy gracz się cofnął.
Future<bool> showModeNotes(BuildContext context, GameMode mode) async {
  for (final note in _unseenNotes(mode)) {
    if (!context.mounted || !await showTutorialNote(context, note)) return false;
  }
  return true;
}

/// Karteczka przed meczem online. Zwraca false, gdy gracz się cofnął.
Future<bool> showTutorialNote(BuildContext context, TutorialNote note) async {
  final read = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black38,
    builder: (context) => SafeArea(
      minimum: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: TutorialCard(note, rival: 'your rival', onClose: () => Navigator.pop(context, true)),
        ),
      ),
    ),
  );
  if (read != true) return false;
  await gameSettings.markNote(note);
  return true;
}
