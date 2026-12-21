// Opis wyniku Momentu: te same teksty w meczu z botem i online.

import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/game/moment.dart';

void main() {
  const m = MomentSpec(id: 1, startAt: 0, perfectAt: 1200);

  test('PERFEKT gracza przegrywa z PERFEKTEM bota bliżej idealnej chwili i opis mówi dlaczego', () {
    final me = gradeTap(m, 1222), bot = gradeTap(m, 1191);
    expect(me.grade, Grade.perfect);
    final out = resolveMoment(m, me, bot);
    expect(out.winner, 1);
    expect(out.cells, 4, reason: 'ta sama ocena: siła o 1 mniejsza');
    expect(describeMoment(mine: me, theirs: bot, iWon: false, cells: out.cells, who: 'Bot'),
        'Bot +4\nTy: PERFEKT! (22 ms). Bot: PERFEKT! (9 ms)');
  });

  test('wygrany Moment i brak tapu rywala', () {
    final me = gradeTap(m, 1200), bot = gradeTap(m, null);
    final out = resolveMoment(m, me, bot);
    expect(describeMoment(mine: me, theirs: bot, iWon: true, cells: out.cells, who: 'Bot'),
        'Ty +5\nTy: PERFEKT! (0 ms). Bot: brak tapu');
    expect(describeMoment(mine: bot, theirs: bot, iWon: null, cells: 0, who: 'Rywal'),
        'Nikt nic nie zyskuje\nTy: brak tapu. Rywal: brak tapu');
  });
}
