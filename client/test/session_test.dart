// Sesja REST: kiedy żądanie używa tokenu, który już ma, a kiedy loguje się od nowa.

import 'package:flutter_test/flutter_test.dart';
import 'package:nakama/nakama.dart';
import 'package:paper_square_fighters/net/account.dart';

/// Serwer, który przy każdym logowaniu wydaje token ważny przez [lifetime].
class _Client implements NakamaBaseClient {
  _Client(this.lifetime);

  final Duration lifetime;
  int logins = 0;

  @override
  Future<Session> authenticateDevice({
    required String deviceId,
    bool create = true,
    String? username,
    Map<String, String>? vars,
  }) async {
    final expiresAt = DateTime.now().add(lifetime);
    return Session(
      token: 'token-${++logins}',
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
  _Api(this.client) : super('', () async => 'telefon');

  @override
  final _Client client;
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
}
