// Sprawdzenie meczu online bez ekranu: dwóch klientów wchodzi do kolejki i gra przeciw sobie.
// Gracz 1 tapuje idealnie. Gracz 2 oszukuje: czeka 400 ms po idealnej chwili i wysyła tap
// z czasem cofniętym na idealną chwilę; serwer musi go odrzucić (PUDŁO bez odchylenia).
// Trzeci klient próbuje wejść do cudzego meczu i musi zostać odrzucony.
// Na koniec dwóch nowych graczy, z których tylko jeden potwierdza gotowość: mecz przepada bez wyniku,
// a do kolejki wraca ten, kto potwierdził (ADR 0006).
// Tryb Szał (ADR 0009): dwóch graczy w kolejce Szału, szybszy wysyła paczki {n} ponad limit (n = 50, 13 paczek
// na sekundę) i musi wygrać, ale serwer przyjmuje od niego najwyżej 12 tapów/s. Potem mecz Szału z botem.
// Gracz Momentu i gracz Szału w kolejce w tej samej chwili nie trafiają do jednego meczu.
// Ranking (ADR 0011): mecz z matchmakera daje zwycięzcy 3 punkty w RESULT, mecz z botem nie daje punktów.
// Energia (ADR 0017): rozegrany mecz z człowiekiem kosztuje 1, mecz przepadnięty przed startem nic.
// Nowe konto nie może samo zapisać sobie energii w storage.
// Wymaga działającego serwera (server/run-local.ps1). Użycie: dart run tool/online_smoke.dart [host]
// Serwer z internetu wymaga klucza: dart run -DNAKAMA_SERVER_KEY=... tool/online_smoke.dart <host>

import 'dart:async';
import 'dart:io';

import 'package:nakama/nakama.dart' show StorageObjectWrite;
import 'package:paper_square_fighters/net/account.dart';
import 'package:paper_square_fighters/net/energy.dart';
import 'package:paper_square_fighters/net/nakama_service.dart';
import 'package:paper_square_fighters/net/ranking.dart';

Future<void> main(List<String> args) async {
  final host = args.isNotEmpty ? args.first : '127.0.0.1';
  final device = NakamaService.newDeviceId();
  final players = [_Player('precyzyjny', NakamaService(host, deviceId: () async => device), 0), _Player('oszust', NakamaService(host), 400, backdate: true)];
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
  _expectPoints(result, players[0].net.userId, players[1].net.userId, 'Moment');
  await _expectEnergy(host, device, 24, 'po rozegranym meczu');
  for (final p in players) {
    await p.net.close();
  }
  await _forgeEnergy(host);
  await _dropScenario(host);
  await _separateQueues(host);
  await _frenzyScenario(host);
  await _frenzyBotScenario(host);
  stdout.writeln('OK');
  exit(0);
}

/// Nowe konta: zwycięzca ma 3 punkty, przegrany 0 (ADR 0011).
void _expectPoints(Map<String, dynamic> result, String winner, String loser, String mode) {
  final w = matchPoints(result, winner);
  final l = matchPoints(result, loser);
  if (w != (gained: 3, total: 3, blocked: null) || l != (gained: 0, total: 0, blocked: null)) _fail('$mode: złe punkty rankingu w RESULT: $result');
  stdout.writeln('$mode: punkty rankingu w RESULT (+3 zwycięzca, 0 przegrany): OK');
}

/// Energia konta [device]; serwer bez `ENERGY=on` nie ma limitu, więc nie ma czego sprawdzać.
Future<void> _expectEnergy(String host, String device, int expected, String when) async {
  final energy = await NakamaEnergy(NakamaApi(host, () async => device)).load();
  if (energy == null) return stdout.writeln('energia $when: serwer bez limitu, pominięte');
  if (energy.value != expected) _fail('energia $when: ${energy.value} zamiast $expected');
  stdout.writeln('energia $when: $expected/${energy.max}: OK');
}

