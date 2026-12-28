// Sprawdzenie profilu na prawdziwym serwerze: losowy nick, zmiana i odmowy, próby ominięcia RPC,
// usunięcie konta, także w trakcie meczu rankingowego. Wymaga działającego serwera. Użycie: dart run tool/profile_smoke.dart [host]
// Serwer z internetu wymaga klucza: dart run -DNAKAMA_SERVER_KEY=... tool/profile_smoke.dart <host>

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:paper_square_fighters/net/account.dart';
import 'package:paper_square_fighters/net/cosmetics.dart';
import 'package:paper_square_fighters/net/nakama_service.dart';
import 'package:paper_square_fighters/net/purchases.dart';
import 'package:paper_square_fighters/net/ranking.dart';
import 'package:paper_square_fighters/net/server_endpoint.dart';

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
  await a.setAvatar(3);
  _check((await a.load()).avatar == 3, 'zapis awatara');

  // Kosmetyki (ADR 0022): wybór tylko z darmowych i posiadanych, a posiadania klient sobie nie dopisze.
  final looks = NakamaCosmetics(apiA);
  final fresh = await looks.load();
  _check(fresh.owned.isEmpty && fresh.sameChoice(const Cosmetics()), 'nowy gracz ma darmowe kosmetyki');
  await looks.save(fresh.withEmote(Emote.fast));
  _check((await looks.load()).emotes.last == Emote.fast, 'zapis wyboru emotek');
  _check(await _refused(() => a.setAvatar(8)), 'płatny awatar bez zakupu odrzucony');
  _check(await _refused(() => looks.save(fresh.withEmote(Emote.wave))), 'płatna emotka bez zakupu odrzucona');
  _check(await _refused(() => looks.save(fresh.withBoard(BoardPaper.lined))), 'płatna kartka bez zakupu odrzucona');
  _check(await _refused(() => looks.save(fresh.withPen(CellPen.splat))), 'płatny styl rysowania bez zakupu odrzucony');
  for (final t in GameTheme.values.where((t) => !t.free)) {
    _check(await _refused(() => looks.save(fresh.withTheme(t))), 'płatny motyw ${t.name} bez zakupu odrzucony');
  }

  // Zakupy (ADR 0033, ADR 0036): bez potwierdzenia Google nie ma uprawnienia, a serwer bez kluczy zakupów nie przyjmuje.
  final purchases = NakamaPurchases(apiA);
  Future<bool> nothing() async {
    final now = await purchases.load();
    return !now.removeAds && now.packs.isEmpty && (await looks.load()).owned.isEmpty;
  }

  _check(await nothing(), 'nowy gracz nie ma zakupów');
  for (final product in [removeAdsProduct, avatarsProduct, themesProduct]) {
    try {
      await purchases.claimPermanent(product, 'zmyslony-token-zakupu', restore: true);
      _check(false, 'zmyślony zakup $product odrzucony');
    } on PurchaseRefused catch (e) {
      _check(await nothing(), 'zmyślony zakup $product odrzucony (${e.error.wire})');
    }
  }

  // Wbudowane API Nakamy omija filtr i czyszczenie danych, więc serwer musi je odrzucać.
  final token = 'Bearer ${(await apiA.session()).token}';
  final key = 'Basic ${base64Encode(utf8.encode('${ServerEndpoint(host).serverKey}:'))}';
  _check(await _status(host, 'PUT', '/v2/account', token, {'username': 'oszust', 'display_name': 'oszust'}) >= 400,
      'zapis konta z pominięciem RPC odrzucony');
  for (final path in [
    for (final store in ['apple', 'google', 'huawei', 'facebookinstant', 'samsung']) 'purchase/$store',
    for (final store in ['apple', 'google']) 'subscription/$store',
    'subscription',
  ]) {
    _check(await _status(host, 'POST', '/v2/iap/$path', token, {'receipt': 'x', 'purchase': 'x'}) == 404,
        'wbudowane iap/$path zamknięte');
  }
  _check(await _status(host, 'GET', '/v2/iap/subscription/$removeAdsProduct', token) == 404,
      'wbudowany odczyt subskrypcji zamknięty');
  _check(await _status(host, 'DELETE', '/v2/account', token) >= 400, 'usunięcie konta z pominięciem RPC odrzucone');
  _check((await a.load()).nick == nick, 'nick i konto bez zmian');
  _check(
      await _status(host, 'PUT', '/v2/storage', token, {
            'objects': [
              {'collection': 'cosmetics', 'key': 'owned', 'value': '{"items":["avatar:8"]}'}
            ]
          }) >=
          400,
      'dopisanie sobie kosmetyku w storage odrzucone');
  _check((await looks.load()).owned.isEmpty, 'posiadane rzeczy bez zmian');
  for (final (path, body) in [
    ('email', {'email': 'a@example.com', 'password': 'haslo12345'}),
    ('custom', {'id': 'custom-1234567890'}),
  ]) {
    _check(await _status(host, 'POST', '/v2/account/authenticate/$path?create=true&username=oszust', key, body) >= 400,
        'logowanie $path odrzucone');
  }
  for (final (path, body) in [
    ('link/email', {'email': 'a@example.com', 'password': 'haslo12345'}),
    ('link/custom', {'id': 'custom-1234567890'}),
    ('link/device', {'id': NakamaService.newDeviceId()}),
    ('unlink/device', {'id': idA}),
  ]) {
    _check(await _status(host, 'POST', '/v2/account/$path', token, body) >= 400, '$path odrzucone');
  }

  // Google (ADR 0013): bez prawdziwego tokenu da się sprawdzić tylko odmowy.
  for (final send in [a.linkGoogle, a.switchToGoogle]) {
    final error = await _googleRefusal(send);
    _check(error == GoogleError.token || error == GoogleError.unavailable, 'podrobiony token Google: ${error?.name}');
  }
  _check((await a.load()).nick == nick, 'profil bez zmian po odmowie Google');
  for (final path in ['authenticate/google', 'link/google']) {
    final auth = path.startsWith('auth') ? key : token;
    _check(await _status(host, 'POST', '/v2/account/$path', auth, {'token': 'a.b.c'}) == 404, 'wbudowane $path odrzucone');
  }
  // Wbudowane listy graczy oddają identyfikator konta Google, więc są zamknięte; nicki daje get_nicks.
  final me = (await apiA.session()).userId;
  for (final path in ['user?ids=$me', 'friend', 'friend/friends', 'group/$me/user']) {
    _check(await _status(host, 'GET', '/v2/$path', token) == 404, 'lista graczy $path zamknięta');
  }
  final nicks = await apiA.rpc('get_nicks', {'ids': [me]});
  _check(nicks.length == 1 && nicks[me] == nick, 'get_nicks zwraca tylko nick');

  final cheat = NakamaService.newDeviceId();
  await _status(host, 'POST', '/v2/account/authenticate/device?create=true&username=oszust', key, {'id': cheat});
  final cheater = NakamaProfile(NakamaApi(host, () async => cheat));
  _check(!(await cheater.load()).nick.contains('oszust'), 'nazwa podana przy logowaniu zignorowana');

  await a.deleteAccount();
  final again = await NakamaProfile(NakamaApi(host, () async => idA)).load();
  _check(again.nick != nick && again.avatar == null, 'po usunięciu ten sam identyfikator daje nowe, puste konto');
  _check((await b.setNick(nick)).nick == nick, 'nick usuniętego konta jest znowu wolny');
  await _deleteDuringMatch(host);
  stdout.writeln('OK');
  exit(0);
}

