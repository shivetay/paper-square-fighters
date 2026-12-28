// Sesja REST: kiedy żądanie używa tokenu, który już ma, a kiedy loguje się od nowa.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nakama/nakama.dart';
import 'package:paper_square_fighters/net/account.dart';
import 'package:paper_square_fighters/net/device_id.dart';
import 'package:paper_square_fighters/net/nakama_service.dart';

/// Serwer, który przy każdym logowaniu wydaje token ważny przez [lifetime].
class _Client implements NakamaBaseClient {
  _Client(this.lifetime);

  final Duration lifetime;
  int logins = 0;
  bool offline = false;
  Completer<void>? gate; // serwer odpowiada dopiero po jego zakończeniu

  @override
  Future<Session> authenticateDevice({
    required String deviceId,
    bool create = true,
    String? username,
    Map<String, String>? vars,
  }) async {
    if (offline) throw Exception('brak zasięgu');
    final token = 'token-${++logins}';
    await gate?.future;
    final expiresAt = DateTime.now().add(lifetime);
    return Session(
      token: token,
      refreshToken: '',
      created: false,
      vars: null,
      userId: 'gracz',
      expiresAt: expiresAt,
      refreshExpiresAt: expiresAt,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api extends NakamaApi {
  _Api(this._client) : super('', () async => 'telefon');

  _Api.on(this._client, DeviceIdProvider device) : super('', device);

  final _Client _client;

  @override
  NakamaBaseClient get client => _client;
}

void main() {
  Future<List<String>> tokens(Duration lifetime) async {
    final api = _Api(_Client(lifetime));
    return [(await api.session()).token, (await api.session()).token];
  }

  test('token ważny jeszcze dłużej niż 10 s służy następnemu żądaniu', () async {
    expect(await tokens(const Duration(seconds: 15)), ['token-1', 'token-1']);
  });

  test('token, który wygaśnie w ciągu 10 s, jest odnawiany, bo żądanie mogłoby dojść za późno', () async {
    expect(await tokens(const Duration(seconds: 8)), ['token-1', 'token-2']);
  });

  test('nieudane odnowienie zostawia token, który jeszcze działa, także żądaniom czekającym na to samo', () async {
    final client = _Client(const Duration(seconds: 8));
    final api = _Api(client);
    await api.session();
    client.offline = true;
    final sessions = await Future.wait([api.session(), api.session()]);
    expect([for (final s in sessions) s.token], ['token-1', 'token-1']);
  });

  test('nieudane odnowienie po wygaśnięciu albo po zapomnieniu sesji to błąd', () async {
    final expired = _Client(const Duration(seconds: -1));
    final expiredApi = _Api(expired);
    await expiredApi.session();
    expired.offline = true;
    await expectLater(expiredApi.session(), throwsException);

    final forgotten = _Client(const Duration(seconds: 8));
    final forgottenApi = _Api(forgotten);
    await forgottenApi.session();
    forgottenApi.forgetSession();
    forgotten.offline = true;
    await expectLater(forgottenApi.session(), throwsException);
  });

  test('mecz online czeka na logowanie, które zaczęło menu, zamiast zakładać konto drugi raz', () async {
    final client = _Client(const Duration(seconds: 60))..gate = Completer();
    final api = _Api(client);
    final net = NakamaService(api);
    addTearDown(net.close);
    final menu = api.session();
    await pumpEventQueue();
    expect(client.logins, 1);
    final match = net.connect();
    await pumpEventQueue();
    client.gate!.complete();
    await match;
    expect(client.logins, 1);
    expect(net.session.token, (await menu).token);
  });

  testWidgets('po 10 s bez odpowiedzi jest błąd, a następna próba czeka na to samo logowanie', (tester) async {
    final client = _Client(const Duration(seconds: 60))..gate = Completer();
    final api = _Api(client);
    Object? error;
    unawaited(api.session().then<void>((_) {}, onError: (Object e) => error = e));
    await tester.pump(const Duration(seconds: 9));
    expect(error, isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(error, isA<TimeoutException>());

    final retry = api.session();
    await tester.pump();
    expect(client.logins, 1, reason: 'pierwsze żądanie nadal może założyć konto');
    client.gate!.complete();
    expect((await retry).token, 'token-1');
    expect((await api.session()).token, 'token-1');
    expect(client.logins, 1);
  });

  testWidgets('spóźniona odpowiedź służy następnemu żądaniu, choć nikt już na nią nie czekał', (tester) async {
    final client = _Client(const Duration(seconds: 60))..gate = Completer();
    final api = _Api(client);
    unawaited(api.session().then<void>((_) {}, onError: (_) {}));
    await tester.pump(const Duration(seconds: 10));
    client.gate!.complete();
    await tester.pump();
    expect((await api.session()).token, 'token-1');
    expect(client.logins, 1);
  });

  test('po nieudanym logowaniu następna próba loguje od nowa', () async {
    final client = _Client(const Duration(seconds: 60))..offline = true;
    final api = _Api(client);
    await expectLater(api.session(), throwsException);
    client.offline = false;
    expect((await api.session()).token, 'token-1');
  });

  test('menu i mecz dostają tę samą sesję serwera, a inny serwer ma własną', () {
    expect(appApi('a'), same(appApi('a')));
    expect(appApi('b'), isNot(same(appApi('a'))));
  });

  test('po zmianie konta urządzenia nieudane logowanie nie oddaje sesji poprzedniego', () async {
    var device = 'stary';
    final client = _Client(const Duration(seconds: 60));
    final api = _Api.on(client, () async => device);
    await api.session();
    device = 'nowy';
    client.offline = true;
    await expectLater(api.session(), throwsException);
    await expectLater(api.session(), throwsException);
  });
}