/// Nowe konto nie ma jeszcze rekordu energii i próbuje utworzyć go samo.
Future<void> _forgeEnergy(String host) async {
  final device = NakamaService.newDeviceId();
  final api = NakamaApi(host, () async => device);
  try {
    await api.client.writeStorageObjects(session: await api.session(), objects: [
      StorageObjectWrite(collection: 'energy', key: 'state', value: '{"value":999,"at":0}'),
    ]);
  } catch (e) {
    stdout.writeln('zapis storage przez klienta odrzucony: OK');
    return;
  }
  _fail('klient zapisał własny storage');
}

/// Tylko jeden z dwóch graczy potwierdza gotowość.
Future<void> _dropScenario(String host) async {
  final device = NakamaService.newDeviceId();
  final players = [_Player('gotowy', NakamaService(host, deviceId: () async => device), 0), _Player('nieobecny', NakamaService(host), 0, confirm: false)];
  for (final p in players) {
    await p.net.connect();
    p.listen();
  }
  final vsBot = await Future.wait(players.map((p) => p.net.findMatch()));
  if (vsBot.any((b) => b)) _fail('matchmaker nie sparował graczy do sprawdzenia gotowości');
  final both = await Future.wait(players.map((p) => p.dropped.future)).timeout(const Duration(seconds: 15));
  final dropped = both.first;
  final requeue = (dropped['requeue'] as List).cast<String>();
  if (requeue.length != 1 || requeue.first != players[0].net.userId) {
    _fail('do kolejki powinien wrócić tylko gracz, który potwierdził: $requeue');
  }
  if (players.any((p) => p.result.isCompleted)) _fail('przepadnięty mecz ma wynik');
  if (players.any((p) => p.log.isNotEmpty || p.sawFight)) _fail('przepadnięty mecz się rozpoczął');
  stdout.writeln('brak potwierdzenia: mecz przepadł bez wyniku, do kolejki wraca potwierdzający: OK');
  await _expectEnergy(host, device, 25, 'po meczu, który przepadł');
  for (final p in players) {
    await p.net.close();
  }
}

/// Gracz Momentu i gracz Szału w kolejce jednocześnie: matchmaker ich nie paruje, obaj dostają bota.
Future<void> _separateQueues(String host) async {
  final nets = [NakamaService(host), NakamaService(host)];
  for (final n in nets) {
    await n.connect();
  }
  const wait = Duration(seconds: 5);
  final vsBot = await Future.wait(
      [nets[0].findMatch(mode: GameMode.moment, wait: wait), nets[1].findMatch(mode: GameMode.frenzy, wait: wait)]);
  if (vsBot.any((b) => !b)) _fail('matchmaker sparował gracza Momentu z graczem Szału');
  stdout.writeln('osobne kolejki Momentu i Szału: OK');
  for (final n in nets) {
    await n.close();
  }
}

/// Szał: szybki gracz zalewa serwer paczkami ponad limit, wolny tapuje 3 razy na sekundę.
Future<void> _frenzyScenario(String host) async {
  final fast = _FrenzyPlayer('szybki', NakamaService(host), every: const Duration(milliseconds: 77), n: 50);
  final slow = _FrenzyPlayer('wolny', NakamaService(host), every: const Duration(milliseconds: 333), n: 1);
  final players = [fast, slow];
  for (final p in players) {
    await p.net.connect();
    p.listen();
  }
  final vsBot = await Future.wait(players.map((p) => p.net.findMatch(mode: GameMode.frenzy)));
  if (vsBot.any((b) => b)) _fail('matchmaker nie sparował graczy Szału');
  final result = await fast.result.future.timeout(const Duration(seconds: 60));
  stdout.writeln('Szał: ${result['reason']}, najszybsze tempo przyjęte przez serwer: ${fast.maxRate} kratek/s');
  if (result['winner'] != fast.net.userId) _fail('w Szale szybszy gracz powinien wygrać');
  _expectPoints(result, fast.net.userId, slow.net.userId, 'Szał');
  // Bez limitu tapów byłoby ok. 24/s (12 paczek po 2). Okno 1 s mierzone u klienta po czasie odbioru obejmuje
  // czasem 11–12 ticków serwera, a tapy z brzegu okna serwera dochodzą do 2 na tick, stąd zapas do 16.
  if (fast.maxRate > 16) _fail('serwer przyjął więcej niż 12 tapów/s: ${fast.maxRate}');
  if (fast.maxRate < 8) _fail('serwer przyjął za mało tapów: ${fast.maxRate}/s');
  stdout.writeln('Szał: szybszy wygrywa, limit 12 tapów/s działa: OK');
  for (final p in players) {
    p.stop();
    await p.net.close();
  }
}

