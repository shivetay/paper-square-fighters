// Ranking punktowy (ADR 0011): odczyt tablic Nakamy i wynik meczu rankingowego z RESULT.
// Tablice zapisuje tylko serwer; klient je wyłącznie czyta (odczyt leaderboardu jest publiczny).

import 'package:nakama/nakama.dart';

import 'nakama_service.dart';

/// Leaderboard Nakamy dla trybu; te same nazwy co LEADERBOARDS w server/src/ranking.ts.
String leaderboardFor(GameMode mode) => mode == GameMode.frenzy ? 'frenzy_points' : 'moment_points';

/// Ile rekordów listy głównej i ile sąsiadów wokół gracza pobieramy.
const rankingTopLimit = 100;
const rankingAroundLimit = 5;

/// Jeden wiersz tablicy.
class RankingEntry {
  const RankingEntry({required this.rank, required this.userId, required this.name, required this.points, required this.wins});

  final int rank;
  final String userId;
  final String name; // nazwa konta Nakamy
  final int points;
  final int wins; // subscore: liczba wygranych

  static RankingEntry fromRecord(LeaderboardRecord r) => RankingEntry(
        rank: r.rank,
        userId: r.ownerId ?? '',
        name: r.username ?? '',
        points: r.score,
        wins: r.subscore,
      );
}

/// Tablica jednego trybu: top 100 i gracz z sąsiadami. [me] null = gracz nie ma jeszcze rekordu.
class RankingPage {
  const RankingPage({required this.top, required this.around, required this.me});

  final List<RankingEntry> top;
  final List<RankingEntry> around;
  final RankingEntry? me;
}

/// Źródło tablic: Nakama albo atrapa w testach.
abstract interface class RankingSource {
  /// Identyfikator gracza, którego wiersz jest zakreślony. Dostępny po pierwszym odczycie.
  String? get userId;

  Future<RankingPage> load(GameMode mode);

  /// Własne punkty w trybie; 0, gdy gracz nie ma jeszcze rekordu.
  Future<int> myPoints(GameMode mode);
}

/// Odczyt tablic przez REST Nakamy, na tym samym koncie co mecz (NakamaService.appDeviceId).
class NakamaRanking implements RankingSource {
  NakamaRanking(this.host);

  final String host;
  Session? _session;
  NakamaBaseClient? _client;

  @override
  String? get userId => _session?.userId;

  Future<(NakamaBaseClient, Session)> _connect() async {
    final client = _client ??= getNakamaClient(host: host, ssl: false, serverKey: NakamaService.serverKey);
    final s = _session;
    if (s != null && !s.isExpired) return (client, s);
    final fresh = await client.authenticateDevice(deviceId: NakamaService.appDeviceId, create: true);
    _session = fresh;
    return (client, fresh);
  }

  @override
  Future<RankingPage> load(GameMode mode) async {
    final (client, session) = await _connect();
    final board = leaderboardFor(mode);
    final top = await client.listLeaderboardRecords(
        session: session, leaderboardName: board, ownerIds: [session.userId], limit: rankingTopLimit);
    final mine = top.ownerRecords.where((r) => r.ownerId == session.userId).firstOrNull;
    var around = const <RankingEntry>[];
    if (mine != null) {
      final near = await client.listLeaderboardRecordsAroundOwner(
          session: session, leaderboardName: board, ownerId: session.userId, limit: rankingAroundLimit);
      around = near.records.map(RankingEntry.fromRecord).toList();
    }
    return RankingPage(
      top: top.records.map(RankingEntry.fromRecord).toList(),
      around: around,
      me: mine == null ? null : RankingEntry.fromRecord(mine),
    );
  }

  @override
  Future<int> myPoints(GameMode mode) async {
    final (client, session) = await _connect();
    final list = await client.listLeaderboardRecords(
        session: session, leaderboardName: leaderboardFor(mode), ownerIds: [session.userId], limit: 1);
    return list.ownerRecords.where((r) => r.ownerId == session.userId).firstOrNull?.score ?? 0;
  }
}

/// Powód meczu bez punktów mimo wyniku; te same wartości co PointsBlock w server/src/ranking.ts.
enum PointsBlock {
  pairLimit('pair_limit', 'pair limit'),
  flagged('flagged', 'under review');

  const PointsBlock(this.wire, this.label);

  final String wire; // wartość pola `blocked` w RESULT
  final String label; // dopisek na kartce wyniku

  static PointsBlock? parse(Object? v) => values.where((b) => b.wire == v).firstOrNull;
}

/// Punkty gracza z RESULT meczu rankingowego: `points: {<userId>: {gained, total, blocked?}}`.
/// null w meczu bez punktów (bot, wyzwanie) albo gdy serwer nie zdołał zapisać wyniku.
({int gained, int total, PointsBlock? blocked})? matchPoints(Map<String, dynamic> result, String userId) {
  final all = result['points'];
  if (all is! Map) return null;
  final mine = all[userId];
  if (mine is! Map) return null;
  final gained = mine['gained'];
  final total = mine['total'];
  if (gained is! num || total is! num) return null;
  return (gained: gained.toInt(), total: total.toInt(), blocked: PointsBlock.parse(mine['blocked']));
}

/// „42 pts”, „1 pt”.
String pointsText(int points) => points == 1 ? '1 pt' : '$points pts';

/// Linia na kartce wyniku: „+3 · 42 pts”, a przy meczu bez punktów z powodem „+0 · 42 pts (pair limit)”.
String pointsLine(int gained, int total, [PointsBlock? blocked]) =>
    '+$gained · ${pointsText(total)}${blocked == null ? '' : ' (${blocked.label})'}';
