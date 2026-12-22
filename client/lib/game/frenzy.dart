// Tryb Szał: port server/src/frenzy.ts (ADR 0009 i 0020). Używany w treningu offline; online liczy serwer.

import 'board.dart';
import 'moment.dart' show rng;

const frenzyFightMs = 30000;

/// Dogrywka tylko przy remisie w kratkach po walce.
const frenzyOvertimeMs = 15000;

/// Ile kratek daje tap w dogrywce.
const frenzyOvertimeCells = 2;

/// Tempo bota Szału w tapach na sekundę; te same wartości co FRENZY_BOT_TAPS_PER_S na serwerze.
const frenzyBotTapsPerS = {'easy': 5, 'normal': 7, 'hard': 9};

/// Długość ticku: serwer rozlicza tapy 10 razy na sekundę.
const frenzyTickMs = 100;

/// Strona, która zaczyna rozliczanie tapów w ticku. Mniej tapów zaczyna; przy równej liczbie
/// stronę wybiera rng(ziarno meczu + numer ticku), jak na serwerze.
int frenzyFirst(int seed, int tick, int tapsA, int tapsB) {
  if (tapsA != tapsB) return tapsA < tapsB ? playerA : playerB;
  return rng((seed + tick) & 0xffffffff)() < 0.5 ? playerA : playerB;
}

/// Czy gracze już się spotkali. Włącza się raz, gdy znika ostatnia pusta kratka, i zostaje do końca
/// meczu: kratki odcięte przez szpicę są puste, ale nie cofają meczu do wypełniania.
class Clash {
  bool on = false;
}

/// Jedna kratka z tapu: przed spotkaniem pusta, rzędami od bazy, po spotkaniu szpica.
/// Gracz odcięty od ostatnich pustych kratek też już pcha szpicę, żeby tap nie przepadł.
void _frenzyCell(Board b, int side, Clash clash) {
  if (clash.on || !b.grow(side)) b.claimSpike(side);
  if (!b.cells.contains(empty)) clash.on = true;
}

/// Rozlicza tapy obu graczy z jednego ticku: naprzemiennie od [first], każdy tap to jedna kratka
/// (w dogrywce dwie). Zmienia planszę i [clash]. Nokaut przerywa rozliczanie: dalsze tapy przepadają.
void frenzyTick(Board b, int tapsA, int tapsB, int first, {required bool overtime, required Clash clash}) {
  final left = {playerA: tapsA, playerB: tapsB};
  final perTap = overtime ? frenzyOvertimeCells : 1;
  var side = first;
  while (left[playerA]! > 0 || left[playerB]! > 0) {
    if (left[side]! > 0) {
      left[side] = left[side]! - 1;
      for (var k = 0; k < perTap; k++) {
        _frenzyCell(b, side, clash);
        if (b.isKnockedOut(opponentOf(side))) return;
      }
    }
    side = opponentOf(side);
  }
}

/// Stan meczu po ticku: koniec ([winner] 0 = remis, [reason] `ko` / `cells` / `draw`) albo start dogrywki.
class FrenzyVerdict {
  const FrenzyVerdict(this.winner, this.reason);

  static const overtime = FrenzyVerdict(0, 'overtime');

  final int winner;
  final String reason;

  @override
  bool operator ==(Object other) => other is FrenzyVerdict && other.winner == winner && other.reason == reason;

  @override
  int get hashCode => Object.hash(winner, reason);

  @override
  String toString() => 'FrenzyVerdict($winner, $reason)';
}

/// [elapsedMs]: czas bieżącej fazy (walki albo dogrywki). null = gramy dalej.
FrenzyVerdict? frenzyVerdict(Board b, {required bool overtime, required int elapsedMs}) {
  for (final side in [playerA, playerB]) {
    if (b.isKnockedOut(side)) return FrenzyVerdict(opponentOf(side), 'ko');
  }
  if (elapsedMs < (overtime ? frenzyOvertimeMs : frenzyFightMs)) return null;
  final a = b.score(playerA), bb = b.score(playerB);
  if (a != bb) return FrenzyVerdict(a > bb ? playerA : playerB, 'cells');
  return overtime ? const FrenzyVerdict(0, 'draw') : FrenzyVerdict.overtime;
}

/// Bot Szału: ile tapów w ticku o długości [tickMs] przy tempie [tapsPerS], z rozrzutem ±20%.
/// [carry]: ułamek tapu z poprzednich ticków. [r] zwraca liczbę z [0, 1).
({int taps, double carry}) frenzyBotTaps(double carry, num tapsPerS, int tickMs, double Function() r) {
  final acc = carry + tapsPerS * tickMs / 1000 * (0.8 + 0.4 * r());
  final taps = acc.floor();
  return (taps: taps, carry: acc - taps);
}

/// Mecz Szału offline: gracz (A) kontra bot (B), krok po kroku co [frenzyTickMs] czasu walki.
/// Odliczanie przed walką prowadzi ekran.
class FrenzyMatch {
  FrenzyMatch({required this.seed, required this.botTapsPerS, required this.random});

  final int seed;
  final num botTapsPerS;
  final double Function() random;
  final board = Board();
  final _clash = Clash();

  bool overtime = false;
  FrenzyVerdict? result;

  int _tick = 0; // ticki od startu walki
  int _phaseTick = 0; // ticki od startu walki albo dogrywki
  int _pending = 0;
  double _botCarry = 0;

  /// Czas bieżącej fazy w ms.
  int get phaseMs => _phaseTick * frenzyTickMs;

  /// Czas walki (od startu, łącznie z dogrywką), w którym przypada następny tick.
  int get nextTickMs => _tick * frenzyTickMs;

  /// Tap gracza: liczy się w najbliższym ticku, po końcu meczu nie.
  void tap() {
    if (result == null) _pending++;
  }

  /// Jeden tick walki: rozliczenie tapów obu stron i sprawdzenie końca (jak loopFrenzy na serwerze).
  void step() {
    if (result != null) return;
    final bot = frenzyBotTaps(_botCarry, botTapsPerS, frenzyTickMs, random);
    _botCarry = bot.carry;
    final mine = _pending;
    _pending = 0;
    frenzyTick(board, mine, bot.taps, frenzyFirst(seed, _tick, mine, bot.taps), overtime: overtime, clash: _clash);
    final v = frenzyVerdict(board, overtime: overtime, elapsedMs: phaseMs);
    if (v == FrenzyVerdict.overtime) {
      overtime = true;
      _phaseTick = 0;
    } else if (v != null) {
      result = v;
    }
    _tick++;
    _phaseTick++;
  }
}
