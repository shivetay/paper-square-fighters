// Sprawdzenie grup (ADR 0014) na prawdziwym serwerze: kod, role, limity, następca właściciela, usunięcie konta
// i próby ominięcia RPC wbudowanym API. Wymaga działającego serwera. Użycie: dart run tool/groups_smoke.dart [host]

import 'dart:convert';
import 'dart:io';

import 'package:nakama/nakama.dart';
import 'package:paper_square_fighters/net/account.dart';
import 'package:paper_square_fighters/net/groups.dart';
import 'package:paper_square_fighters/net/nakama_service.dart';
import 'package:paper_square_fighters/net/purchases.dart';
import 'package:paper_square_fighters/net/server_endpoint.dart';

class _Player {
  _Player(this.host) {
    final id = NakamaService.newDeviceId();
    api = NakamaApi(host, () async => id);
  }

  final String host;
  late final NakamaApi api;
  late final groups = NakamaGroups(api);

  Future<int> status(String method, String path, [Map<String, dynamic>? body]) async {
    final server = ServerEndpoint(host);
    final client = HttpClient();
    final req =
        await client.openUrl(method, Uri.parse('${server.ssl ? 'https' : 'http'}://$host:${server.httpPort}/v2/$path'));
    req.headers.set('Authorization', 'Bearer ${(await api.session()).token}');
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
    }
    final res = await req.close();
    await res.drain<void>();
    client.close();
    return res.statusCode;
  }
}

Future<void> main(List<String> args) async {
  final host = args.isNotEmpty ? args.first : '127.0.0.1';
  final [a, b, c] = [for (var i = 0; i < 3; i++) _Player(host)];

  final g = await a.groups.create('Żółwie 3B');
  _check(g.name == 'Żółwie 3B' && g.ownerId == a.groups.userId && g.members.length == 1, 'założenie grupy');
  _check((await b.groups.create('Żółwie 3B')).code != g.code, 'nazwa może się powtórzyć');
  _check(await _refusal(a.groups.create('kurwa')) == GroupError.profanity, 'filtr nazwy');
  _check(await _refusal(b.groups.load(g.id)) == GroupError.notFound, 'obcy nie widzi grupy');
  _check(await _refusal(b.groups.join('AAAA-AAAA')) == GroupError.notFound, 'nieznany kod');

  final joined = await b.groups.join(g.displayCode.toLowerCase());
  _check(joined.members.length == 2 && joined.ownerId == a.groups.userId, 'wejście kodem');
  await c.groups.join(g.code);
  _check((await b.groups.join(g.code)).members.length == 3, 'drugie wejście niczego nie zmienia');
  final mine = (await b.groups.list()).firstWhere((s) => s.id == g.id);
  _check(mine.members == 3 && !mine.owner, 'lista grup');
  _check(await _refusal(b.groups.rename(g.id, 'Moja')) == GroupError.notOwner, 'członek nie zmienia nazwy');

  _check((await a.groups.rename(g.id, 'Nowa nazwa')).name == 'Nowa nazwa', 'zmiana nazwy');
  final kicked = await a.groups.kick(g.id, c.groups.userId!);
  _check(kicked.members.length == 2 && kicked.code != g.code && kicked.name == 'Nowa nazwa', 'usunięcie zmienia kod');
  _check(await _refusal(c.groups.join(g.code)) == GroupError.notFound, 'usunięty nie wraca starym kodem');
  await c.groups.join(kicked.code);

  await _builtInClosed(a, g.id, c.groups.userId!);
  _check((await a.groups.load(g.id)).members.length == 3, 'grupa bez zmian po próbach ominięcia RPC');
  await _noChat(host, g.id);

  await a.groups.leave(g.id);
  _check((await c.groups.load(g.id)).ownerId == b.groups.userId, 'po wyjściu przejmuje najstarszy stażem');
  await NakamaProfile(b.api).deleteAccount();
  final left = await c.groups.load(g.id);
  _check(left.ownerId == c.groups.userId && left.members.length == 1, 'po usunięciu konta przejmuje następny');
  await c.groups.leave(g.id);
  _check(await _refusal(a.groups.join(left.code)) == GroupError.notFound, 'pusta grupa znika');

  // Równoległe żądania nie przebijają limitu grup.
  final many = await Future.wait([for (var i = 0; i < 8; i++) _refusal(a.groups.create('Grupa $i'))]);
  final count = (await a.groups.list()).length;
  _check(count <= groupsPerPlayer && many.contains(GroupError.limit), 'limit grup przy 8 żądaniach naraz ($count)');
  for (final s in await a.groups.list()) {
    await a.groups.delete(s.id);
  }
  _check((await a.groups.list()).isEmpty, 'kasowanie grup');

  final full = await a.groups.create('Pelna');
  final crowd = [for (var i = 0; i < groupPlaces + 2; i++) _Player(host)];
  final results = await Future.wait([for (final p in crowd) _refusal(p.groups.join(full.code))]);
  final size = (await a.groups.load(full.id)).members.length;
  _check(size <= groupPlaces && results.where((e) => e == null).length == size - 1, 'limit członków ($size)');
  stdout.writeln('odmowy przy pełnej grupie: ${results.whereType<GroupError>().map((e) => e.name).toList()}');
  // Zmyślony zakup miejsc (ADR 0034) niczego nie daje.
  try {
    await NakamaPurchases(a.api).claimGroupPlaces('zmyslony-token-zakupu', full.id);
    _check(false, 'zmyślony zakup miejsc');
  } on PurchaseRefused catch (e) {
    _check((await a.groups.load(full.id)).limit == groupPlaces, 'zmyślony zakup miejsc odrzucony (${e.error.wire})');
  }
  await a.groups.delete(full.id);
  for (final p in [a, c, ...crowd]) {
    await NakamaProfile(p.api).deleteAccount();
  }
  stdout.writeln('OK');
  exit(0);
}