Future<bool> _refused(Future<void> Function() send) async {
  try {
    await send();
    return false;
  } on AvatarRefused {
    return true;
  } on CosmeticsRefused {
    return true;
  }
}

Future<GoogleError?> _googleRefusal(Future<Profile> Function(String) send) async {
  try {
    await send('a.b.c');
    return null;
  } on GoogleRefused catch (e) {
    return e.error;
  }
}

/// Gracz usuwa konto w trakcie meczu rankingowego. Nakama go rozłącza, mecz kończy się walkowerem
/// i nie może zapisać nic o usuniętym koncie.
Future<void> _deleteDuringMatch(String host) async {
  final ids = [NakamaService.newDeviceId(), NakamaService.newDeviceId()];
  final nets = [for (final id in ids) NakamaService(NakamaApi(host, () async => id))];
  final fight = Completer<void>();
  final result = Completer<Map<String, dynamic>>();
  for (final n in nets) {
    await n.connect();
    n.messages.listen((m) {
      if (m.op == Op.phase && m.body['phase'] == 'ready') n.ready();
      if (m.op == Op.phase && m.body['phase'] == 'fight' && !fight.isCompleted) fight.complete();
      if (m.op == Op.result && n == nets[1] && !result.isCompleted) result.complete(m.body);
    });
  }
  final vsBot = await Future.wait(nets.map((n) => n.findMatch(mode: GameMode.frenzy)));
  _check(!vsBot.contains(true), 'mecz rankingowy dwóch graczy');
  final (deleted, rival) = (nets[0].userId, nets[1].userId);
  await fight.future.timeout(const Duration(seconds: 20));
  final taps = Timer.periodic(const Duration(milliseconds: 110), (_) => nets[0].frenzyTaps(1));
  await NakamaProfile(NakamaApi(host, () async => ids[0])).deleteAccount();
  final body = await result.future.timeout(const Duration(seconds: 60));
  taps.cancel();
  final who = body['winner'] == deleted ? 'usunięte konto' : 'rywal';
  stdout.writeln('mecz po usunięciu konta: ${body['reason']}, wygrywa $who');
  _check(matchPoints(body, deleted) == null && matchPoints(body, rival) != null, 'punkty w RESULT tylko dla rywala');
  final page = await NakamaRanking(NakamaApi(host, () async => ids[1])).load(GameMode.frenzy);
  _check(page.top.every((e) => e.userId != deleted), 'usunięte konto nie wróciło na tablicę');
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
  final server = ServerEndpoint(host);
  final client = HttpClient();
  final req = await client.openUrl(method, Uri.parse('${server.ssl ? 'https' : 'http'}://$host:${server.httpPort}$path'));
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
