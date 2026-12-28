// Turniej w grupie (ADR 0015): poczekalnia i drabinka z RPC `group_tournament`. O awansie decyduje serwer.

import 'nakama_service.dart' show GameMode;

/// Ilu graczy gra i od ilu jest premia; pilnuje tego serwer (server/src/tournament.ts).
const tournamentMinPlayers = 3;
const tournamentMaxPlayers = 10; // także w większej grupie
const tournamentBonusPlayers = 4;

/// Prośba gracza; bez niej RPC tylko oddaje stan.
enum TournamentAction { create, join, leave, start }

/// Jak para się skończyła; te same wartości co PairEnd na serwerze.
enum PairEnd {
  match('match'),
  lots('lots'), // los po dwóch remisach
  noShow('no_show'),
  bye('bye');

  const PairEnd(this.wire);

  final String wire;
}

class TournamentPair {
  const TournamentPair({required this.a, this.b, this.winner, this.end, this.score, this.matchId});

  final String a;
  final String? b; // null = wolny los
  final String? winner; // null przy skończonej parze: nikt nie wszedł
  final PairEnd? end; // null = jeszcze trwa
  final (int, int)? score;
  final String? matchId; // tylko w parze, którą gra ten gracz

  bool has(String? userId) => userId != null && (a == userId || b == userId);
}

class Tournament {
  const Tournament(
      {required this.id,
      required this.mode,
      required this.creator,
      required this.players,
      this.rounds = const [],
      this.expiresInMs = 0,
      this.champion,
      this.bonus = false});

  final String id;
  final GameMode mode;
  final String creator;
  final List<String> players;
  final List<List<TournamentPair>> rounds; // puste = poczekalnia
  final int expiresInMs; // do zamknięcia poczekalni
  final String? champion;
  final bool bonus;

  bool get waiting => rounds.isEmpty;

  /// Czy ten gracz czeka w poczekalni albo jeszcze nie odpadł.
  bool stillIn(String? userId) => waiting
      ? players.contains(userId)
      : rounds.last.any((p) => p.has(userId) && (p.end == null || p.winner == userId));

  /// Mecz, w którym ten gracz ma teraz zagrać.
  String? matchFor(String? userId) =>
      waiting ? null : rounds.last.where((p) => p.end == null && p.has(userId)).firstOrNull?.matchId;
}

/// Turnieje grupy: `current` to poczekalnia albo trwający turniej, `last` ostatni rozegrany.
class Tournaments {
  const Tournaments({this.current, this.last, this.nicks = const {}});

  final Tournament? current;
  final Tournament? last;
  final Map<String, String> nicks;

  /// Kto wyszedł z grupy, zostaje w drabince bez nicku.
  String nick(String userId) => nicks[userId] ?? 'Former player';

  static Tournaments parse(Map<String, dynamic> b, Map<String, String> nicks) => Tournaments(
      current: _tournament(b['current']), last: _tournament(b['last']), nicks: nicks);

  static Tournament? _tournament(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;
    return Tournament(
      id: raw['id'] as String,
      mode: GameMode.values.byName(raw['mode'] as String),
      creator: raw['creator'] as String,
      players: (raw['players'] as List).cast<String>(),
      expiresInMs: (raw['expiresInMs'] as num).toInt(),
      champion: raw['champion'] as String?,
      bonus: raw['bonus'] == true,
      rounds: [
        for (final round in raw['rounds'] as List)
          [for (final p in (round as List).cast<Map<String, dynamic>>()) _pair(p)],
      ],
    );
  }

  static TournamentPair _pair(Map<String, dynamic> p) {
    final score = (p['score'] as List?)?.cast<num>();
    return TournamentPair(
      a: p['a'] as String,
      b: p['b'] as String?,
      winner: p['winner'] as String?,
      end: PairEnd.values.where((e) => e.wire == p['end']).firstOrNull,
      score: score == null ? null : (score[0].toInt(), score[1].toInt()),
      matchId: p['matchId'] as String?,
    );
  }
}
