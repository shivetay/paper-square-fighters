// Grupy graczy (ADR 0014): własne grupy, wejście kodem, członkowie. Wszystko zmienia serwer, przez RPC.

import 'account.dart';
import 'nakama_service.dart' show GameMode;
import 'tournament.dart';

/// Limity do podpowiedzi na ekranie; pilnuje ich serwer (server/src/groups.ts i group_places.ts).
const groupsPerPlayer = 5;
const groupPlaces = 10; // bez dokupionych pakietów; bieżący limit jest w [GroupDetails.limit]
const groupPackPlaces = 6;
const groupPlacesMax = 100;

/// Wiersz listy własnych grup.
class GroupSummary {
  const GroupSummary({required this.id, required this.name, required this.members, required this.owner});

  final String id;
  final String name;
  final int members;
  final bool owner; // czy grupą zarządza ten gracz
}

class GroupMember {
  const GroupMember({required this.userId, required this.nick});

  final String userId;
  final String nick;
}

/// Wiersz tabeli grupy (ADR 0014): punkty i wygrane z meczów w tej grupie w bieżącym roku.
class GroupScore {
  const GroupScore({required this.userId, required this.points, required this.wins});

  final String userId;
  final int points;
  final int wins;
}

class GroupDetails {
  const GroupDetails(
      {required this.id,
      required this.name,
      required this.code,
      required this.ownerId,
      required this.members,
      required this.ranking,
      this.limit = groupPlaces,
      this.tournaments = const Tournaments()});

  final String id;
  final String name;
  final String code;
  final String ownerId;
  final List<GroupMember> members; // właściciel pierwszy, dalej według stażu
  final Map<GameMode, List<GroupScore>> ranking; // wszyscy członkowie, najlepsi na górze; kolejność z serwera
  final int limit; // miejsca w grupie; po zwrocie zakupu może być mniejszy niż liczba graczy
  final Tournaments tournaments;

  /// Czy grupa zmieści jeszcze jeden pakiet miejsc.
  bool get canGrow => limit + groupPackPlaces <= groupPlacesMax;

  /// Kod do pokazania i skopiowania, np. K7QX-2MPA. Serwer przyjmuje go z myślnikiem i bez.
  String get displayCode => code.length == 8 ? '${code.substring(0, 4)}-${code.substring(4)}' : code;
}

/// Powód odmowy; te same wartości co GroupError w server/src/groups.ts.
enum GroupError {
  invalid('invalid'),
  profanity('profanity'),
  limit('limit'),
  full('full'),
  notFound('not_found'),
  notOwner('not_owner'),
  notFriend('not_friend'),
  friendLimit('friend_limit'),
  // Turniej (TournamentError w server/src/tournament.ts)
  busy('busy'),
  noTournament('no_tournament'),
  started('started'),
  notCreator('not_creator'),
  tooFew('too_few');

  const GroupError(this.wire);

  final String wire;
}

class GroupRefused implements Exception {
  const GroupRefused(this.error);

  final GroupError error;
}

/// Źródło grup: Nakama albo atrapa w testach. Każda metoda rzuca [GroupRefused], gdy serwer odmówi.
abstract interface class GroupsSource {
  /// Własny identyfikator; null przed pierwszym połączeniem.
  String? get userId;

  Future<List<GroupSummary>> list();
  Future<GroupDetails> load(String id);
  Future<GroupDetails> create(String name);
  Future<GroupDetails> join(String code);
  Future<GroupDetails> rename(String id, String name);
  Future<GroupDetails> newCode(String id);

  /// Usuwa członka z grupy; serwer zmienia przy tym kod.
  Future<GroupDetails> kick(String id, String userId);
  Future<void> leave(String id);

  /// Dodaje do grupy znajomego [userId]; może to każdy członek (ADR 0026).
  Future<GroupDetails> addFriend(String id, String userId);

  /// Stan turnieju, a z [action] najpierw prośba gracza. [mode] liczy się tylko przy zakładaniu.
  Future<Tournaments> tournament(String id, {TournamentAction? action, GameMode mode = GameMode.moment});
  Future<void> delete(String id);
}

class NakamaGroups implements GroupsSource {
  NakamaGroups(this._api);

  final NakamaApi _api;

  @override
  String? get userId => _api.userId;

  Future<Map<String, dynamic>> _call(String rpc, [Map<String, dynamic> payload = const {}]) async {
    final res = await _api.rpc(rpc, payload);
    final error = res['error'];
    if (error == null) return res;
    throw GroupRefused(GroupError.values.firstWhere((e) => e.wire == error, orElse: () => GroupError.invalid));
  }

  Future<GroupDetails> _group(String rpc, Map<String, dynamic> payload) async {
    final b = await _call(rpc, payload);
    return GroupDetails(
      id: b['id'] as String,
      name: b['name'] as String,
      code: b['code'] as String,
      ownerId: b['owner'] as String,
      // Starszy serwer nie podaje limitu.
      limit: (b['limit'] as num?)?.toInt() ?? groupPlaces,
      members: [
        for (final m in (b['members'] as List).cast<Map<String, dynamic>>())
          GroupMember(userId: m['userId'] as String, nick: m['nick'] as String),
      ],
      ranking: {
        for (final mode in GameMode.values)
          mode: [
            // Starszy serwer nie zna trybu Combo.
            for (final r in ((b['ranking'] as Map)[mode.name] as List? ?? const []).cast<Map<String, dynamic>>())
              GroupScore(
                  userId: r['userId'] as String, points: (r['points'] as num).toInt(), wins: (r['wins'] as num).toInt()),
          ],
      },
      tournaments: Tournaments.parse(b['tournaments'] as Map<String, dynamic>,
          {for (final m in (b['members'] as List).cast<Map<String, dynamic>>()) m['userId'] as String: m['nick'] as String}),
    );
  }

  @override
  Future<List<GroupSummary>> list() async => [
        for (final g in ((await _call('list_groups'))['groups'] as List).cast<Map<String, dynamic>>())
          GroupSummary(
            id: g['id'] as String,
            name: g['name'] as String,
            members: (g['members'] as num).toInt(),
            owner: g['owner'] == true,
          ),
      ];

  @override
  Future<GroupDetails> load(String id) => _group('get_group', {'id': id});

  @override
  Future<GroupDetails> create(String name) => _group('create_group', {'name': name});

  @override
  Future<GroupDetails> join(String code) => _group('join_group', {'code': code});

  @override
  Future<GroupDetails> rename(String id, String name) => _group('update_group', {'id': id, 'name': name});

  @override
  Future<GroupDetails> newCode(String id) => _group('update_group', {'id': id, 'newCode': true});

  @override
  Future<GroupDetails> kick(String id, String userId) => _group('update_group', {'id': id, 'kick': userId});

  @override
  Future<GroupDetails> addFriend(String id, String userId) => _group('add_group_friend', {'id': id, 'userId': userId});

  @override
  Future<void> leave(String id) => _call('leave_group', {'id': id});

  @override
  Future<Tournaments> tournament(String id, {TournamentAction? action, GameMode mode = GameMode.moment}) async {
    final b = await _call('group_tournament', {
      'id': id,
      if (action != null) 'action': action.name,
      if (action == TournamentAction.create) 'mode': mode.name,
    });
    return Tournaments.parse(b, (b['nicks'] as Map).cast<String, String>());
  }

  @override
  Future<void> delete(String id) => _call('delete_group', {'id': id});
}
