// Kolory motywów gry. Motyw zmienia tło, kolory i materiał okien, przycisków, awatarów i rysunków (materials.dart),
// nigdy układ ani kształty.
// Widgety biorą paletę z `context.palette`, a painter dostaje ją w konstruktorze. Paleta jedzie w ThemeData,
// więc zmiana motywu przerysowuje także ekrany pod spodem, a podgląd to zwykły Theme z inną paletą.

import 'package:flutter/material.dart';

import '../net/cosmetics.dart';

@immutable
class GamePalette extends ThemeExtension<GamePalette> {
  const GamePalette({
    required this.theme,
    required this.paper,
    required this.inkA,
    required this.inkB,
    required this.danger,
    required this.text,
    required this.pencil,
    required this.marker,
    required this.onMarker,
    required this.noteRed,
    required this.highlight,
    required this.gridLine,
    required this.marginLine,
    required this.tapYellow,
    required this.tapGreen,
    required this.tapIdle,
    required this.gold,
    required this.combo4,
    required this.combo8,
    this.frame = 0,
  });

  final GameTheme theme;

  /// Tło ekranu i wypełnienie ramek, kartek i awatarów.
  final Color paper;

  /// Kolor gracza (zawsze niebieski) i rywala (czerwony, na cegle żółty).
  final Color inkA;
  final Color inkB;

  /// Usuwanie konta albo gracza z grupy. Taki jak [inkB], a na cegle pomarańczowy, żeby nie udawał żółtego rywala.
  final Color danger;

  /// Zwykły tekst i mocny obrys.
  final Color text;

  /// Podpisy i podpowiedzi.
  final Color pencil;

  /// Główna akcja: wypełnienie przycisku i napis na nim.
  final Color marker;
  final Color onMarker;

  /// Wyróżnione słowo na karteczce samouczka, czyli na [marker].
  final Color noteRed;

  /// Zakreślenie własnego wiersza w tabeli; tekst na nim to [inkA] i [pencil].
  final Color highlight;
  final Color gridLine;
  final Color marginLine;

  /// Kolory przycisku TAP; niebieski to [inkA].
  final Color tapYellow;
  final Color tapGreen;
  final Color tapIdle; // poza Momentem albo po tapie

  /// Okrąg Momentu za podwójną siłę.
  final Color gold;

  /// Kartonik Combo od ×4 i od ×8.
  final ({Color ink, Color fill}) combo4;
  final ({Color ink, Color fill}) combo8;

  /// Szerokość ramy przy krawędzi ekranu. Leży pod treścią i nie zmienia układu; linie tła kończą się przed nią.
  final double frame;

  @override
  GamePalette copyWith() => this;

  /// Motywy się nie mieszają: kolory pośrednie nie należą do żadnego z nich.
  @override
  GamePalette lerp(GamePalette? other, double t) => other == null || t < 0.5 ? this : other;
}

const _notebook = GamePalette(
  theme: GameTheme.notebook,
  paper: Color(0xFFFDFBF3),
  inkA: Color(0xFF1E4FD8),
  inkB: Color(0xFFD62828),
  danger: Color(0xFFD62828),
  text: Colors.black87,
  pencil: Color(0xFF5A5A5A),
  marker: Color(0xFFFFE36E),
  onMarker: Color(0xFF1E4FD8),
  noteRed: Color(0xFFB3161C), // ciemniejszy niż inkB, bo na żółtym potrzebuje 4,5:1
  highlight: Color.from(alpha: 0.8, red: 1, green: 0xE3 / 255, blue: 0x6E / 255), // marker, przez który widać kratkę
  gridLine: Color(0xFFBCD6EE),
  marginLine: Color(0xFFE88C8C),
  tapYellow: Color(0xFFF2C230),
  tapGreen: Color(0xFF2E9E4F),
  tapIdle: Color(0xFF8FA3CF),
  gold: Color(0xFFB8860B),
  combo4: (ink: Color(0xFF7B2CBF), fill: Color(0xFFF1E4FB)),
  combo8: (ink: Color(0xFF9A4A00), fill: Color(0xFFFFE36E)),
);

