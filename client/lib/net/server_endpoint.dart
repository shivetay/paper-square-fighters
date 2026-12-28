// Adres serwera Nakamy: port, szyfrowanie i klucz zależnie od tego, czy serwer jest lokalny.

import 'package:nakama/nakama.dart';

/// Serwer lokalny (ten komputer, emulator, sieć domowa) działa bez TLS i z domyślnym kluczem.
/// Każdy inny adres łączy się wyłącznie po TLS na porcie 443, z kluczem z budowy aplikacji.
class ServerEndpoint {
  const ServerEndpoint(this.host);

  final String host;

  /// Publiczny klucz serwera: --dart-define=NAKAMA_SERVER_KEY=... (docs/WYDANIE.md).
  static const _publicKey = String.fromEnvironment('NAKAMA_SERVER_KEY');

  bool get ssl => !_isLocal(host);
  int get httpPort => ssl ? 443 : 7350;
  int get grpcPort => ssl ? 443 : 7349;
  String get serverKey => ssl ? _publicKey : 'defaultkey';

  /// Klient API: gRPC na telefonie, REST w przeglądarce. Biblioteka trzyma klientów pod kluczem,
  /// więc kluczem jest adres: po zmianie serwera w ustawieniach nie wraca klient poprzedniego.
  NakamaBaseClient client() {
    if (serverKey.isEmpty) throw StateError('build without NAKAMA_SERVER_KEY cannot use a public server');
    return getNakamaClient(
        key: host, host: host, ssl: ssl, httpPort: httpPort, grpcPort: grpcPort, serverKey: serverKey);
  }

  /// Klient z nowym połączeniem, przez HTTP: po zmianie sieci [client] może czekać na odpowiedź w martwym.
  NakamaBaseClient freshClient() => NakamaRestApiClient.init(
      key: 'fresh-${DateTime.now().microsecondsSinceEpoch}', host: host, ssl: ssl, port: httpPort, serverKey: serverKey);

  static bool _isLocal(String host) {
    if (host == 'localhost' || host == '::1') return true;
    final parts = host.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((p) => p == null || p < 0 || p > 255)) return false;
    final a = parts[0]!, b = parts[1]!;
    return a == 127 || a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168);
  }
}
