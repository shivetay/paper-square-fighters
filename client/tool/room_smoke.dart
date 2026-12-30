// Wyzwanie przez link (ADR 0029) na prawdziwym serwerze: pokój, para, mecz tylko dla dwóch, brak rywala, rewanż,
// blokada i usunięcie konta. Wymaga działającego serwera. Użycie: dart run tool/room_smoke.dart [host]. Trwa do 2 minut.

import 'dart:async';
import 'dart:io';

import 'package:paper_square_fighters/net/account.dart';
import 'package:paper_square_fighters/net/friends.dart';
import 'package:paper_square_fighters/net/nakama_service.dart';
import 'package:paper_square_fighters/net/ranking.dart';
import 'package:paper_square_fighters/net/rooms.dart';

class _Player {
  _Player(String host) {
    final id = NakamaService.newDeviceId();
    api = NakamaApi(host, () async => id);
  }

  late final NakamaApi api;
  late final rooms = NakamaRooms(api);
  late final friends = NakamaFriends(api);
  late final profile = NakamaProfile(api);
  late final String nick;

  Future<void> start() async => nick = (await profile.load()).nick;

  /// Wchodzi do meczu i czeka na jego koniec: powód wyniku albo „dropped”; null = serwer nie wpuścił.
  Future<String?> play(String match) async {
    final net = NakamaService(api);
    await net.connect();
    final end = Completer<String>();
    net.messages.listen((m) {
      if (end.isCompleted) return;
      if (m.op == Op.result) end.complete(m.body['reason'] as String);
      if (m.op == Op.phase && m.body['phase'] == 'dropped') end.complete('dropped');
    });
    try {
      await net.joinExisting(match);
      return await end.future.timeout(const Duration(seconds: 70));
    } on JoinRefused {
      return null;
    } finally {
      await net.leave();
      await net.close();
    }
  }

  /// Odpytuje pokój, aż pojawi się mecz.
  Future<String> waitForMatch(String code, String done) async {
    for (var i = 0; i < 20; i++) {
      final match = (await rooms.enter(code, done: done)).matchId;
      if (match != null) return match;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    _check(false, 'rewanż powstał');
    throw StateError('bez rewanżu');
  }
}

Future<void> main(List<String> args) async {
  final host = args.isNotEmpty ? args.first : '127.0.0.1';
  final [a, b, c] = [for (var i = 0; i < 3; i++) _Player(host)];
  for (final p in [a, b, c]) {
    await p.start();
  }

  _check(await a.rooms.load() == null, 'na początku bez pokoju');
  final old = await a.rooms.create(GameMode.moment);
  final room = await a.rooms.create(GameMode.frenzy);
  _check(await _refusal(b.rooms.enter(old.code)) == RoomError.notFound, 'nowy link unieważnia stary');
  _check(await _refusal(b.rooms.enter('ABCDEFGH')) == RoomError.notFound, 'nieistniejący kod');

  final waiting = await b.rooms.enter(room.code);
  _check(!waiting.host && waiting.nick == a.nick && waiting.matchId == null, 'gość widzi, na kogo czeka');
  _check((await a.rooms.load())!.waiting == b.nick, 'menu autora widzi czekającego');
  _check((await b.rooms.enter(room.code)).matchId == null, 'samo menu autora nie zaczyna meczu');

  // Obaj odpytują naraz, kilka razy: wszyscy muszą dostać ten sam mecz.
  final polls = await Future.wait([for (var i = 0; i < 5; i++) ...[a.rooms.enter(room.code), b.rooms.enter(room.code)]]);
  final first = (await a.rooms.enter(room.code)).matchId!;
  _check(polls.every((s) => s.matchId == null || s.matchId == first), 'jeden mecz przy odpytywaniu naraz');
  _check((await b.rooms.enter(room.code)).matchId == first, 'gość dostaje ten sam mecz');
  _check(await _refusal(c.rooms.enter(room.code)) == RoomError.taken, 'trzeci widzi zajęty pokój');
  _check(await c.play(first) == null, 'trzeci nie wejdzie do meczu');

  final watch = Stopwatch()..start();
  _check(await a.play(first) == 'dropped' && watch.elapsed.inSeconds < 20, 'rywal nie wszedł: mecz znika (${watch.elapsed.inSeconds} s)');

  final [second, same] = await Future.wait([a.waitForMatch(room.code, first), b.waitForMatch(room.code, first)]);
  _check(second != first && second == same, 'po zgłoszeniu done przez obu nowy mecz');
  final before = await NakamaRanking(a.api).myPoints(GameMode.frenzy);
  // Drugi chwilę później: klucz gniazda to czas, więc dwaj gracze z jednego procesu mogliby dostać to samo połączenie.
  final ends = await Future.wait([
    a.play(second),
    Future<void>.delayed(const Duration(milliseconds: 100)).then((_) => b.play(second)),
  ]);
  _check(ends.every((e) => e != null && e != 'dropped'), 'mecz rozegrany do wyniku (${ends.join(', ')})');
  _check(await NakamaRanking(a.api).myPoints(GameMode.frenzy) == before, 'bez punktów rankingu');

  final [third, sameThird] = await Future.wait([a.waitForMatch(room.code, second), b.waitForMatch(room.code, second)]);
  _check(third != second && third == sameThird, 'rewanż');

  await a.friends.invite(c.nick);
  final cRoom = await c.rooms.create(GameMode.moment);
  await c.friends.block(a.api.userId!);
  _check(await _refusal(a.rooms.enter(cRoom.code)) == RoomError.notFound, 'zablokowany nie wejdzie do pokoju');
  final aRoom = await a.rooms.create(GameMode.moment);
  _check(await _refusal(c.rooms.enter(aRoom.code)) == RoomError.notFound, 'blokujący też nie');

  // 3 pokoje już są; z 12 naraz przejdzie najwyżej 7.
  final many = await Future.wait([for (var i = 0; i < 12; i++) _refusal(a.rooms.create(GameMode.moment))]);
  final made = many.where((e) => e == null).length;
  _check(made <= 7 && many.contains(RoomError.limit), 'limit 10 pokoi na godzinę przy żądaniach naraz ($made)');

  final last = (await a.rooms.load())!.code;
  await a.profile.deleteAccount();
  _check(await _refusal(b.rooms.enter(last)) == RoomError.notFound, 'usunięte konto kasuje pokój');
  await b.profile.deleteAccount();
  await c.profile.deleteAccount();
  stdout.writeln('OK');
  exit(0);
}

Future<RoomError?> _refusal(Future<Object?> request) async {
  try {
    await request;
    return null;
  } on RoomRefused catch (e) {
    return e.error;
  }
}

void _check(bool ok, String what) {
  if (!ok) {
    stderr.writeln('BŁĄD: $what');
    exit(1);
  }
  stdout.writeln('$what: OK');
}
