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

  /// Czy kratka sąsiaduje z kratką gracza [p]. Bez tworzenia obiektów, bo wybór kratki pyta o każde pole planszy,
  /// a w Combo jeden Moment zamalowuje kilkaset kratek w jednej klatce.
  bool _touches(int x, int y, int p) {
    final i = y * w + x;
    return (y > 0 && cells[i - w] == p) ||
        (y < h - 1 && cells[i + w] == p) ||
        (x > 0 && cells[i - 1] == p) ||
        (x < w - 1 && cells[i + 1] == p);
  }

  /// Ustawia kratkę wprost: klient online odtwarza planszę z różnic przysłanych przez serwer.
  void setCell(int x, int y, int owner) => _set(Point(x, y), owner);

  /// [attack] = true: kratki przeciwnika mają pierwszeństwo (wygrany Moment).
  /// [attack] = false: tylko puste kratki, rzędami od własnej bazy, w rzędzie od środka
  /// (wzrost automatyczny w Momencie, wypełnianie w Szale).
  Point<int>? pickTarget(int p, {bool attack = true}) {
    final opp = opponentOf(p);
    final ob = bases[opp]!;
    final mid = w ~/ 2;
    Point<int>? best;
    List<int>? bestKey;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final owner = cells[y * w + x];
        if (owner == p) continue;
        if (!attack && owner != empty) continue;
        if (!_touches(x, y, p) || _isBase(Point(x, y))) continue;
        final pb = bases[p]!;
        final side = p == playerA ? x : w - 1 - x;
        final key = attack
            ? [owner == opp ? 0 : 1, (x - ob.x).abs() + (y - ob.y).abs(), (x - mid).abs(), side]
            : [(y - pb.y).abs(), (x - mid).abs(), side]; // wzrost rzędami od bazy, od środka na boki (ADR 0008)
        if (bestKey == null || _lexLess(key, bestKey)) {
          best = Point(x, y);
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

  /// Jedna pusta kratka: wzrost automatyczny (Moment) albo tap przy wypełnianiu kartki (Szał).
  bool grow(int p) => claim(p, attack: false);

  /// Kratki, którymi szpica gracza [p] otacza bazę przeciwnika, po kolei: obok czubka i obok bazy,
  /// najpierw z lewej (z perspektywy gracza), potem z prawej.
  List<Point<int>> _siege(int p) {
    final to = bases[opponentOf(p)]!;
    final dir = to.y < bases[p]!.y ? -1 : 1;
    return [
      for (final x in [to.x + dir, to.x - dir])
        for (final y in [to.y - dir, to.y]) Point(x, y),
    ];
  }

  /// Szpica w Szale (ADR 0020), przeciąganie liny: tap gracza [p] przesuwa front w środkowej kolumnie
  /// o jedną kratkę w stronę bazy przeciwnika, a pod bazą zajmuje kolejną kratkę wokół niej. Obie szpice
  /// idą tą samą drogą, więc gdy rywal otacza bazę gracza [p], tap najpierw odbiera ostatnią z tych kratek.
  /// Ta sama reguła co `claimSpike` w server/src/board.ts.
  void claimSpike(int p) {
    final opp = opponentOf(p);
    final lost = _siege(opp).where((c) => get(c) == opp).lastOrNull;
    if (lost != null) return _claimAt(p, lost);
    final from = bases[p]!;
    final to = bases[opp]!;
    final dir = to.y < from.y ? -1 : 1;
    for (var y = from.y + dir; y != to.y; y += dir) {
      final c = Point(from.x, y);
      if (get(c) != p) return _claimAt(p, c);
    }
    final next = _siege(p).where((c) => get(c) != p).firstOrNull;
    if (next != null) _claimAt(p, next);
  }

  /// Następna kratka piramidy pod czubkiem [tip], od podstawy. Najmniejsza suma rzędu od własnej bazy
  /// i odległości od kolumny czubka, potem kratka przeciwnika przed pustą, bliżej środka, lewa przed prawą.
  /// Ta sama reguła co `pickSlope` w server/src/board.ts (ADR 0008).
  Point<int>? pickSlope(int p, Point<int> tip) {
    final opp = opponentOf(p);
    final py = bases[p]!.y;
    final mid = w ~/ 2;
    Point<int>? best;
    List<int>? bestKey;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final owner = cells[y * w + x];
        if (owner == p) continue;
        if (!_touches(x, y, p) || _isBase(Point(x, y))) continue;
        final side = p == playerA ? x : w - 1 - x;
        final key = [
          (y - py).abs() + (x - tip.x).abs(),
          owner == opp ? 0 : 1,
          (x - mid).abs(),
          side,
        ];
        if (bestKey == null || _lexLess(key, bestKey)) {
          best = Point(x, y);
          bestKey = key;
        }
      }
    }
    return best;
  }

  /// Wygrany Moment (i bonus): gracz [p] przesuwa czubek o ⌈2n/3⌉ kratek do przodu według reguły ataku
  /// (PERFEKT 4, DOBRZE 2, OK 2), a potem zamalowuje całą piramidę pod czubkiem: każdą kratkę, dla której
  /// rząd od własnej bazy + odległość od kolumny czubka jest mniejsza niż rząd czubka. Zwraca liczbę
  /// zamalowanych kratek. Ta sama reguła co `claimMany` w server/src/board.ts (ADR 0008).
  int claimMany(int p, int n) {
    var gained = 0;
    Point<int>? tip;
    final forward = (2 * n + 2) ~/ 3;
    for (var i = 0; i < forward; i++) {
      final t = pickTarget(p);
      if (t == null) break;
      tip = t;
      _claimAt(p, t);
      gained++;
    }
    if (tip == null) return gained;
    final py = bases[p]!.y;
    final top = (tip.y - py).abs();
    for (;;) {
      final c = pickSlope(p, tip);
      if (c == null || (c.y - py).abs() + (c.x - tip.x).abs() >= top) break;
      _claimAt(p, c);
      gained++;
    }
    return gained;
  }

  /// Gracz [p] zajmuje jedną kratkę. Zwraca true, jeśli coś się zmieniło.
  bool claim(int p, {bool attack = true}) {
    final t = pickTarget(p, attack: attack);
    if (t == null) return false;
    _claimAt(p, t);
    return true;
  }

  void _claimAt(int p, Point<int> t) {
    final opp = opponentOf(p);
    final wasOpp = get(t) == opp;
    _set(t, p);
    if (wasOpp) {
      for (final c in _cutOff(opp)) {
        _set(c, empty);
      }
    }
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
