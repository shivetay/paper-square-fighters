import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/net/server_endpoint.dart';

void main() {
  test('serwer lokalny: bez TLS, porty Nakamy, domyślny klucz', () {
    for (final host in ['127.0.0.1', 'localhost', '::1', '10.0.2.2', '192.168.1.10', '172.16.0.1', '172.31.255.1']) {
      final e = ServerEndpoint(host);
      expect((e.ssl, e.httpPort, e.grpcPort, e.serverKey), (false, 7350, 7349, 'defaultkey'), reason: host);
    }
  });

  test('każdy inny adres: tylko TLS na 443 i nigdy domyślny klucz', () {
    for (final host in [
      'game.example.com',
      '8.8.8.8',
      '172.15.0.1',
      '172.32.0.1',
      '192.169.0.1',
      '10.0.0.1.example.com',
      '10.example.com',
      'localhost.example.com',
      '10.0.0.999',
    ]) {
      final e = ServerEndpoint(host);
      expect((e.ssl, e.httpPort, e.grpcPort), (true, 443, 443), reason: host);
      expect(e.serverKey, isNot('defaultkey'), reason: host);
    }
  });

  test('budowa bez klucza nie łączy się z serwerem z internetu', () {
    expect(const ServerEndpoint('game.example.com').client, throwsStateError);
  });
}
