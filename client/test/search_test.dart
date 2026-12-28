// Szukanie rywala przy zerwanym połączeniu: biblioteka Nakamy nie kończy wtedy żadnego żądania, ani odpowiedzią,
// ani błędem, więc bez własnej obsługi gracz szukałby bez końca.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nakama/nakama.dart';
import 'package:paper_square_fighters/net/account.dart';
import 'package:paper_square_fighters/net/nakama_service.dart';

/// Sieć i serwer w teście: loguje, wydaje gniazda i pamięta, co do nich przyszło.
class _Server implements NakamaBaseClient {
  final sockets = <_Socket>[];
  int logins = 0;
  bool offline = false;

  NakamaWebsocketClient open(String host, String token, void Function() onClosed) {
    final socket = _Socket(token, onClosed);
    sockets.add(socket);
    return socket;
  }

  @override
  Future<Session> authenticateDevice({
    required String deviceId,
    bool create = true,
    String? username,
    Map<String, String>? vars,
  }) async {
    if (offline) throw Exception('brak zasięgu');
    final expiresAt = DateTime.now().add(const Duration(minutes: 1));
    return Session(
      token: 'token-${++logins}',
      refreshToken: '',
      created: false,
      vars: null,
      userId: 'aa-bb',
      expiresAt: expiresAt,
      refreshExpiresAt: expiresAt,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Socket implements NakamaWebsocketClient {
  _Socket(this.token, this.onClosed);

  @override
  final String token;
  final void Function() onClosed;
  final _matched = StreamController<MatchmakerMatched>.broadcast();
  final queries = <String?>[];
  final properties = <Map<String, String>?>[];
  final joined = <String>[];
  int botMatches = 0;
  bool dead = false; // nic nie odpowiada; o końcu gniazda mówi dopiero [cut]
  bool refusesQueue = false;

  void cut() {
    dead = true;
    onClosed();
  }

  Future<T> _answer<T>(T value) => dead ? Completer<T>().future : Future.value(value);

  @override
  Stream<MatchmakerMatched> get onMatchmakerMatched => _matched.stream;
  @override
  Stream<MatchData> get onMatchData => const Stream.empty();

  @override
  Future<MatchmakerTicket> addMatchmaker({
    required int minCount,
    int? maxCount,
    String? query,
    Map<String, double>? numericProperties,
    Map<String, String>? stringProperties,
  }) {
    queries.add(query);
    properties.add(stringProperties);
    return _answer(MatchmakerTicket(ticket: refusesQueue ? '' : 'bilet'));
  }

  @override
  Future<void> removeMatchmaker(String ticket) => _answer(null);

  @override
  Future<Rpc> rpc({required String id, String? payload}) {
    if (!dead) botMatches++;
    return _answer(const Rpc(payload: '{"matchId":"bot-1"}'));
  }

  @override
  Future<Match> joinMatch(String matchId, {String? token}) {
    if (!dead) joined.add(matchId);
    return _answer(Match(matchId: matchId, authoritative: true, label: '', size: 1, presences: const []));
  }

  @override
  void sendMatchData({required String matchId, required int opCode, required List<int> data, Iterable<UserPresence>? presences}) {}
  @override
  Future<void> leaveMatch(String matchId) async {}
  @override
  Future<void> close() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api extends NakamaApi {
  _Api(this._server) : super('', () async => 'telefon');

  final _Server _server;

  @override
  NakamaBaseClient get client => _server;
  @override
  NakamaBaseClient freshClient() => _server;
}

void main() {
  late _Server server;
  late NakamaService net;
  bool? vsBot;
  Object? error;

  /// Gracz połączony i w kolejce.
  Future<void> search(WidgetTester tester, {void Function(_Socket)? before}) async {
    server = _Server();
    net = NakamaService(_Api(server), openSocket: server.open);
    vsBot = null;
    error = null;
    await net.connect();
    before?.call(server.sockets.single);
    unawaited(net.findMatch().then<void>((b) => vsBot = b, onError: (Object e) => error = e));
    await tester.pump();
  }

  /// Czas płynie małymi krokami, bo kolejne próby zaczynają się dopiero po poprzednich.
  Future<void> pass(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds * 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> close(WidgetTester tester) async {
    await net.close();
    await pass(tester, 20);
  }

  testWidgets('zerwane połączenie w kolejce: gracz wraca do niej nowym i po 10 s od startu gra z botem', (tester) async {
    await search(tester);
    await pass(tester, 2);
    server.sockets.single.cut();
    await pass(tester, 2);
    expect(server.sockets, hasLength(2));
    expect(server.sockets.last.token, 'token-2');
    expect(server.sockets.last.queries, hasLength(1), reason: 'nowe połączenie ma stać w kolejce');
    expect(vsBot, isNull);
    await pass(tester, 7);
    expect(vsBot, isTrue);
    expect(server.sockets.last.joined, ['bot-1']);
    await close(tester);
  });

  testWidgets('połączenie milczy bez błędu: po czasie kolejki gracz i tak dostaje bota', (tester) async {
    await search(tester);
    server.sockets.single.dead = true;
    await pass(tester, 18);
    expect(vsBot, isTrue);
    expect(server.sockets.last.queries, isEmpty, reason: 'czas kolejki już minął');
    expect(server.sockets.last.botMatches, 1);
    await close(tester);
  });

  testWidgets('sieć nie wraca: szukanie kończy się błędem zamiast trwać bez końca', (tester) async {
    await search(tester);
    server.offline = true;
    server.sockets.single.cut();
    await pass(tester, 9);
    expect(error, isNull);
    await pass(tester, 3);
    expect(error, isNotNull);
    await close(tester);
  });

  testWidgets('wyjście z ekranu w trakcie szukania nie otwiera nowego połączenia', (tester) async {
    await search(tester);
    await net.close();
    server.sockets.single.cut();
    await pass(tester, 20);
    expect(server.sockets, hasLength(1));
    expect(server.logins, 1);
    expect(error, isNotNull);
  });

  testWidgets('odmowa kolejki (brak energii) nie jest zerwanym połączeniem', (tester) async {
    await search(tester, before: (s) => s.refusesQueue = true);
    await pass(tester, 1);
    expect(error, isA<QueueRefused>());
    expect(server.sockets, hasLength(1));
    await close(tester);
  });

  testWidgets('zgłoszenie wyklucza własne konto, bo stare może jeszcze stać w kolejce', (tester) async {
    await search(tester);
    expect(server.sockets.single.properties.single, {'mode': 'moment', 'player': 'aabb'});
    expect(server.sockets.single.queries.single, '+properties.mode:moment -properties.player:aabb');
    await close(tester);
  });
}
