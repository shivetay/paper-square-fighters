// Wygląd zeszytu: kartka w kratkę z marginesem, odręczny font i ramki rysowane długopisem.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'palette.dart';
import 'surface.dart';

/// Odręczny font (Patrick Hand, licencja OFL w assets/fonts/OFL.txt).
const handFont = 'PatrickHand';

/// Odstęp kratki tła i położenie czerwonego marginesu (w dp).
const gridStep = 24.0;
const marginX = 40.0;

/// Tekst „pisany” odręcznym fontem.
TextStyle hand(double size, {required Color color}) =>
    TextStyle(fontFamily: handFont, fontSize: size, color: color, height: 1.1);

/// Tło całego ekranu, narysowane raz: treść ma własną warstwę, więc jej ruch go nie przerysowuje.
/// Dobiera też ikony paska systemowego do jasnego albo ciemnego tła.
class ScreenSurface extends StatelessWidget {
  const ScreenSurface({super.key, required this.painter, required this.child});

  final CustomPainter painter;
  final Widget child;

  static const _darkIcons =
      SystemUiOverlayStyle(statusBarBrightness: Brightness.light, statusBarIconBrightness: Brightness.dark);
  static const _lightIcons =
      SystemUiOverlayStyle(statusBarBrightness: Brightness.dark, statusBarIconBrightness: Brightness.light);

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: Theme.of(context).brightness == Brightness.dark ? _lightIcons : _darkIcons,
        child: CustomPaint(painter: painter, child: RepaintBoundary(child: child)),
      );
}

/// Tło zwykłego ekranu: kartka zeszytu (albo tablica motywu) w kratkę, z linią marginesu po lewej.
class PaperBackground extends StatelessWidget {
  const PaperBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ScreenSurface(painter: _PaperPainter(context.palette), child: child);
}

class _PaperPainter extends CustomPainter {
  const _PaperPainter(this.palette);

  final GamePalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    paintSurface(canvas, size, palette);
    canvas.clipRect((Offset.zero & size).deflate(palette.frame));
    _paintRuling(canvas, size, palette);
  }

  @override
  bool shouldRepaint(_PaperPainter old) => old.palette != palette;
}

/// Kratka co [gridStep] i podwójna linia marginesu.
void _paintRuling(Canvas canvas, Size size, GamePalette palette) {
  final grid = Paint()
    ..color = palette.gridLine
    ..strokeWidth = 1;
  for (var x = gridStep; x < size.width; x += gridStep) {
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
  }
  for (var y = gridStep; y < size.height; y += gridStep) {
    canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
  }
  final margin = Paint()
    ..color = palette.marginLine
    ..strokeWidth = 1.5;
  canvas.drawLine(const Offset(marginX, 0), Offset(marginX, size.height), margin);
  canvas.drawLine(const Offset(marginX + 3, 0), Offset(marginX + 3, size.height), margin);
}

/// Prostokąt „od ręki”: boki lekko falują, rogi minimalnie wychodzą poza obrys.
/// Ten sam [seed] daje zawsze ten sam kształt, więc ramka nie drga przy przerysowaniu.
Path wobblyRect(Rect r, int seed, {double amp = 1.4}) {
  final rng = Random(seed);
  double j() => (rng.nextDouble() * 2 - 1) * amp;
  final corners = [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft];
  final path = Path();
  for (var i = 0; i < 4; i++) {
    final a = corners[i] + Offset(j(), j());
    final b = corners[(i + 1) % 4] + Offset(j(), j());
    final mid = Offset.lerp(a, b, 0.5)! + Offset(j(), j());
    if (i == 0) path.moveTo(a.dx, a.dy);
    path.quadraticBezierTo(mid.dx, mid.dy, b.dx, b.dy);
  }
  path.close();
  return path;
}

/// Rysuje [path] do ułamka [p] jego długości, jak kreskę stawianą długopisem.
Path partialPath(Path path, double p) {
  final metrics = path.computeMetrics().toList();
  final total = metrics.fold<double>(0, (sum, m) => sum + m.length);
  var left = total * p.clamp(0.0, 1.0);
  final out = Path();
  for (final m in metrics) {
    if (left <= 0) break;
    out.addPath(m.extractPath(0, min(left, m.length)), Offset.zero);
    left -= m.length;
  }
  return out;
}

/// Owal „od ręki”, którym zakreśla się wybraną opcję. Linia nie domyka się idealnie.
Path wobblyOval(Rect r, int seed) {
  final rng = Random(seed);
  final c = r.center;
  final path = Path();
  const steps = 28;
  for (var i = 0; i <= steps + 3; i++) {
    final t = -pi / 2 + i / steps * 2 * pi;
    final k = 1 + (rng.nextDouble() * 2 - 1) * 0.04 + i * 0.004;
    final p = c + Offset(cos(t) * r.width / 2 * k, sin(t) * r.height / 2 * k);
    i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
  }
  return path;
}

