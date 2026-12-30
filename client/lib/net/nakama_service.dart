// Połączenie z Nakamą: logowanie, kolejka, mecz z botem, synchronizacja zegara, wiadomości meczu.
// Protokół (opcodes) opisany w docs/02-architektura.md i server/src/match.ts.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:nakama/nakama.dart';

import 'account.dart';
import 'cosmetics.dart';
import 'server_endpoint.dart';

class Op {
  static const tap = 1;
  static const stateDelta = 2;
  static const phase = 3;
  static const result = 4;
  static const sync = 6;
  static const moment = 7;
  static const momentResult = 8;
  static const ping = 9; // serwer mierzy RTT; klient odpowiada od razu
  static const pong = 10;
  static const ready = 11; // „Gotowy!” przed meczem z matchmakera; serwer odsyła {ready: userId[]}
  static const emote = 12; // {emote}: od gracza do serwera, od serwera tylko do rywala
  static const snapshot = 13; // pełny stan meczu po powrocie (ADR 0031)
  static const rival = 14; // {away}: rywal stracił połączenie albo wrócił
}

/// Połączenie z trwającym meczem (ADR 0031).
enum MatchLink {
  online,
  reconnecting, // cisza z serwera: aplikacja sama próbuje wrócić
  lost, // nie udało się wrócić na czas albo mecz już się skończył
}

/// Tryb gry: wartość `mode` w kolejce matchmakera i w RPC (ADR 0009, 0019).
enum GameMode {
  moment('Moment'),
  frenzy('Frenzy'),
  combo('Combo');

  const GameMode(this.label);

  final String label; // nazwa na ekranie
}

/// Wiadomość meczu z serwera: opcode + JSON.
class MatchMessage {
  const MatchMessage(this.op, this.body);

  final int op;
  final Map<String, dynamic> body;
}

/// Serwer nie wpuścił do kolejki: brak energii (ADR 0017).
class QueueRefused implements Exception {
  const QueueRefused();
}

/// Otwiera gniazdo na serwerze [host] z tokenem [token]; [onClosed] zgłasza jego koniec albo błąd.
typedef SocketOpener = NakamaWebsocketClient Function(String host, String token, void Function() onClosed);

NakamaWebsocketClient _openWebsocket(String host, String token, void Function() onClosed) {
  final server = ServerEndpoint(host);
  // Nieudane połączenie zgłasza też błąd, którego biblioteka nie pozwala obsłużyć; bez strefy byłby to raport awarii.
  return runZonedGuarded(
    () => NakamaWebsocketClient.init(
      // Osobne gniazdo na każde połączenie: biblioteka trzyma gniazda pod kluczem i oddaje istniejące.
      key: 'match-${DateTime.now().microsecondsSinceEpoch}',
      host: host,
      port: server.httpPort,
      ssl: server.ssl,
      token: token,
      onDone: onClosed,
      onError: (_) => onClosed(),
    ),
    (_, __) {},
  )!;
}

/// Gniazdo padło albo nie odpowiada.
class _SocketLost implements Exception {
  const _SocketLost();
}

/// Serwer nie wpuścił do meczu: już przepadł albo jest dla innych graczy.
class JoinRefused implements Exception {
  const JoinRefused();
}

class NakamaService {
  /// Mecz na sesji [_api], tej samej co menu: osobne logowanie obok trwającego baza odrzuca, gdy konto dopiero powstaje.
  /// [openSocket] podstawia gniazdo w testach.
  NakamaService(this._api, {SocketOpener openSocket = _openWebsocket}) : _openClient = openSocket;

  /// Osobny gracz z nowym kontem (narzędzia z kilkoma graczami w jednym procesie).
  factory NakamaService.newPlayer(String host) {
    final device = newDeviceId();
    return NakamaService(NakamaApi(host, () async => device));
  }

  final NakamaApi _api;
  final SocketOpener _openClient;
  String get host => _api.host;

