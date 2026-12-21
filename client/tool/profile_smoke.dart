// Sprawdzenie profilu na prawdziwym serwerze: losowy nick, zmiana i odmowy, próby ominięcia RPC,
// usunięcie konta. Wymaga działającego serwera. Użycie: dart run tool/profile_smoke.dart [host]

import 'dart:convert';
import 'dart:io';

import 'package:paper_square_fighters/net/account.dart';
import 'package:paper_square_fighters/net/nakama_service.dart';

Future<void> main(List<String> args) async {
  final host = args.isNotEmpty ? args.first : '127.0.0.1';
  final idA = NakamaService.newDeviceId();
  final idB = NakamaService.newDeviceId();
  final apiA = NakamaApi(host, () async => idA);
  final a = NakamaProfile(apiA);
  final b = NakamaProfile(NakamaApi(host, () async => idB));

  final start = await a.load();
  _check(RegExp(r'^[A-Z][a-z]+[A-Z][a-z]+\d{4}$').hasMatch(start.nick), 'losowy nick na start: ${start.nick}');
  _check(start.nextNickAt == 0 && start.avatar == null, 'pierwsza zmiana od razu, awatar niewybrany');

  final nick = 'Test_${DateTime.now().millisecondsSinceEpoch % 100000000}';
  final changed = await a.setNick(nick);
  _check(changed.nick == nick && changed.nextNickAt > DateTime.now().millisecondsSinceEpoch, 'zmiana nicku');
  _check(await _refusal(b, nick.toUpperCase()) == NickError.taken, 'zajęty bez względu na wielkość liter');
  _check(await _refusal(b, 'kurwa_1') == NickError.profanity, 'filtr wulgaryzmów');
  _check(await _refusal(b, 'a b') == NickError.invalid, 'niedozwolone znaki');
  _check(await _refusal(a, 'InnyNick') == NickError.cooldown, 'druga zmiana przed upływem 7 dni');
  await a.setAvatar(5);
  _check((await a.load()).avatar == 5, 'zapis awatara');

  // Wbudowane API Nakamy omija filtr i czyszczenie danych, więc serwer musi je odrzucać.
  final token = 'Bearer ${(await apiA.session()).token}';
  final key = 'Basic ${base64Encode(utf8.encode('${NakamaService.serverKey}:'))}';
  _check(await _status(host, 'PUT', '/v2/account', token, {'username': 'oszust', 'display_name': 'oszust'}) >= 400,
      'zapis konta z pominięciem RPC odrzucony');
  _check(await _status(host, 'DELETE', '/v2/account', token) >= 400, 'usunięcie konta z pominięciem RPC odrzucone');
  _check((await a.load()).nick == nick, 'nick i konto bez zmian');
  for (final (path, body) in [
    ('email', {'email': 'a@example.com', 'password': 'haslo12345'}),
    ('custom', {'id': 'custom-1234567890'}),
  ]) {
    _check(await _status(host, 'POST', '/v2/account/authenticate/$path?create=true&username=oszust', key, body) >= 400,
        'logowanie $path odrzucone');
  }
  final cheat = NakamaService.newDeviceId();
  await _status(host, 'POST', '/v2/account/authenticate/device?create=true&username=oszust', key, {'id': cheat});
  final cheater = NakamaProfile(NakamaApi(host, () async => cheat));
  _check(!(await cheater.load()).nick.contains('oszust'), 'nazwa podana przy logowaniu zignorowana');

  await a.deleteAccount();
  final again = await NakamaProfile(NakamaApi(host, () async => idA)).load();
  _check(again.nick != nick && again.avatar == null, 'po usunięciu ten sam identyfikator daje nowe, puste konto');
  _check((await b.setNick(nick)).nick == nick, 'nick usuniętego konta jest znowu wolny');
  stdout.writeln('OK');
  exit(0);
}

Future<NickError?> _refusal(ProfileSource p, String nick) async {
  try {
    await p.setNick(nick);
    return null;
  } on NickRefused catch (e) {
    return e.error;
  }
}

Future<int> _status(String host, String method, String path, String auth, [Map<String, dynamic>? body]) async {
  final client = HttpClient();
  final req = await client.openUrl(method, Uri.parse('http://$host:7350$path'));
  req.headers.set('Authorization', auth);
  if (body != null) {
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(body));
  }
  final res = await req.close();
  await res.drain<void>();
  client.close();
  return res.statusCode;
}

void _check(bool ok, String what) {
  if (!ok) {
    stderr.writeln('BŁĄD: $what');
    exit(1);
  }
  stdout.writeln('$what: OK');
}
