// Tryb Combo: port server/src/combo.ts (ADR 0019). Używany w treningu offline; online liczy serwer.

import 'dart:math';

import 'board.dart';
import 'moment.dart';

/// Wzrost automatyczny w Combo: dwa razy szybszy niż w Momencie, bo plansza jest dwa razy większa.
const comboGrowthEveryMs = 300;
const _maxMultiplier = 8;

/// 19 × 26: proporcje kartki jak w 13 × 18, nieparzysta szerokość, żeby bazy stały na środku.
Board comboBoard() => Board(w: 19, h: 26);

/// Seria gracza po Momencie: PERFECT ją wydłuża (także przegrany), każda inna ocena zeruje.
int comboStreak(int streak, Grade grade) => grade == Grade.perfect ? streak + 1 : 0;

/// Mnożnik, który dostanie następny PERFECT gracza z serią [streak]: 1, 2, 4, 8 i dalej 8.
int comboNext(int streak) => min(_maxMultiplier, 1 << min(streak, 30));

/// Rozstrzyga Moment w Combo. [streaks]: serie (A, B) przed Momentem; zwraca też serie po nim.
({MomentOutcome outcome, (int, int) streaks}) resolveCombo(MomentSpec m, TapResult a, TapResult b, (int, int) streaks) {
  final out = resolveMoment(m, a, b);
  // Mnożnik tylko dla kratek zwycięzcy, który trafił PERFECT; bonus za falstart zostaje bez mnożnika.
  final multiplier = switch (out.winner) {
    0 when a.grade == Grade.perfect => comboNext(streaks.$1),
    1 when b.grade == Grade.perfect => comboNext(streaks.$2),
    _ => 1,
  };
  return (
    outcome: MomentOutcome(out.winner, out.cells * multiplier, out.bonus),
    streaks: (comboStreak(streaks.$1, a.grade), comboStreak(streaks.$2, b.grade)),
  );
}

/// Harmonogram jak w Momencie, ale ostatni Moment ma zwykłą siłę: mnoży tylko seria.
List<MomentSpec> comboSchedule(Random r) =>
    [for (final m in schedule(r)) MomentSpec(id: m.id, startAt: m.startAt, perfectAt: m.perfectAt)];