  /// Losowy identyfikator konta (128 bitów). Działa jak hasło, więc generator jest kryptograficzny.
  static String newDeviceId() {
    final rng = Random.secure();
    return [for (var i = 0; i < 16; i++) rng.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  }

  /// Serwer wysyła PING co sekundę, więc taka cisza to zerwane połączenie.
  static const _silence = Duration(milliseconds: 2500);

  /// Tyle ciszy znosi serwer (RETURN_S w match.ts); próba zaczęta później jest ostatnia.
  static const _returnLimit = Duration(seconds: 10);
  static const _stepTimeout = Duration(seconds: 3);

  /// Przed meczem nic nie goni, a pierwsza odpowiedź czeka jeszcze na zestawienie połączenia.
  static const _lobbyStepTimeout = Duration(seconds: 5);

  late final String _device;
  late NakamaWebsocketClient _socket;
  Completer<void> _lost = Completer(); // kończy się razem z bieżącym gniazdem
  bool _closed = false;
  late Session session;
  String? matchId;

  final _links = StreamController<MatchLink>.broadcast();
  Stream<MatchLink> get links => _links.stream;
  Timer? _watch; // działa w trakcie meczu, poza powrotem
  bool _reconnecting = false;
  DateTime _lastPing = DateTime.now();

  /// Przesunięcie zegara: czas serwera = czas lokalny + offset.
  int clockOffsetMs = 0;

  final _messages = StreamController<MatchMessage>.broadcast();
  Stream<MatchMessage> get messages => _messages.stream;
  final List<_SyncSample> _sync = [];
  StreamSubscription<MatchData>? _data;

  String get userId => session.userId;
  int get serverNow => DateTime.now().millisecondsSinceEpoch + clockOffsetMs;

  Future<void> connect() async {
    _device = await _api.deviceId();
    session = await _api.session();
    _openSocket();
  }

  void _openSocket() {
    final zone = Zone.current;
    final lost = _lost = Completer<void>();
    late final NakamaWebsocketClient socket;
    socket = _openClient(host, session.token, () => zone.run(() {
          if (!lost.isCompleted) lost.complete();
          if (identical(socket, _socket)) _reconnect();
        }));
    _socket = socket;
    _data = socket.onMatchData.listen((d) {
      if (d.matchId != matchId) return;
      final body = jsonDecode(utf8.decode(d.data ?? const [])) as Map<String, dynamic>;
      if (d.opCode == Op.sync) return _onSync(body);
      if (d.opCode == Op.ping) {
        _lastPing = DateTime.now();
        return _send(Op.pong, {'s': body['s']});
      }
      // Koniec meczu: dalsza cisza jest w porządku.
      if (d.opCode == Op.result || (d.opCode == Op.phase && body['phase'] == 'dropped')) _stopWatch();
      _messages.add(MatchMessage(d.opCode, body));
    });
  }

  /// Pilnuje ciszy od PING, bo ten idzie tylko do bieżącej sesji gracza: gdy go nie ma, serwer uważa gracza
  /// za nieobecnego, nawet jeśli dochodzą inne wiadomości meczu.
  void _startWatch() {
    _stopWatch();
    _lastPing = DateTime.now();
    _watch = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (DateTime.now().difference(_lastPing) >= _silence) _reconnect();
    });
  }

  void _stopWatch() {
    _watch?.cancel();
    _watch = null;
  }

  /// Wraca do meczu nowym gniazdem. Bez `leaveMatch` na starym: to byłby walkower.
  Future<void> _reconnect() async {
    final id = matchId;
    if (id == null || _watch == null) return;
    _stopWatch();
    _reconnecting = true;
    _links.add(MatchLink.reconnecting);
    for (var last = false; !last;) {
      // Po powrocie aplikacji z tła limit mógł już minąć: i tak jest jeszcze jedna próba.
      last = DateTime.now().difference(_lastPing) >= _returnLimit;
      final joined = await _tryReturn(id);
      if (matchId != id) return; // gracz wyszedł w trakcie
      if (joined == true) {
        _reconnecting = false;
        _startWatch();
        _links.add(MatchLink.online);
        unawaited(syncClock());
        return;
      }
      if (joined == false) break;
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (matchId != id) return;
    }
    matchId = null;
    _links.add(MatchLink.lost);
  }

  /// Jedna próba powrotu: true = w meczu, false = serwer odmówił (mecz się skończył), null = brak połączenia.
  Future<bool?> _tryReturn(String id) async {
    try {
      await _renewSession();
      if (matchId != id) return null;
      _openSocket();
      return (await _socket.joinMatch(id).timeout(_stepTimeout)).matchId.isNotEmpty;
    } catch (_) {
      return null;
    }
  }

  /// Token żyje krócej niż mecz z kolejką, a klient API może trzymać martwe połączenie, stąd nowe logowanie.
  Future<void> _renewSession() async {
    _dropSocket();
    session = await _api.freshClient().authenticateDevice(deviceId: _device, create: false).timeout(_stepTimeout);
  }

  /// Żądanie przed meczem. Biblioteka nie kończy żądań wysłanych do gniazda, które padło, stąd [_SocketLost].
  Future<T> _request<T>(Future<T> Function(NakamaWebsocketClient socket) send) async {
    final lost = _lost;
    if (lost.isCompleted) throw const _SocketLost();
    return Future.any([send(_socket), _whenLost<T>()]).timeout(_lobbyStepTimeout, onTimeout: () {
      if (!lost.isCompleted) lost.complete();
      throw const _SocketLost();
    });
  }

  Future<T> _whenLost<T>() => _lost.future.then((_) => throw const _SocketLost());

  /// Odpina gniazdo i zamyka je w tle: martwe zamyka się kilka sekund.
  void _dropSocket() {
    _data?.cancel();
    _socket.close().ignore();
  }

  /// Szybki mecz: kolejka trybu [mode], a bez przeciwnika po [wait] mecz z botem na serwerze.
  /// Po zerwaniu połączenia łączy się od nowa: wchodzi do znalezionego meczu albo szuka dalej; [wait] liczy się od początku szukania.
  /// Rzuca [QueueRefused], gdy serwer odmówi wejścia do kolejki, a inny błąd, gdy połączenie nie wraca.
  Future<bool> findMatch({GameMode mode = GameMode.moment, Duration wait = const Duration(seconds: 10)}) async {
    final waited = Completer<void>();
    final waitTimer = Timer(wait, waited.complete);
    var giveUp = false;
    Timer? limit;
    String? rival; // znaleziony mecz z człowiekiem; rywal już w nim czeka
    try {
      for (;;) {
        // Po powrocie aplikacji z tła limit mógł już minąć: i tak jest jeszcze jedna próba.
        final last = giveUp;
        try {
          if (_lost.isCompleted) await _reopen();
          if (rival == null && !waited.isCompleted) rival = await _queue(mode, waited.future);
          await _join(rival ?? await createBotMatch('normal', mode: mode));
          return rival == null;
        } on JoinRefused {
          if (rival == null) rethrow;
          rival = null; // przepadł w czasie przerwy
        } on _SocketLost {
          if (_closed || last) rethrow;
          limit ??= Timer(_returnLimit, () => giveUp = true);
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    } finally {
      waitTimer.cancel();
      limit?.cancel();
    }
  }

  /// Nowe gniazdo w miejsce zerwanego przed meczem.
  Future<void> _reopen() async {
    if (_closed) throw const _SocketLost();
    try {
      await _renewSession();
    } catch (_) {
      throw const _SocketLost();
    }
    if (_closed) throw const _SocketLost(); // gracz wyszedł w trakcie
    _openSocket();
  }

  /// Czeka w kolejce trybu [mode] na mecz z człowiekiem; null, gdy minął czas [waited].
  Future<String?> _queue(GameMode mode, Future<void> waited) async {
    final matched = Completer<String?>();
    final sub = _socket.onMatchmakerMatched.listen((m) {
      if (!matched.isCompleted && m.matchId != null) matched.complete(m.matchId);
    });
    try {
      // Osobna kolejka na tryb: dobiera tylko zgłoszenia z tym samym `mode`. Własne konto jest wykluczone, bo po
      // zerwaniu połączenia serwer jeszcze przez chwilę trzyma w kolejce poprzednie zgłoszenie gracza.
      final player = userId.replaceAll('-', '');
      final ticket = await _request((socket) => socket.addMatchmaker(
          minCount: 2,
          maxCount: 2,
          query: '+properties.mode:${mode.name} -properties.player:$player',
          stringProperties: {'mode': mode.name, 'player': player}));
      // Biblioteka nie zgłasza błędu, gdy serwer odmówi: zwraca wtedy pusty bilet.
      if (ticket.ticket.isEmpty) throw const QueueRefused();
      final id = await Future.any([matched.future, waited.then((_) => null), _whenLost<String?>()]);
      if (id == null) await _request((socket) => socket.removeMatchmaker(ticket.ticket));
      return id;
    } finally {
      sub.cancel().ignore();
    }
  }

  /// Tworzy mecz z botem na serwerze; wejść do niego może tylko ten gracz.
  Future<String> createBotMatch(String level, {GameMode mode = GameMode.moment}) async {
    final res = await _request(
        (socket) => socket.rpc(id: 'create_bot_match', payload: jsonEncode({'level': level, 'mode': mode.name})));
    return (jsonDecode(res.payload) as Map<String, dynamic>)['matchId'] as String;
  }

  /// Wejście do istniejącego meczu po identyfikatorze (turniej, pokój wyzwania). Rzuca [JoinRefused], gdy serwer odmówi.
  Future<void> joinExisting(String id) => _join(id);

  Future<void> _join(String id) async {
    // matchId przed wejściem: serwer rozsyła fazę (np. `ready`) już w trakcie wejścia,
    // a wiadomości z innym matchId są odrzucane.
    matchId = id;
    try {
      // Biblioteka nie zgłasza błędu, gdy serwer odmówi wejścia: zwraca wtedy pusty mecz.
      final match = await _request((socket) => socket.joinMatch(id));
      if (match.matchId.isEmpty) throw const JoinRefused();
    } catch (_) {
      matchId = null;
      rethrow;
    }
    _startWatch();
    await syncClock();
  }

  /// Synchronizacja zegara jak w NTP: kilka pingów, mediana przesunięcia z próbek o najkrótszym RTT.
  Future<void> syncClock({int samples = 6}) async {
    _sync.clear();
    for (var i = 0; i < samples; i++) {
      _send(Op.sync, {'c': DateTime.now().millisecondsSinceEpoch});
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (_sync.isEmpty) return;
    _sync.sort((a, b) => a.rtt.compareTo(b.rtt));
    final best = _sync.take(max(1, _sync.length ~/ 2)).map((s) => s.offset).toList()..sort();
    clockOffsetMs = best[best.length ~/ 2];
  }

  void _onSync(Map<String, dynamic> body) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final c = (body['c'] as num).toInt();
    final s = (body['s'] as num).toInt();
    final rtt = now - c;
    _sync.add(_SyncSample(rtt, s - (c + rtt ~/ 2)));
  }

  /// „Gotowy!” w fazie potwierdzania. Serwer liczy je raz i tylko w tej fazie.
  void ready() => _send(Op.ready, {});

  /// Tap w Momencie: czas tapu w zegarze serwera (serwer sam ocenia).
  void tap(int momentId, int localMs) => _send(Op.tap, {'momentId': momentId, 'at': localMs + clockOffsetMs});

  /// Szał: paczka z liczbą tapów z ostatnich 100 ms. Serwer obcina ją do 0–2 i sam wybiera kratki.
  void frenzyTaps(int n) => _send(Op.tap, {'n': n});

  /// Emotka dla rywala. Serwer przekaże ją, gdy gracz ją ma i nie przekroczył limitu (ADR 0022).
  void emote(Emote e) => _send(Op.emote, {'emote': e.name});

  void _send(int op, Map<String, dynamic> body) {
    final id = matchId;
    if (id == null || _reconnecting) return; // zaległe tapy przepadają, serwer i tak by je odrzucił
    _socket.sendMatchData(matchId: id, opCode: op, data: utf8.encode(jsonEncode(body)));
  }

  /// Celowe wyjście: w trakcie meczu to od razu walkower.
  Future<void> leave() async {
    final id = matchId;
    matchId = null;
    _stopWatch();
    // Na martwym gnieździe odpowiedź nigdy nie przyjdzie.
    if (id != null) await _socket.leaveMatch(id).timeout(const Duration(seconds: 2), onTimeout: () {});
  }

  Future<void> close() async {
    _closed = true;
    if (!_lost.isCompleted) _lost.complete(); // kończy szukanie w toku
    matchId = null;
    _stopWatch();
    _dropSocket();
    await _links.close();
    await _messages.close();
  }
}

class _SyncSample {
  const _SyncSample(this.rtt, this.offset);

  final int rtt;
  final int offset;
}
