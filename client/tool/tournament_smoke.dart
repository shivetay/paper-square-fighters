// Turniej w grupie na żywym serwerze (ADR 0015): pełny turniej 10 graczy oraz turniej z remisami i nieobecnym.
// Uruchomienie: dart run tool/tournament_smoke.dart [host]. Trwa do 2,5 minuty (prawdziwe mecze Szału).

import 'dart:async';
import 'dart:io';

import 'package:paper_square_fighters/net/account.dart';
import 'package:paper_square_fighters/net/groups.dart';
import 'package:paper_square_fighters/net/nakama_service.dart';
import 'package:paper_square_fighters/net/tournament.dart';

void _check(bool ok, String what) {
  stdout.writeln('$what: ${ok ? 'OK' : 'BŁĄD'}');
  if (!ok) exit(1);
}

class _Player {
  _Player(String host) : this._(host, NakamaService.newDeviceId());
  _Player._(this.host, this.device) : api = NakamaApi(host, () async => device);

  final String host;
  final String device;
  final NakamaApi api;
  late final groups = NakamaGroups(api);
  String get id => groups.userId!;

  /// Gra turniej jak aplikacja: odświeża drabinkę i wchodzi do swoich meczów. Zwraca liczbę rozegranych meczów.
  Future<int> play(String group, {required bool Function(TournamentPair) joins, required bool Function(TournamentPair) taps}) async {
    final seen = <String>{};
    while (true) {
      final current = (await groups.tournament(group)).current;
      if (current == null) return seen.length;
      final match = current.matchFor(id);
      final pair = current.rounds.last.where((p) => p.has(id) && p.end == null).firstOrNull;
      if (match != null && pair != null && joins(pair) && seen.add(match)) await _match(match, taps(pair));
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }

  Future<void> _match(String match, bool tapping) async {
    final net = NakamaService(NakamaApi(host, () async => device));
    await net.connect();
    final done = Completer<void>();
    net.messages.listen((m) {
      final over = m.op == Op.result || (m.op == Op.phase && m.body['phase'] == 'dropped');
      if (over && !done.isCompleted) done.complete();
    });
    // Pierwszy gracz pary czeka na rywala, a zegar musi się zsynchronizować już wtedy (tapy Momentu).
    net.clockOffsetMs = 1 << 20;
    await net.joinExisting(match);
    if (net.clockOffsetMs.abs() > 1000) _check(false, 'synchronizacja zegara przed wejściem rywala');
    final timer = Timer.periodic(const Duration(milliseconds: 170), (_) {
      if (tapping) net.frenzyTaps(2);
    });
    await done.future.timeout(const Duration(seconds: 70));
    timer.cancel();
    await net.leave();
    await net.close();
  }
}

Future<(List<_Player>, GroupDetails)> _group(String host, int n) async {
  final players = [for (var i = 0; i < n; i++) _Player(host)];
  final group = await players.first.groups.create('Puchar');
  for (final p in players.skip(1)) {
    await p.groups.join(group.code);
  }
  return (players, group);
}

Future<Tournament> _start(List<_Player> players, String group) async {
  await players.first.groups.tournament(group, action: TournamentAction.create, mode: GameMode.frenzy);
  await Future.wait([for (final p in players.skip(1)) p.groups.tournament(group, action: TournamentAction.join)]);
  final t = (await players.first.groups.tournament(group, action: TournamentAction.start)).current!;
  _check(t.players.length == players.length, 'poczekalnia: ${players.length} równoczesnych wejść');
  return t;
}

Future<void> _full(String host) async {
  final (players, group) = await _group(host, 10);
  await _start(players, group.id);
  final outsider = _Player(host);
  try {
    await outsider.groups.tournament(group.id);
    _check(false, 'obcy nie widzi turnieju');
  } on GroupRefused catch (e) {
    _check(e.error == GroupError.notFound, 'obcy nie widzi turnieju');
  }
  await Future.wait([for (final p in players) p.play(group.id, joins: (_) => true, taps: (pair) => pair.a == p.id)]);
  final after = await players.last.groups.load(group.id);
  final last = after.tournaments.last!;
  _check(last.rounds.length == 4 && last.rounds.first.where((p) => p.b != null).length == 2, '10 graczy: 4 rundy, 2 mecze wstępne');
  _check(last.rounds.expand((r) => r).every((p) => p.winner == p.a), 'awansują zwycięzcy meczów');
  final table = after.ranking[GameMode.frenzy]!;
  final won = last.rounds.expand((r) => r).where((p) => p.end == PairEnd.match && p.winner == last.champion).length;
  final champion = table.firstWhere((s) => s.userId == last.champion);
  _check(champion.points == won * 3 + 3 && champion.wins == won, 'zwycięzca: $won × 3 + 3 punkty');
  _check(table.fold(0, (sum, s) => sum + s.points) == 9 * 3 + 3, '9 meczów i jedna premia w tabeli');
  await _clean([...players, outsider], group.id);
}

Future<void> _draws(String host) async {
  final (players, group) = await _group(host, 4);
  final t = await _start(players, group.id);
  final idle = t.rounds.first[0]; // obaj nie tapują: dwa remisy i los
  final missing = t.rounds.first[1].b; // nie wchodzi do meczu
  await Future.wait([
    for (final p in players)
      p.play(group.id, joins: (_) => p.id != missing, taps: (pair) => pair.a == p.id && !(pair.a == idle.a && pair.b == idle.b)),
  ]);
  final last = (await players.first.groups.load(group.id)).tournaments.last!;
  _check(last.rounds.first[0].end == PairEnd.lots, 'dwa remisy: decyduje los');
  _check(last.rounds.first[1].end == PairEnd.noShow && last.rounds.first[1].winner == t.rounds.first[1].a, 'nieobecny odpada');
  _check(last.rounds.length == 2 && last.champion == last.rounds.last.single.a && last.bonus, 'finał rozegrany');
  await _clean(players, group.id);
}

Future<void> _clean(List<_Player> players, String group) async {
  await players.first.groups.delete(group);
  for (final p in players) {
    await p.api.session();
    await NakamaProfile(p.api).deleteAccount();
  }
}

Future<void> main(List<String> args) async {
  final host = args.isEmpty ? '127.0.0.1' : args.first;
  await Future.wait([_full(host), _draws(host)]);
  _check(true, 'synchronizacja zegara przed wejściem rywala');
  stdout.writeln('OK');
  exit(0);
}
