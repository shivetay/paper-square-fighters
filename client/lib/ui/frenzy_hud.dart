// Tryb Szał na ekranie meczu: licznik tapów na sekundę i napis czasu walki albo dogrywki.

/// Tapy gracza z ostatniej sekundy: licznik tapów/s pod przyciskiem TAP.
class TapRate {
  final _times = <int>[];

  void add(int nowMs) => _times.add(nowMs);

  /// Ile tapów w ostatniej sekundzie przed [nowMs].
  int perSecond(int nowMs) {
    _times.removeWhere((t) => nowMs - t >= 1000);
    return _times.length;
  }

  void clear() => _times.clear();
}

/// „1 tap/s”, „3 tapy/s”, „7 tapów/s”, z polską odmianą.
String tapRateText(int n) {
  final few = n % 10 >= 2 && n % 10 <= 4 && (n % 100 < 12 || n % 100 > 14);
  return '$n ${n == 1 ? 'tap' : few ? 'tapy' : 'tapów'}/s';
}

/// Napis czasu w pasku u góry: „0:25” w walce, „DOGRYWKA 0:12” w dogrywce.
String frenzyClock(int leftMs, {required bool overtime}) {
  final secs = (leftMs / 1000).ceil().clamp(0, 99).toString().padLeft(2, '0');
  return overtime ? 'DOGRYWKA 0:$secs' : '0:$secs';
}
