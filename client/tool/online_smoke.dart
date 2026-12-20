// Sprawdzenie meczu online bez ekranu: dwóch klientów wchodzi do kolejki i gra przeciw sobie.
// Gracz 1 tapuje idealnie, gracz 2 o 150 ms za późno, więc gracz 1 powinien wygrywać każdy Moment.
// Wymaga działającego serwera (server/run-local.ps1). Użycie: dart run tool/online_smoke.dart [host]

import 'dart:async';
import 'dart:io';

import 'package:paper_square_fighters/net/nakama_service.dart';

Future<void> main(List<String> args) async {
  final host = args.isNotEmpty ? args.first : '127.0.0.1';
  final players = [_Player('precyzyjny', NakamaService(host), 0), _Player('spóźniony', NakamaService(host), 150)];
  for (final p in players) {
    await p.net.connect();
    p.listen();
  }
  final vsBot = await Future.wait(players.map((p) => p.net.findMatch()));
  if (vsBot.any((b) => b)) _fail('matchmaker nie sparował graczy');
  stdout.writeln('mecz ${players[0].net.matchId}, offset zegara: ${players.map((p) => p.net.clockOffsetMs).join(', ')} ms');

  final result = await players[0].result.future.timeout(const Duration(seconds: 60));
  for (final p in players) {
    stdout.writeln('${p.name}: ${p.log.join(' | ')}');
  }
  final winner = result['winner'];
  stdout.writeln('wynik: ${result['reason']}, zwycięzca: ${winner == players[0].net.userId ? players[0].name : winner}');
  if (winner != players[0].net.userId) _fail('precyzyjny gracz powinien wygrać');
  if (players[0].log.any((l) => !l.startsWith('perfect'))) _fail('tapy idealne nie zostały ocenione jako PERFEKT');
  for (final p in players) {
    await p.net.close();
  }
  stdout.writeln('OK');
  exit(0);
}

class _Player {
  _Player(this.name, this.net, this.lateMs);

  final String name;
  final NakamaService net;
  final int lateMs;
  int side = 0;
  final log = <String>[];
  final result = Completer<Map<String, dynamic>>();

  void listen() {
    net.messages.listen((m) {
      final b = m.body;
      switch (m.op) {
        case Op.phase:
          final sides = b['sides'] as Map<String, dynamic>? ?? {};
          if (sides[net.userId] != null) side = (sides[net.userId] as num).toInt();
        case Op.moment:
          // Tap w zegarze serwera dokładnie w idealnej chwili (+ spóźnienie), przeliczony na czas lokalny.
          final perfectAt = (b['perfectAt'] as num).toInt();
          final delay = perfectAt + lateMs - net.serverNow;
          Timer(Duration(milliseconds: delay), () => net.tap((b['id'] as num).toInt(), DateTime.now().millisecondsSinceEpoch));
        case Op.momentResult:
          final key = side == 1 ? 'A' : 'B';
          log.add('${b['grades'][key]} ${b['offsets'][key]}ms');
        case Op.result:
          if (!result.isCompleted) result.complete(b);
      }
    });
  }
}

Never _fail(String msg) {
  stderr.writeln('BŁĄD: $msg');
  exit(1);
}