/// Ramka narysowana długopisem z cieniem przesuniętym w prawo w dół.
class InkBoxPainter extends CustomPainter {
  const InkBoxPainter({required this.seed, required this.fill, required this.ink, this.shadow = 4});

  final int seed;
  final Color fill;
  final Color ink;
  final double shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(3);
    if (shadow > 0) {
      canvas.drawPath(wobblyRect(r.shift(Offset(shadow, shadow)), seed + 1),
          Paint()..color = ink.withValues(alpha: 0.85));
    }
    final outline = wobblyRect(r, seed);
    canvas.drawPath(outline, Paint()..color = fill);
    canvas.drawPath(
        outline,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeJoin = StrokeJoin.round
          ..color = ink);
  }

  @override
  bool shouldRepaint(InkBoxPainter old) =>
      old.seed != seed || old.fill != fill || old.ink != ink || old.shadow != shadow;
}

/// Przycisk w ramce z długopisu. Po wciśnięciu „wpada” w swój cień.
class InkButton extends StatefulWidget {
  const InkButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = false,
    this.width = 260,
    this.seed = 1,
  });

  final String label;
  final VoidCallback onPressed;

  /// Główna akcja ekranu: zakreślona żółtym markerem.
  final bool primary;
  final double width;
  final int seed;

  @override
  State<InkButton> createState() => _InkButtonState();
}

class _InkButtonState extends State<InkButton> {
  bool _down = false;

  void _press(bool down) => setState(() => _down = down);

