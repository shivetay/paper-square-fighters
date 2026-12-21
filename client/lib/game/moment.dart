// Tryb Moment: ocena tapu i rozstrzyganie. Port server/src/moment.ts.

import 'dart:math';

enum Grade { perfect, good, ok, miss, falstart }

const perfectMs = 40;
const goodMs = 100;
const okMs = 200;
const falstartMs = 400;
const falstartBonus = 1;

const power = {Grade.perfect: 5, Grade.good: 3, Grade.ok: 2, Grade.miss: 0, Grade.falstart: 0};
const _rank = {Grade.perfect: 4, Grade.good: 3, Grade.ok: 2, Grade.miss: 1, Grade.falstart: 0};

const gradeLabel = {
  Grade.perfect: 'PERFEKT!',
  Grade.good: 'DOBRZE',
  Grade.ok: 'OK',
  Grade.miss: 'PUDŁO',
  Grade.falstart: 'FALSTART',
};

class MomentSpec {
  const MomentSpec({required this.id, required this.startAt, required this.perfectAt, this.multiplier = 1});

  final int id;
  final int startAt; // ms od startu walki
  final int perfectAt;
  final int multiplier;

  int get durationMs => perfectAt - startAt;
}

class TapResult {
  const TapResult(this.grade, this.offset);

  final Grade grade;
  final int? offset;
}

TapResult gradeTap(MomentSpec m, int? at) {
  if (at == null) return const TapResult(Grade.miss, null);
  final signed = at - m.perfectAt;
  final offset = signed.abs();
  if (at < m.startAt || signed < -falstartMs) return TapResult(Grade.falstart, offset);
  if (offset <= perfectMs) return TapResult(Grade.perfect, offset);
  if (offset <= goodMs) return TapResult(Grade.good, offset);
  if (offset <= okMs) return TapResult(Grade.ok, offset);
  return TapResult(Grade.miss, offset);
}

class MomentOutcome {
  const MomentOutcome(this.winner, this.cells, this.bonus);

  final int? winner; // 0 = A, 1 = B
  final int cells;
  final List<int> bonus; // [A, B]
}

MomentOutcome resolveMoment(MomentSpec m, TapResult a, TapResult b) {
  final bonus = [b.grade == Grade.falstart ? falstartBonus : 0, a.grade == Grade.falstart ? falstartBonus : 0];
  if (power[a.grade] == 0 && power[b.grade] == 0) return MomentOutcome(null, 0, bonus);
  final ra = _rank[a.grade]!, rb = _rank[b.grade]!;
  int winner;
  var sameGrade = false;
  if (ra != rb) {
    winner = ra > rb ? 0 : 1;
  } else {
    sameGrade = true;
    if (a.offset == b.offset) return MomentOutcome(null, 0, bonus);
    winner = (a.offset ?? 1 << 30) < (b.offset ?? 1 << 30) ? 0 : 1;
  }
  final g = winner == 0 ? a.grade : b.grade;
  final cells = max(0, power[g]! - (sameGrade ? 1 : 0)) * m.multiplier;
  return MomentOutcome(winner, cells, bonus);
}

/// Opis wyniku Momentu dla gracza: kto zyskał i oba tapy z odchyleniem, żeby było widać,
/// dlaczego PERFEKT czasem nic nie daje (rywal też trafił PERFEKT, ale bliżej). [iWon]: null = nikt.
String describeMoment(
    {required TapResult mine,
    required TapResult theirs,
    required bool? iWon,
    required int cells,
    required String who}) {
  String fmt(TapResult t) => t.offset == null ? 'brak tapu' : '${gradeLabel[t.grade]} (${t.offset} ms)';
  final head = iWon == null
      ? 'Nikt nic nie zyskuje'
      : iWon
          ? 'Ty +$cells'
          : '$who +$cells';
  return '$head\nTy: ${fmt(mine)}. $who: ${fmt(theirs)}';
}

/// Deterministyczny generator liczb (mulberry32), port `rng` z server/src/moment.ts: to samo ziarno
/// daje ten sam ciąg co na serwerze. Arytmetyka 32-bitowa bez znaku, żeby działała też w przeglądarce.
double Function() rng(int seed) {
  var t = seed & 0xffffffff;
  return () {
    t = (t + 0x6d2b79f5) & 0xffffffff;
    var r = _imul(t ^ (t >> 15), 1 | t);
    r = ((r + _imul(r ^ (r >> 7), 61 | r)) & 0xffffffff) ^ r;
    return ((r ^ (r >> 14)) & 0xffffffff) / 4294967296;
  };
}

/// Mnożenie 32-bitowe jak Math.imul, bez wyjścia poza 2^53 (dart2js).
int _imul(int a, int b) {
  final aHi = (a >> 16) & 0xffff, aLo = a & 0xffff;
  final bHi = (b >> 16) & 0xffff, bLo = b & 0xffff;
  return (aLo * bLo + (((aHi * bLo + aLo * bHi) & 0xffff) << 16)) & 0xffffffff;
}

/// Harmonogram Momentów 30-sekundowej walki (jak DEFAULT_SCHEDULE na serwerze).
List<MomentSpec> schedule(Random r, {int fightMs = 30000}) {
  final out = <MomentSpec>[];
  var t = 2500;
  for (var id = 1;; id++) {
    const duration = 1200;
    final perfectAt = t + duration;
    if (perfectAt + okMs > fightMs) break;
    out.add(MomentSpec(id: id, startAt: t, perfectAt: perfectAt));
    t = perfectAt + 2500 + r.nextInt(1501);
  }
  if (out.isNotEmpty) {
    final last = out.removeLast();
    out.add(MomentSpec(id: last.id, startAt: last.startAt, perfectAt: last.perfectAt, multiplier: 2));
  }
  return out;
}
