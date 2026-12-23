// Sprawdzenie znajomych (ADR 0026) na prawdziwym serwerze: zaproszenie, blokada, dodanie do grupy, usunięcie konta
// i próby ominięcia RPC wbudowanym API. Wymaga działającego serwera. Użycie: dart run tool/friends_smoke.dart [host]

import 'dart:io';

import 'package:paper_square_fighters/net/account.dart';
import 'package:paper_square_fighters/net/friends.dart';
import 'package:paper_square_fighters/net/groups.dart';
import 'package:paper_square_fighters/net/nakama_service.dart';
import 'package:paper_square_fighters/net/server_endpoint.dart';

class _Player {
  _Player(this.host) {
    final id = NakamaService.newDeviceId();
    api = NakamaApi(host, () async => id);
  }

  final String host;
  late final NakamaApi api;
  late final friends = NakamaFriends(api);
  late final groups = NakamaGroups(api);
  late final profile = NakamaProfile(api);
  late final String nick;

  /// Trzy żądania naraz na nowym koncie, jak menu na starcie: logowanie jest wspólne.
  Future<void> start() async =>
      nick = (await Future.wait([profile.load(), profile.load(), friends.load().then((_) => profile.load())])).first.nick;

  Future<int> status(String method, String path) async {
    final server = ServerEndpoint(host);
    final client = HttpClient();
    final req =
        await client.openUrl(method, Uri.parse('${server.ssl ? 'https' : 'http'}://$host:${server.httpPort}/v2/$path'));
    req.headers.set('Authorization', 'Bearer ${(await api.session()).token}');
    final res = await req.close();
    await res.drain<void>();
    client.close();
    return res.statusCode;
  }
}

Future<void> main(List<String> args) async {
  final host = args.isNotEmpty ? args.first : '127.0.0.1';
  final [a, b, c] = [for (var i = 0; i < 3; i++) _Player(host)];
  for (final p in [a, b, c]) {
    await p.start();
  }
  final (idA, idB, idC) = (a.api.userId!, b.api.userId!, c.api.userId!);

  _check((await a.friends.invite(b.nick.toUpperCase())).sent.single.userId == idB, 'zaproszenie po nicku');
  _check(await _refusal(a.friends.invite('nie_ma_takiego')) == FriendError.notFound, 'nieznany nick');
  _check(await _refusal(a.friends.invite(a.nick)) == FriendError.self, 'własny nick');
  _check(await _refusal(a.friends.accept(idB)) == FriendError.notFound, 'nadawca nie przyjmie za odbiorcę');
  _check((await b.friends.load()).received.single.nick == a.nick, 'odbiorca widzi zaproszenie');

  final group = await a.groups.create('Znajomi');
  _check(await _groupRefusal(a.groups.addFriend(group.id, idB)) == GroupError.notFriend, 'przed przyjęciem nie doda do grupy');
  _check((await b.friends.accept(idA)).friends.single.userId == idA, 'przyjęcie');
  _check((await a.friends.load()).friends.single.userId == idB, 'znajomość po obu stronach');
  _check((await a.groups.addFriend(group.id, idB)).members.length == 2, 'dodanie znajomego do grupy');
  _check((await b.groups.list()).single.id == group.id, 'dodany widzi grupę');
  _check(await _groupRefusal(c.groups.addFriend(group.id, idA)) == GroupError.notFound, 'obcy nie doda nikogo');

  await c.friends.invite(a.nick);
  await a.friends.block(idC);
  await c.friends.invite(a.nick);
  _check((await a.friends.load()).received.isEmpty, 'zablokowany nie dociera z zaproszeniem');
  await a.friends.invite(c.nick);
  _check((await c.friends.load()).received.single.userId == idA, 'własne zaproszenie zdejmuje blokadę');
  await c.friends.remove(idA);
  _check((await a.friends.load()).sent.isEmpty, 'odmowa znika u obu');

  for (final (method, path) in [
    ('GET', 'friend'),
    ('POST', 'friend?ids=$idC'),
    ('DELETE', 'friend?ids=$idB'),
    ('POST', 'friend/block?ids=$idB'),
    ('POST', 'friend/facebook'),
    ('POST', 'friend/steam'),
  ]) {
    // 404 daje hook serwera; bez niego błędne żądanie importu miałoby inny kod.
    _check(await a.status(method, path) == 404, 'wbudowane $method /${path.split('?').first} zamknięte');
  }
  _check((await a.friends.load()).friends.length == 1 && (await c.friends.load()).received.isEmpty, 'próby ominięcia nic nie zmieniły');

  // Równoległe zaproszenia nie przebijają limitu 20.
  final crowd = [for (var i = 0; i < 24; i++) _Player(host)];
  await Future.wait([for (final p in crowd) p.start()]);
  await Future.wait([for (final p in crowd) _refusal(a.friends.invite(p.nick))]);
  final sent = (await a.friends.load()).sent.length;
  _check(sent <= 20, 'limit wysłanych zaproszeń przy 24 naraz ($sent)');

  // Limity 50 otrzymanych zaproszeń i 50 znajomych przy żądaniach naraz.
  final fans = [for (var i = 0; i < 57; i++) _Player(host)];
  await Future.wait([for (final p in fans) p.start()]);
  for (final p in fans.take(3)) {
    await p.friends.invite(c.nick);
    await c.friends.accept(p.api.userId!);
  }
  await Future.wait([for (final p in fans.skip(3)) _refusal(p.friends.invite(c.nick))]);
  final received = (await c.friends.load()).received;
  _check(received.length <= friendsMax && received.length > 40, 'limit otrzymanych przy 54 naraz (${received.length})');
  await Future.wait([for (final f in received) _refusal(c.friends.accept(f.userId))]);
  final befriended = (await c.friends.load()).friends.length;
  _check(befriended <= friendsMax && befriended > 40, 'limit znajomych przy przyjęciach naraz ($befriended)');

  // Pełna grupa odmawia, choć dodających jest wielu naraz.
  for (final p in crowd.take(12)) {
    await b.friends.invite(p.nick);
    await p.friends.accept(idB);
  }
  final added = await Future.wait([for (final p in crowd.take(12)) _groupRefusal(b.groups.addFriend(group.id, p.api.userId!))]);
  final size = (await a.groups.load(group.id)).members.length;
  _check(size == groupMembersMax && added.contains(GroupError.full), 'limit miejsc przy dodawaniu ($size)');

  await b.profile.deleteAccount();
  _check((await a.friends.load()).friends.isEmpty, 'usunięte konto znika z listy znajomych');
  for (final p in [a, c, ...crowd, ...fans]) {
    await p.profile.deleteAccount();
  }
  stdout.writeln('OK');
  exit(0);
}

Future<FriendError?> _refusal(Future<Friends> request) async {
  try {
    await request;
    return null;
  } on FriendRefused catch (e) {
    return e.error;
  }
}

Future<GroupError?> _groupRefusal(Future<GroupDetails> request) async {
  try {
    await request;
    return null;
  } on GroupRefused catch (e) {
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