/// Wbudowane API grup omija filtr, kod i limity, więc serwer odrzuca je w całości.
Future<void> _builtInClosed(_Player p, String id, String other) async {
  for (final (method, path, body) in <(String, String, Map<String, dynamic>?)>[
    ('GET', 'group', null),
    ('POST', 'group', {'name': 'oszust', 'open': true}),
    ('PUT', 'group/$id', {'group_id': id, 'name': 'oszust'}),
    ('POST', 'group/$id/join', null),
    ('POST', 'group/$id/leave', null),
    ('POST', 'group/$id/add?user_ids=$other', null),
    ('POST', 'group/$id/kick?user_ids=$other', null),
    ('POST', 'group/$id/ban?user_ids=$other', null),
    ('POST', 'group/$id/promote?user_ids=$other', null),
    ('POST', 'group/$id/demote?user_ids=$other', null),
    ('GET', 'group/$id/user', null),
    ('GET', 'user/${p.groups.userId}/group', null),
    ('GET', 'channel/3...$id/message', null),
    ('DELETE', 'group/$id', null),
  ]) {
    final status = await p.status(method, path, body);
    _check(status >= 400, 'wbudowane $method /$path zamknięte ($status)'.replaceAll(id, '<id>').replaceAll(other, '<gracz>'));
  }
}

/// Czat grupowy Nakamy jest zamknięty: serwer nie wpuszcza na kanał.
Future<void> _noChat(String host, String id) async {
  final device = NakamaService.newDeviceId();
  final server = ServerEndpoint(host);
  final session = await server.client().authenticateDevice(deviceId: device, create: true);
  final socket = NakamaWebsocketClient.init(
      key: 'chat', host: host, port: server.httpPort, ssl: server.ssl, token: session.token);
  var joined = false;
  try {
    final channel = await socket
        .joinChannel(target: 'pokoj', type: ChannelType.room, persistence: false, hidden: false)
        .timeout(const Duration(seconds: 3));
    joined = channel.id.isNotEmpty;
  } catch (e) {
    // odmowa albo brak odpowiedzi
  }
  await socket.close();
  await NakamaProfile(NakamaApi(host, () async => device)).deleteAccount();
  _check(!joined, 'czat zamknięty');
}

Future<GroupError?> _refusal(Future<GroupDetails> request) async {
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