  @override
  Widget build(BuildContext context) {
    const shadow = 4.0;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        onTap: widget.onPressed,
        child: SizedBox(
          width: widget.width,
          height: widget.primary ? 68 : 58,
          child: Transform.translate(
            offset: _down ? const Offset(shadow - 1, shadow - 1) : Offset.zero,
            child: CustomPaint(
              painter: InkBoxPainter(
                seed: widget.seed,
                fill: widget.primary ? context.palette.marker : context.palette.paper,
                ink: context.palette.inkA,
                shadow: _down ? 1 : shadow,
              ),
              // Napis zawsze w jednej linii: gdy się nie mieści (wąski przycisk, duży tekst), zmniejsza się.
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(widget.label, maxLines: 1, style: hand(widget.primary ? 32 : 26, color: widget.primary ? context.palette.onMarker : context.palette.inkA)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Wybór jednej z kilku opcji: wybrana jest zakreślona czerwonym owalem.
class CircledChoice<T> extends StatelessWidget {
  const CircledChoice(
      {super.key, required this.options, required this.value, required this.onChanged, this.icon, this.gap = 12});

  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  /// Odstęp podpisu od boków; mniejszy, gdy opcji jest dużo i mają zmieścić się w jednym wierszu.
  final double gap;

  /// Opcjonalny rysunek zamiast podpisu, np. twarz bota przy poziomie. Podpis zostaje dla czytnika ekranu.
  /// [selected] mówi, czy opcja jest wybrana.
  final Widget Function(T value, bool selected)? icon;

  Widget _option(BuildContext context, int i, T key, String label) {
    final selected = key == value;
    final draw = icon;
    return CustomPaint(
      foregroundPainter: selected ? _OvalPainter(seed: 7 + i, color: context.palette.inkB) : null,
      child: Padding(
        padding: draw == null ? EdgeInsets.symmetric(horizontal: gap, vertical: 10) : const EdgeInsets.all(8),
        child: draw == null ? Text(label, style: hand(22, color: selected ? context.palette.inkB : context.palette.pencil)) : draw(key, selected),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Wrap(
        alignment: WrapAlignment.center,
        children: [
          for (final (i, (key, label)) in options.indexed)
            Semantics(
              button: true,
              selected: key == value,
              label: label,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(key),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  child: _option(context, i, key, label),
                ),
              ),
            ),
        ],
      );
}

class _OvalPainter extends CustomPainter {
  const _OvalPainter({required this.seed, required this.color});

  final int seed;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
        wobblyOval((Offset.zero & size).deflate(2), seed),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = color);
  }

  @override
  bool shouldRepaint(_OvalPainter old) => old.seed != seed || old.color != color;
}

/// Odręczne podkreślenie: lekko falująca linia.
class ScribbleUnderline extends StatelessWidget {
  const ScribbleUnderline({super.key, required this.width});

  final double width;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(width, 12), painter: _UnderlinePainter(context.palette.inkB));
}

class _UnderlinePainter extends CustomPainter {
  const _UnderlinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = color;
    final w = size.width;
    final h = size.height;
    canvas.drawPath(
        Path()
          ..moveTo(0, h * 0.55)
          ..cubicTo(w * 0.3, h * 0.2, w * 0.6, h * 0.9, w, h * 0.35),
        paint);
    canvas.drawPath(
        Path()
          ..moveTo(w * 0.12, h * 0.95)
          ..quadraticBezierTo(w * 0.5, h * 0.6, w * 0.88, h * 0.85),
        paint..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_UnderlinePainter old) => old.color != color;
}

/// Tytuł „napisany” dwoma długopisami, z podkreśleniem.
class GameTitle extends StatelessWidget {
  const GameTitle({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        label: 'Paper Square Fighters',
        excludeSemantics: true,
        child: Transform.rotate(
          angle: -0.04,
          child: Column(
            children: [
              Text('Paper Square', style: hand(44, color: context.palette.inkA)),
              Text('FIGHTERS', style: hand(58, color: context.palette.inkB).copyWith(letterSpacing: 3, height: 0.95)),
              const ScribbleUnderline(width: 220),
            ],
          ),
        ),
      );
}

/// Komunikat na kartce wydartej z zeszytu. Zamyka się przyciskiem [button].
Future<void> showTornNote(BuildContext context,
        {required String title, required String message, String button = 'OK'}) =>
    showTornPage<void>(
      context,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: hand(30, color: context.palette.inkB)),
          const SizedBox(height: 8),
          Text(message, style: hand(22, color: context.palette.inkA)),
        ],
      ),
      buttons: [
        Builder(
          builder: (context) => InkButton(label: button, width: 120, seed: 19, onPressed: () => Navigator.pop(context)),
        ),
      ],
    );

/// Okno na kartce wydartej z zeszytu, lekko przekrzywionej. Zamyka się przyciskiem z [buttons]
/// (np. `Navigator.pop(context, wynik)`), nie dotknięciem obok. Z [allowBack] = false także nie cofnięciem.
/// Kartka mieści się w ekranie: przy niskim ekranie albo dużym tekście treść się przewija,
/// a przyciski zostają na dole kartki, zawsze widoczne.
/// [footer] stoi pod kartką, na dole ekranu; kartka nigdy na niego nie wchodzi.
Future<T?> showTornPage<T>(BuildContext context,
        {required Widget content,
        required List<Widget> buttons,
        double maxWidth = 300,
        bool allowBack = true,
        Widget? footer}) =>
    showDialog<T>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black38,
      builder: (context) => PopScope(
        canPop: allowBack,
        child: SafeArea(
          // Nad klawiaturą, gdy kartka ma pole tekstowe.
          minimum: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => Center(
                    child: Transform.rotate(
                      angle: -0.03,
                      child: ConstrainedBox(
                        // Zapas na cień i obrót kartki.
                        constraints:
                            BoxConstraints(maxWidth: min(maxWidth, box.maxWidth - 24), maxHeight: box.maxHeight - 24),
                        child: CustomPaint(
                          painter: TornPagePainter(seed: 5, palette: context.palette),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(marginX + 12, 30, 20, 14),
                            child: Material(
                              type: MaterialType.transparency,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Flexible(child: SingleChildScrollView(child: content)),
                                  const SizedBox(height: 14),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: Wrap(
                                      alignment: WrapAlignment.end,
                                      spacing: 10,
                                      runSpacing: 10,
                                      children: buttons,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (footer != null) footer,
            ],
          ),
        ),
      ),
    );

/// Kartka w kratkę z poszarpaną górną krawędzią (wydarta z zeszytu) i cieniem.
/// Treść zaczyna się za marginesem ([marginX]) i pod rozdarciem (ok. 30 dp od góry).
class TornPagePainter extends CustomPainter {
  const TornPagePainter({required this.seed, required this.palette});

  final int seed;
  final GamePalette palette;

  Path _outline(Size size) {
    final rng = Random(seed);
    const top = 14.0;
    final path = Path()..moveTo(0, size.height);
    path.lineTo(0, top + rng.nextDouble() * 6);
    // Poszarpana krawędź: drobne, nieregularne ząbki.
    for (var x = 0.0; x < size.width; x += 5 + rng.nextDouble() * 6) {
      path.lineTo(x, top - 6 + rng.nextDouble() * 12);
    }
    path
      ..lineTo(size.width, top + rng.nextDouble() * 6)
      ..lineTo(size.width, size.height)
      ..close();
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final outline = _outline(size);
    canvas.drawShadow(outline, Colors.black, 6, false);
    canvas.drawPath(outline, Paint()..color = palette.paper);
    canvas.save();
    canvas.clipPath(outline);
    _paintRuling(canvas, size, palette);
    canvas.restore();
    // Lekko szara linia wzdłuż rozdarcia, jak włókna papieru.
    canvas.drawPath(
        outline,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = palette.tornEdge);
  }

  @override
  bool shouldRepaint(TornPagePainter old) => old.seed != seed || old.palette != palette;
}
