// Ranking punktowy (ADR 0011): odczyt tablic Nakamy i wynik meczu rankingowego z RESULT.
// Tablice zapisuje tylko serwer; klient je wyłącznie czyta (odczyt leaderboardu jest publiczny).

import 'dart:math';

import 'package:nakama/nakama.dart';

import 'account.dart';
import 'nakama_service.dart';

/// Leaderboard Nakamy dla trybu; te same nazwy co LEADERBOARDS w server/src/ranking.ts.
String leaderboardFor(GameMode mode) => '${mode.name}_points';

/// Ile rekordów listy głównej i ile sąsiadów wokół gracza pobieramy.
const rankingTopLimit = 100;
const rankingAroundLimit = 5;

/// Jeden wiersz tablicy.
class RankingEntry {
  const RankingEntry({required this.rank, required this.userId, required this.name, required this.points, required this.wins});

  final int rank;
  final String userId;
  final String name; // aktualny nick
  final int points;
  final int wins; // subscore: liczba wygranych

  /// [nicks] to aktualne nicki po userId; nazwa w rekordzie pochodzi z chwili zapisu punktów.
  static RankingEntry fromRecord(LeaderboardRecord r, Map<String, String> nicks) => RankingEntry(
        rank: r.rank,
        userId: r.ownerId ?? '',
        name: nicks[r.ownerId] ?? r.username ?? '',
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

/// Numer 1 zakończonego roku w Hall of Fame (ADR 0024).
class Champion {
  const Champion({required this.year, required this.nick, this.mine = false});

  final int year;
  final String nick; // aktualny nick
  final bool mine;
}

/// Odpowiedź RPC `get_hall_of_fame`: `{<tryb>: [{year, nick, mine}]}`, lata od najnowszego.
Map<GameMode, List<Champion>> parseHallOfFame(Map<String, dynamic> raw) => {
      for (final mode in GameMode.values)
        mode: [
          for (final c in (raw[mode.name] as List? ?? const []).cast<Map<String, dynamic>>())
            Champion(year: c['year'] as int, nick: c['nick'] as String, mine: c['mine'] == true),
        ],
    };

/// Źródło tablic: Nakama albo atrapa w testach.
abstract interface class RankingSource {
  /// Identyfikator gracza, którego wiersz jest zakreślony. Dostępny po pierwszym odczycie.
  String? get userId;

  Future<RankingPage> load(GameMode mode);

  /// Własne punkty w trybie; 0, gdy gracz nie ma jeszcze rekordu.
  Future<int> myPoints(GameMode mode);

  /// Mistrzowie zakończonych lat, dla każdego trybu od najnowszego roku.
  Future<Map<GameMode, List<Champion>>> hallOfFame();
}

/// Odczyt tablic przez REST Nakamy, na tym samym koncie co mecz.
class NakamaRanking implements RankingSource {
  NakamaRanking(this._api);

  final NakamaApi _api;

  @override
  String? get userId => _api.userId;

  Future<Map<String, String>> _nicks(Iterable<LeaderboardRecord> records) async {
    final ids = records.map((r) => r.ownerId).nonNulls.toSet().toList();
    final nicks = <String, String>{};
    // Serwer przyjmuje najwyżej 100 identyfikatorów na zapytanie (NICKS_MAX w server/src/profile.ts).
    for (var i = 0; i < ids.length; i += 100) {
      final res = await _api.rpc('get_nicks', {'ids': ids.sublist(i, min(i + 100, ids.length))});
      nicks.addAll(res.cast<String, String>());
    }
    return nicks;
  }

  @override
  Future<RankingPage> load(GameMode mode) async {
    final session = await _api.session();
    final client = _api.client;
    final board = leaderboardFor(mode);
    final top = await client.listLeaderboardRecords(
        session: session, leaderboardName: board, ownerIds: [session.userId], limit: rankingTopLimit);
    final mine = top.ownerRecords.where((r) => r.ownerId == session.userId).firstOrNull;
    var around = const <LeaderboardRecord>[];
    if (mine != null) {
      final near = await client.listLeaderboardRecordsAroundOwner(
          session: session, leaderboardName: board, ownerId: session.userId, limit: rankingAroundLimit);
      around = near.records;
    }
    final nicks = await _nicks([...top.records, ...around, if (mine != null) mine]);
    RankingEntry entry(LeaderboardRecord r) => RankingEntry.fromRecord(r, nicks);
    return RankingPage(
      top: top.records.map(entry).toList(),
      around: around.map(entry).toList(),
      me: mine == null ? null : entry(mine),
    );
  }

  @override
  Future<int> myPoints(GameMode mode) async {
    final session = await _api.session();
    final list = await _api.client.listLeaderboardRecords(
        session: session, leaderboardName: leaderboardFor(mode), ownerIds: [session.userId], limit: 1);
    return list.ownerRecords.where((r) => r.ownerId == session.userId).firstOrNull?.score ?? 0;
  }

  @override
  Future<Map<GameMode, List<Champion>>> hallOfFame() async =>
      parseHallOfFame(await _api.rpc('get_hall_of_fame'));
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