/// Szał z botem na serwerze: gracz nie tapuje, bot (łatwy, 5 tapów/s) wygrywa.
Future<void> _frenzyBotScenario(String host) async {
  final p = _FrenzyPlayer('bierny', NakamaService(host), every: Duration.zero, n: 0);
  await p.net.connect();
  p.listen();
  await p.net.joinExisting(await p.net.createBotMatch('easy', mode: GameMode.frenzy));
  final result = await p.result.future.timeout(const Duration(seconds: 60));
  if (result['winner'] != 'bot') _fail('bot Szału powinien wygrać z biernym graczem: $result');
  if (result.containsKey('points')) _fail('mecz z botem dał punkty rankingu: $result');
  stdout.writeln('Szał z botem: bot tapuje sam i wygrywa (${result['reason']}): OK');
  await p.net.close();
}

class _FrenzyPlayer {
  _FrenzyPlayer(this.name, this.net, {required this.every, required this.n});

  final String name;
  final NakamaService net;
  final Duration every;
  final int n;
  final result = Completer<Map<String, dynamic>>();
  Timer? _timer;
  int side = 0;
  final _gains = <(int, int)>[]; // (czas lokalny ms, moje kratki)

  /// Najwięcej kratek przybyłych w ciągu sekundy: tyle tapów/s serwer przyjął (bez strat od rywala to dolna granica).
  int get maxRate {
    var best = 0;
    for (final (t, cells) in _gains) {
      final before = _gains.lastWhere((g) => g.$1 <= t - 1000, orElse: () => _gains.first).$2;
      best = best > cells - before ? best : cells - before;
    }
    return best;
  }

  void listen() {
    net.messages.listen((m) {
      final b = m.body;
      switch (m.op) {
        case Op.phase:
          final sides = b['sides'] as Map<String, dynamic>? ?? {};
          if (sides[net.userId] != null) side = (sides[net.userId] as num).toInt();
          if (b['phase'] == 'ready') net.ready();
          if (b['phase'] == 'fight' && n > 0) _timer = Timer.periodic(every, (_) => net.frenzyTaps(n));
        case Op.stateDelta:
          final scores = (b['scores'] as List).cast<num>();
          if (side > 0) _gains.add((DateTime.now().millisecondsSinceEpoch, scores[side - 1].toInt()));
        case Op.result:
          stop();
          if (!result.isCompleted) result.complete(b);
      }
    });
  }

  void stop() => _timer?.cancel();
}

class _Player {
  _Player(this.name, this.net, this.lateMs, {this.backdate = false, this.confirm = true});

  final String name;
  final NakamaService net;
  final int lateMs;
  final bool backdate; // wysyła tap później, ale z czasem idealnej chwili
  final bool confirm; // klika „Gotowy!” w fazie potwierdzania
  bool sawFight = false;
  final dropped = Completer<Map<String, dynamic>>();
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
          if (b['phase'] == 'ready' && confirm) net.ready();
          if (b['phase'] == 'fight') sawFight = true;
          if (b['phase'] == 'dropped' && !dropped.isCompleted) dropped.complete(b);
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
