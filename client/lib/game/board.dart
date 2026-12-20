// Logika planszy w Dart: port server/src/board.ts.
// Używana w trybie treningowym (offline, z botem). W meczu online liczy serwer.

import 'dart:math';

const int empty = 0;
const int playerA = 1; // baza na dole
const int playerB = 2; // baza na górze

int opponentOf(int p) => p == playerA ? playerB : playerA;

class Board {
  // 13 × 18: blisko proporcji A4 (1 : 1,385 przy 1 : 1,414); nieparzysta szerokość, żeby bazy stały na środku.
  Board({this.w = 13, this.h = 18}) : cells = List.filled(w * h, empty) {
    final mid = w ~/ 2;
    bases = {playerA: Point(mid, h - 1), playerB: Point(mid, 0)};
    _set(bases[playerA]!, playerA);
    _set(bases[playerB]!, playerB);
  }

  final int w;
  final int h;
  final List<int> cells;
  late final Map<int, Point<int>> bases;

  static const _dirs = [Point(0, -1), Point(0, 1), Point(-1, 0), Point(1, 0)];

  int get(Point<int> c) => cells[c.y * w + c.x];
  void _set(Point<int> c, int o) => cells[c.y * w + c.x] = o;
  bool _inside(Point<int> c) => c.x >= 0 && c.y >= 0 && c.x < w && c.y < h;
  Iterable<Point<int>> _neighbours(Point<int> c) =>
      _dirs.map((d) => Point(c.x + d.x, c.y + d.y)).where(_inside);
  bool _isBase(Point<int> c) => bases.values.contains(c);

  /// Ustawia kratkę wprost: klient online odtwarza planszę z różnic przysłanych przez serwer.
  void setCell(int x, int y, int owner) => _set(Point(x, y), owner);

  /// [attack] = true: kratki przeciwnika mają pierwszeństwo (wygrany Moment, Szał).
  /// [attack] = false: tylko puste kratki, najbliżej własnej bazy (wzrost automatyczny).
  Point<int>? pickTarget(int p, {bool attack = true}) {
    final opp = opponentOf(p);
    final ob = bases[opp]!;
    final mid = w ~/ 2;
    Point<int>? best;
    List<int>? bestKey;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final c = Point(x, y);
        final owner = get(c);
        if (owner == p || _isBase(c)) continue;
        if (!attack && owner != empty) continue;
        if (!_neighbours(c).any((n) => get(n) == p)) continue;
        final pb = bases[p]!;
        final side = p == playerA ? x : w - 1 - x;
        final key = attack
            ? [owner == opp ? 0 : 1, (x - ob.x).abs() + (y - ob.y).abs(), (x - mid).abs(), side]
            : [(x - pb.x).abs() + (y - pb.y).abs(), (x - mid).abs(), side];
        if (bestKey == null || _lexLess(key, bestKey)) {
          best = c;
          bestKey = key;
        }
      }
    }
    return best;
  }

  static bool _lexLess(List<int> a, List<int> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return a[i] < b[i];
    }
    return false;
  }

  /// Wzrost automatyczny (tryb Moment): jedna pusta kratka.
  bool grow(int p) => claim(p, attack: false);

  /// Gracz [p] zajmuje [n] kratek, atakując front.
  void claimMany(int p, int n) {
    for (var i = 0; i < n; i++) {
      claim(p);
    }
  }

  /// Gracz [p] zajmuje jedną kratkę. Zwraca true, jeśli coś się zmieniło.
  bool claim(int p, {bool attack = true}) {
    final t = pickTarget(p, attack: attack);
    if (t == null) return false;
    final opp = opponentOf(p);
    final wasOpp = get(t) == opp;
    _set(t, p);
    if (wasOpp) {
      for (final c in _cutOff(opp)) {
        _set(c, empty);
      }
    }
    return true;
  }

  List<Point<int>> _cutOff(int p) {
    final seen = <Point<int>>{bases[p]!};
    final stack = [bases[p]!];
    while (stack.isNotEmpty) {
      final c = stack.removeLast();
      for (final n in _neighbours(c)) {
        if (!seen.contains(n) && get(n) == p) {
          seen.add(n);
          stack.add(n);
        }
      }
    }
    final lost = <Point<int>>[];
    for (var i = 0; i < cells.length; i++) {
      final c = Point(i % w, i ~/ w);
      if (cells[i] == p && !seen.contains(c)) lost.add(c);
    }
    return lost;
  }

  bool isKnockedOut(int p) {
    final opp = opponentOf(p);
    return _neighbours(bases[p]!).every((n) => get(n) == opp);
  }

  int score(int p) => cells.where((o) => o == p).length;
}
