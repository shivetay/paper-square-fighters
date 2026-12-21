// Sprawdzenie meczu online bez ekranu: dwóch klientów wchodzi do kolejki i gra przeciw sobie.
// Gracz 1 tapuje idealnie. Gracz 2 oszukuje: czeka 400 ms po idealnej chwili i wysyła tap
// z czasem cofniętym na idealną chwilę; serwer musi go odrzucić (PUDŁO bez odchylenia).
// Trzeci klient próbuje wejść do cudzego meczu i musi zostać odrzucony.
// Wymaga działającego serwera (server/run-local.ps1). Użycie: dart run tool/online_smoke.dart [host]

import 'dart:async';
import 'dart:io';

import 'package:paper_square_fighters/net/nakama_service.dart';

Future<void> main(List<String> args) async {
  final host = args.isNotEmpty ? args.first : '127.0.0.1';
  final players = [_Player('precyzyjny', NakamaService(host), 0), _Player('oszust', NakamaService(host), 400, backdate: true)];
  for (final p in players) {
    await p.net.connect();
    p.listen();
  }
  final vsBot = await Future.wait(players.map((p) => p.net.findMatch()));
  if (vsBot.any((b) => b)) _fail('matchmaker nie sparował graczy');
  stdout.writeln('mecz ${players[0].net.matchId}, offset zegara: ${players.map((p) => p.net.clockOffsetMs).join(', ')} ms');

  final intruder = NakamaService(host);
  await intruder.connect();
  try {
    await intruder.joinExisting(players[0].net.matchId!);
    _fail('obcy gracz wszedł do meczu z matchmakera');
  } catch (e) {
    stdout.writeln('obcy gracz odrzucony z meczu z matchmakera: OK');
  }
  // Mecz z botem ma wolne miejsce, dopóki twórca nie wejdzie; obcy i tak nie może go zająć.
  final owner = NakamaService(host);
  await owner.connect();
  final botMatch = await owner.createBotMatch('easy');
  try {
    await intruder.joinExisting(botMatch);
    _fail('obcy gracz zajął cudzy mecz z botem');
  } catch (e) {
    stdout.writeln('obcy gracz odrzucony z cudzego meczu z botem: OK');
  }
  await owner.joinExisting(botMatch);
  stdout.writeln('twórca wszedł do swojego meczu z botem: OK');

  final result = await players[0].result.future.timeout(const Duration(seconds: 60));
  for (final p in players) {
    stdout.writeln('${p.name}: ${p.log.join(' | ')}');
  }
  final winner = result['winner'];
  stdout.writeln('wynik: ${result['reason']}, zwycięzca: ${winner == players[0].net.userId ? players[0].name : winner}');
  if (winner != players[0].net.userId) _fail('precyzyjny gracz powinien wygrać');
  if (players[0].log.any((l) => !l.startsWith('perfect'))) _fail('tapy idealne nie zostały ocenione jako PERFEKT');
  if (players[1].log.any((l) => l != 'miss nullms')) _fail('serwer przyjął tap z cofniętym czasem');
  for (final p in players) {
    await p.net.close();
  }
  stdout.writeln('OK');
  exit(0);
}

class _Player {
  _Player(this.name, this.net, this.lateMs, {this.backdate = false});

  final String name;
  final NakamaService net;
  final int lateMs;
  final bool backdate; // wysyła tap później, ale z czasem idealnej chwili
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
          final id = (b['id'] as num).toInt();
          Timer(Duration(milliseconds: delay), () {
            final local = backdate ? perfectAt - net.clockOffsetMs : DateTime.now().millisecondsSinceEpoch;
            net.tap(id, local);
          });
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