const _chalkboard = GamePalette(
  theme: GameTheme.chalkboard,
  paper: Color(0xFF2C483B),
  inkA: Color(0xFF7CCBFF),
  inkB: Color(0xFFFFA89B),
  danger: Color(0xFFFFA89B),
  text: Color(0xFFF2F5EF),
  pencil: Color(0xFFCBD6CF),
  marker: Color(0xFFF5E07C),
  onMarker: Color(0xFF1F3329),
  noteRed: Color(0xFF9E1218),
  highlight: Color(0x15F5E07C),
  gridLine: Color(0x29FFFFFF),
  marginLine: Color(0x66FFA89B),
  tapYellow: Color(0xFFF5D04C),
  tapGreen: Color(0xFF86E095),
  tapIdle: Color(0xFF8FA79B),
  gold: Color(0xFFFFC94A),
  combo4: (ink: Color(0xFFE2C2FF), fill: Color(0xFF2C483B)),
  combo8: (ink: Color(0xFFFFC46B), fill: Color(0xFF2C483B)),
  frame: 5,
);

const _wood = GamePalette(
  theme: GameTheme.wood,
  paper: Color(0xFFF6E3BF), // jaśniejsze niż deski, żeby ramki i kartki się od nich odcinały
  inkA: Color(0xFF0C389B),
  inkB: Color(0xFF8A0F0F),
  danger: Color(0xFF8A0F0F),
  text: Color(0xFF2B1808),
  pencil: Color(0xFF553417),
  marker: Color(0xFFF4CE55),
  onMarker: Color(0xFF0C389B),
  noteRed: Color(0xFF8A0F0F),
  highlight: Color(0x99F4CE55),
  gridLine: Color(0x52693C14),
  marginLine: Color(0x668A3A1E),
  tapYellow: Color(0xFFF9D548),
  tapGreen: Color(0xFF2B8A3E),
  tapIdle: Color(0xFF8B7355),
  gold: Color(0xFFA84300),
  combo4: (ink: Color(0xFF5B1A93), fill: Color(0xFFF6E3BF)),
  combo8: (ink: Color(0xFF7A3600), fill: Color(0xFFF4CE55)),
);

const _brick = GamePalette(
  theme: GameTheme.brick,
  paper: Color(0xFF252324), // gładkie i ciemniejsze niż cegły, żeby tekst nie leżał na fugach
  inkA: Color(0xFF7CCBFF),
  inkB: Color(0xFFFFD95A), // żółta kreda, bo czerwona zlewa się z cegłą
  danger: Color(0xFFFFA45C),
  text: Color(0xFFF7F1EB),
  pencil: Color(0xFFDDD2CB),
  marker: Color(0xFFF1E9DC),
  onMarker: Color(0xFF2B1A15),
  noteRed: Color(0xFFA8141A),
  highlight: Color(0x801C5A96),
  gridLine: Color(0x3DFFFFFF),
  marginLine: Color(0x59EBCB6B),
  tapYellow: Color(0xFFF5D04C),
  tapGreen: Color(0xFF86E095),
  tapIdle: Color(0xFF9A8780),
  gold: Color(0xFFFFC94A),
  combo4: (ink: Color(0xFFE2C2FF), fill: Color(0xFF252324)),
  combo8: (ink: Color(0xFFFFA45C), fill: Color(0xFF252324)),
);

GamePalette paletteOf(GameTheme theme) => switch (theme) {
      GameTheme.notebook => _notebook,
      GameTheme.chalkboard => _chalkboard,
      GameTheme.wood => _wood,
      GameTheme.brick => _brick,
    };

final _themes = {
  for (final t in GameTheme.values)
    t: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: paletteOf(t).inkA,
        brightness: ThemeData.estimateBrightnessForColor(paletteOf(t).paper),
        // Domyślna linia błędu pod polem tekstowym jest łososiowa i zlewa się z cegłą.
        error: t == GameTheme.brick ? paletteOf(t).inkB : null,
      ),
      scaffoldBackgroundColor: paletteOf(t).paper,
      extensions: [paletteOf(t)],
    ),
};

/// Motyw Material z paletą gry: kursor, pola tekstowe i przełączniki dobierają się do jasnego albo ciemnego tła.
ThemeData gameThemeData(GameTheme theme) => _themes[theme]!;

extension PaletteContext on BuildContext {
  GamePalette get palette => Theme.of(this).extension<GamePalette>() ?? _notebook;
}
