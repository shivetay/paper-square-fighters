// Grupy graczy (ADR 0014): własne grupy, wejście kodem, członkowie. Wszystko zmienia serwer, przez RPC.

import 'account.dart';

/// Limity do podpowiedzi na ekranie; pilnuje ich serwer (GROUPS_PER_PLAYER i GROUP_MEMBERS_MAX w server/src/groups.ts).
const groupsPerPlayer = 5;
const groupMembersMax = 10;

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

class GroupDetails {
  const GroupDetails(
      {required this.id, required this.name, required this.code, required this.ownerId, required this.members});

  final String id;
  final String name;
  final String code;
  final String ownerId;
  final List<GroupMember> members; // właściciel pierwszy, dalej według stażu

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
  notOwner('not_owner');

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
      members: [
        for (final m in (b['members'] as List).cast<Map<String, dynamic>>())
          GroupMember(userId: m['userId'] as String, nick: m['nick'] as String),
      ],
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
  Future<void> leave(String id) => _call('leave_group', {'id': id});

  @override
  Future<void> delete(String id) => _call('delete_group', {'id': id});
}
