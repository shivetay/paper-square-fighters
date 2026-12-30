// Grupy graczy (ADR 0014): lista, zakładanie, wejście kodem i zarządzanie.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/group_screen.dart';
import 'package:paper_square_fighters/groups_screen.dart';
import 'package:paper_square_fighters/net/account.dart' show NakamaApi, NakamaProfile;
import 'package:paper_square_fighters/net/energy.dart';
import 'package:paper_square_fighters/menu_screen.dart';
import 'package:paper_square_fighters/net/friends.dart';
import 'package:paper_square_fighters/net/groups.dart';
import 'package:paper_square_fighters/net/nakama_service.dart' show GameMode;
import 'package:paper_square_fighters/net/ranking.dart';
import 'package:paper_square_fighters/net/tournament.dart';
import 'package:paper_square_fighters/ui/group_notes.dart';

import 'fake_cosmetics.dart';
import 'fake_friends.dart';
import 'fake_purchases.dart';
import 'fake_rooms.dart';

/// Tabela w kolejności z serwera: podani w [points], potem reszta z zerem.
List<GroupScore> scores(List<String> members, Map<String, int> points) => [
      for (final e in points.entries) GroupScore(userId: e.key, points: e.value, wins: e.value ~/ 3),
      for (final id in members)
        if (!points.containsKey(id)) GroupScore(userId: id, points: 0, wins: 0),
    ];

GroupDetails group(
    {String owner = 'me',
    String name = 'Klasa 3B',
    String code = 'K7QX2MPA',
    int limit = groupPlaces,
    List<String> members = const ['me', 'ala', 'olek'],
    Map<String, int> moment = const {},
    Map<String, int> frenzy = const {},
    Map<String, int> combo = const {}}) =>
    GroupDetails(id: 'g1', name: name, code: code, ownerId: owner, limit: limit, members: [
      for (final id in members) GroupMember(userId: id, nick: 'Nick_$id'),
    ], ranking: {
      GameMode.moment: scores(members, moment),
      GameMode.frenzy: scores(members, frenzy),
      GameMode.combo: scores(members, combo),
    });

class FakeGroups implements GroupsSource {
  FakeGroups({this.groups = const [], GroupDetails? details}) : details = details ?? group();

  List<GroupSummary> groups;
  GroupDetails details;
  Object? fail;
  final calls = <String>[];

  T _do<T>(String call, T result) {
    calls.add(call);
    final e = fail;
    if (e != null) throw e;
    return result;
  }

  @override
  String? get userId => 'me';
  @override
  Future<List<GroupSummary>> list() async => _do('list', groups);
  @override
  Future<GroupDetails> load(String id) async => _do('load:$id', details);
  @override
  Future<GroupDetails> create(String name) async => _do('create:$name', group(name: name, members: ['me']));
  @override
  Future<GroupDetails> join(String code) async => _do('join:$code', details);
  @override
  Future<GroupDetails> rename(String id, String name) async => _do('rename:$name', group(name: name));
  @override
  Future<GroupDetails> newCode(String id) async => _do('newCode', group(code: 'BBBBCCCC'));
  @override
  Future<GroupDetails> kick(String id, String userId) async =>
      _do('kick:$userId', group(code: 'BBBBCCCC', members: ['me', 'olek']));
  @override
  Future<GroupDetails> addFriend(String id, String userId) async =>
      _do('add:$userId', details = group(members: [for (final m in details.members) m.userId, userId]));
  @override
  Future<void> leave(String id) async => _do('leave', null);
  @override
  Future<Tournaments> tournament(String id, {TournamentAction? action, GameMode mode = GameMode.moment}) async =>
      _do('tournament:${action?.name}', const Tournaments());
  @override
  Future<void> delete(String id) async => _do('delete', null);
}

/// Serwer, który odpowiada na każde RPC tym samym.
class FakeApi extends NakamaApi {
  FakeApi(this.response) : super('', () async => '');

  final Map<String, dynamic> response;

  @override
  Future<Map<String, dynamic>> rpc(String id, [Map<String, dynamic> payload = const {}]) async => response;
}

GroupSummary summary(int i, {bool owner = false}) =>
    GroupSummary(id: 'g$i', name: 'Grupa $i', members: i, owner: owner);

void main() {
  setUpAll(() async {
    final font = FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'));
    await font.load();
  });

  Future<void> tapLabel(WidgetTester tester, Pattern label) async {
    final target = find.bySemanticsLabel(label);
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> openList(WidgetTester tester, FakeGroups source, [FakeFriends? friends]) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 1200);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: GroupsScreen(source: source, friends: friends ?? FakeFriends(), match: (id, mode) => const SizedBox())));
    await tester.pumpAndSettle();
  }

  /// Ekran grupy otwarty z innego ekranu, żeby było widać powrót.
  Future<void> openGroup(WidgetTester tester, FakeGroups source, [FakeFriends? friends]) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 1200); // cały ekran grupy naraz: lista nie buduje wierszy poza widokiem
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.push(
              context, MaterialPageRoute<void>(builder: (_) => GroupScreen(source: source, friends: friends ?? FakeFriends(), id: 'g1', match: (id, mode) => const SizedBox()))),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  test('starszy serwer nie podaje tabeli Combo ani limitu: pusta lista i 10 miejsc zamiast błędu', () async {
    final g = await NakamaGroups(FakeApi({
      'id': 'g1',
      'name': 'G',
      'code': 'K7QX2MPA',
      'owner': 'me',
      'members': [
        {'userId': 'me', 'nick': 'Nick_me'},
      ],
      'ranking': {
        'moment': [
          {'userId': 'me', 'points': 3, 'wins': 1},
        ],
        'frenzy': <Object>[],
      },
      'tournaments': {'current': null, 'last': null},
    })).load('g1');
    expect(g.ranking[GameMode.moment]!.single.points, 3);
    expect(g.ranking[GameMode.combo], isEmpty);
    expect(g.limit, 10);
  });

  testWidgets('lista: grupy z liczbą graczy, tap otwiera grupę i odświeża listę po powrocie', (tester) async {
    final s = FakeGroups(groups: [summary(1, owner: true), summary(3)]);
    await openList(tester, s);
    expect(find.text('1 player · owner'), findsOneWidget);
    expect(find.text('3 players'), findsOneWidget);
    await tapLabel(tester, RegExp('^Grupa 3'));
    expect(s.calls.last, 'load:g3');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(s.calls.last, 'list');
  });

  testWidgets('pusta lista tłumaczy, co zrobić; przy limicie nie ma przycisków', (tester) async {
    await openList(tester, FakeGroups());
    expect(find.textContaining('Start a group'), findsOneWidget);
    expect(find.text('Create group'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await openList(tester, FakeGroups(groups: [for (var i = 1; i <= groupsPerPlayer; i++) summary(i)]));
    expect(find.text('Create group'), findsNothing);
    expect(find.textContaining('which is the limit'), findsOneWidget);
  });

  testWidgets('zakładanie: odmowa zostawia wpisany tekst i powód, potem otwiera się nowa grupa', (tester) async {
    final s = FakeGroups();
    await openList(tester, s);
    await tapLabel(tester, 'Create group');
    s.fail = const GroupRefused(GroupError.profanity);
    await tester.enterText(find.byType(TextFormField), ' Brzydka ');
    await tapLabel(tester, 'Create');
    expect(s.calls.last, 'create:Brzydka');
    expect(find.text('Please pick a different name.'), findsOneWidget);
    expect(find.text('Brzydka'), findsOneWidget);
    s.fail = null;
    await tester.enterText(find.byType(TextFormField), 'Żółwie');
    await tapLabel(tester, 'Create');
    expect(find.byType(GroupScreen), findsOneWidget);
    expect(find.text('Żółwie'), findsOneWidget);
    expect(find.text('Players 1/10'), findsOneWidget);
  });

  testWidgets('wejście kodem: zły kod, nieznany kod i rezygnacja', (tester) async {
    final s = FakeGroups();
    await openList(tester, s);
    await tapLabel(tester, 'Join with code');
    s.fail = const GroupRefused(GroupError.invalid);
    await tester.enterText(find.byType(TextFormField), 'abc');
    await tapLabel(tester, 'Join');
    expect(find.textContaining('A code has 8 letters'), findsOneWidget);
    s.fail = const GroupRefused(GroupError.notFound);
    await tapLabel(tester, 'Join');
    expect(find.text('No group with this code.'), findsOneWidget);
    await tapLabel(tester, 'Cancel');
    expect(find.byType(TextFormField), findsNothing);
    expect(find.byType(GroupScreen), findsNothing);
  });

  testWidgets('kod: pokazany z myślnikiem, kopiuje się do schowka', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    await openGroup(tester, FakeGroups());
    expect(find.text('K7QX-2MPA'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy code'));
    await tester.pumpAndSettle();
    expect(copied, ['K7QX-2MPA']);
    expect(find.textContaining('Copied'), findsOneWidget);
    await tester.tap(find.byTooltip('New code'));
    await tester.pumpAndSettle();
    expect(find.text('BBBB-CCCC'), findsOneWidget);
    expect(find.textContaining('Copied'), findsNothing, reason: 'skopiowany był stary kod');
  });

  testWidgets('członek nie widzi zarządzania, właściciel tak', (tester) async {
    await openGroup(tester, FakeGroups(details: group(owner: 'ala', members: ['ala', 'me'])));
    expect(find.text('you'), findsOneWidget);
    expect(find.text('owner'), findsOneWidget);
    expect(find.text('Leave group'), findsOneWidget);
    for (final hidden in ['Rename', 'Delete group']) {
      expect(find.text(hidden), findsNothing);
    }
    expect(find.byTooltip('New code'), findsNothing);
    expect(find.byTooltip('Remove Nick_ala'), findsNothing);
  });

  testWidgets('tabela: kolejność z serwera, miejsca tylko z punktami, zakładki trybów', (tester) async {
    await openGroup(tester, FakeGroups(details: group(moment: {'olek': 12, 'me': 4}, frenzy: {'ala': 3}, combo: {'me': 6})));
    double y(String nick) => tester.getTopLeft(find.text(nick)).dy;
    expect(y('Nick_olek'), lessThan(y('Nick_me')));
    expect(y('Nick_me'), lessThan(y('Nick_ala')));
    expect(find.bySemanticsLabel('Place 1, Nick_olek, 12 pts, 4 wins'), findsOneWidget);
    expect(find.bySemanticsLabel('Place 2, Nick_me, you · owner, 4 pts, 1 win'), findsOneWidget);
    expect(find.bySemanticsLabel('No place yet, Nick_ala, 0 pts, 0 wins'), findsOneWidget);
    await tapLabel(tester, 'Frenzy');
    expect(find.bySemanticsLabel('Place 1, Nick_ala, 3 pts, 1 win'), findsOneWidget);
    expect(find.bySemanticsLabel('No place yet, Nick_olek, 0 pts, 0 wins'), findsOneWidget);
    await tapLabel(tester, 'Combo');
    expect(find.bySemanticsLabel('Place 1, Nick_me, you · owner, 6 pts, 2 wins'), findsOneWidget);
  });

  testWidgets('usunięcie gracza wymaga potwierdzenia; siebie nie można usunąć', (tester) async {
    final s = FakeGroups();
    await openGroup(tester, s);
    expect(find.byTooltip('Remove Nick_me'), findsNothing);
    await tester.tap(find.byTooltip('Remove Nick_ala'));
    await tester.pumpAndSettle();
    await tapLabel(tester, 'Cancel');
    expect(s.calls, ['load:g1']);
    await tester.tap(find.byTooltip('Remove Nick_ala'));
    await tester.pumpAndSettle();
    await tapLabel(tester, 'Remove');
    expect(s.calls.last, 'kick:ala');
    expect(find.text('Nick_ala'), findsNothing);
    expect(find.text('BBBB-CCCC'), findsOneWidget);
  });

  testWidgets('wyjście mówi, kto przejmie grupę, i wraca do listy', (tester) async {
    final s = FakeGroups();
    await openGroup(tester, s);
    await tapLabel(tester, 'Leave group');
    expect(find.textContaining('Nick_ala will become the owner.'), findsOneWidget);
    await tapLabel(tester, 'Leave');
    expect(s.calls.last, 'leave');
    expect(find.byType(GroupScreen), findsNothing);
  });

  testWidgets('gracz usunięty z grupy dostaje komunikat i wraca', (tester) async {
    await openGroup(tester, FakeGroups()..fail = const GroupRefused(GroupError.notFound));
    expect(find.text('Not in this group'), findsOneWidget);
    await tapLabel(tester, 'OK');
    expect(find.byType(GroupScreen), findsNothing);
  });

  testWidgets('brak połączenia przy zmianie zostawia grupę na ekranie', (tester) async {
    final s = FakeGroups();
    await openGroup(tester, s);
    s.fail = StateError('offline');
    await tester.tap(find.byTooltip('New code'));
    await tester.pumpAndSettle();
    expect(find.text('No connection'), findsOneWidget);
    await tapLabel(tester, 'OK');
    expect(find.text('K7QX-2MPA'), findsOneWidget);
  });

  testWidgets('mały ekran, duży tekst i klawiatura: nic nie wychodzi poza ekran', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    final s = FakeGroups(groups: [summary(1)], details: group(name: 'WWWWWWWWWWWWWWWWWWWW', moment: {'me': 1500, 'ala': 1200}));
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.6)), child: child!),
      home: GroupsScreen(source: s, friends: FakeFriends(), match: (id, mode) => const SizedBox()),
    ));
    await tester.pumpAndSettle();
    await tapLabel(tester, 'Create group');
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getBottomLeft(find.bySemanticsLabel('Create')).dy, lessThanOrEqualTo(568 - 260));
    tester.view.viewInsets = FakeViewPadding.zero;
    await tapLabel(tester, 'Cancel');
    await tapLabel(tester, RegExp('^Grupa 1'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('znajomi: Create group na górze, zaproszenia z odpowiedzią, lista i wysłane', (tester) async {
    final friends = FakeFriends(
        list: Friends(friends: [friend('ala', avatar: 2)], received: [friend('olek')], sent: [friend('ewa')]));
    await openList(tester, FakeGroups(groups: [summary(1)]), friends);
    expect(tester.getTopLeft(find.text('Create group')).dy, lessThan(tester.getTopLeft(find.text('Grupa 1')).dy));
    expect(tester.getTopLeft(find.text('Grupa 1')).dy, lessThan(tester.getTopLeft(find.text('Nick_ala')).dy));
    expect(find.text('invite sent'), findsOneWidget);
    await tapLabel(tester, 'Accept');
    expect(friends.calls.last, 'accept:olek');
    await tapLabel(tester, 'Decline');
    expect(friends.calls.last, 'remove:olek');
    await tapLabel(tester, 'Block');
    expect(friends.calls.last, 'remove:olek', reason: 'blokada dopiero po potwierdzeniu');
    await tester.tap(find.bySemanticsLabel('Block').last);
    await tester.pumpAndSettle();
    expect(friends.calls.last, 'block:olek');
    await tester.tap(find.byTooltip('Cancel invite to Nick_ewa'));
    await tester.pumpAndSettle();
    expect(friends.calls.last, 'remove:ewa');
    await tester.tap(find.byTooltip('Remove Nick_ala'));
    await tester.pumpAndSettle();
    await tapLabel(tester, 'Remove');
    expect(friends.calls.last, 'remove:ala');
  });

  testWidgets('zaproszenie po nicku: odmowa zostawia nick i powód, potem widać wysłane', (tester) async {
    final friends = FakeFriends();
    await openList(tester, FakeGroups(), friends);
    await tapLabel(tester, 'Invite friend');
    friends.fail = const FriendRefused(FriendError.notFound);
    await tester.enterText(find.byType(TextFormField), 'Ola_1 ');
    await tapLabel(tester, 'Invite');
    expect(friends.calls.last, 'invite:Ola_1');
    expect(find.text('No player with this nick.'), findsOneWidget);
    friends
      ..fail = null
      ..list = Friends(sent: [friend('ola')]);
    await tapLabel(tester, 'Invite');
    expect(find.text('Nick_ola'), findsOneWidget);
  });

  testWidgets('serwer bez znajomych nie zamyka ekranu grup', (tester) async {
    await openList(tester, FakeGroups(groups: [summary(1)]), FakeFriends(fail: Exception('rpc not found')));
    expect(find.text('Grupa 1'), findsOneWidget);
    expect(find.textContaining('Could not load your friends'), findsOneWidget);
  });

  testWidgets('dodawanie znajomych do grupy: tylko spoza grupy, kilku naraz', (tester) async {
    final s = FakeGroups();
    await openGroup(tester, s, FakeFriends(list: Friends(friends: [friend('ala'), friend('ewa'), friend('jan')])));
    await tapLabel(tester, 'Add friends');
    expect(find.text('Nick_ala'), findsOneWidget, reason: 'tylko w tabeli grupy, nie na kartce');
    await tapLabel(tester, 'Nick_ewa');
    await tapLabel(tester, 'Nick_jan');
    await tapLabel(tester, 'Add');
    expect(s.calls, containsAllInOrder(['add:ewa', 'add:jan']));
    expect(find.text('Players 5/10'), findsOneWidget);
  });

  testWidgets('dodawanie znajomych: odmowa podaje, kogo nie dodano, a bez znajomych jest podpowiedź', (tester) async {
    final s = FakeGroups();
    final friends = FakeFriends(list: Friends(friends: [friend('ewa')]));
    await openGroup(tester, s, friends);
    await tapLabel(tester, 'Add friends');
    await tapLabel(tester, 'Nick_ewa');
    s.fail = const GroupRefused(GroupError.friendLimit);
    await tapLabel(tester, 'Add');
    expect(find.text('Nick_ewa not added'), findsOneWidget);
    await tapLabel(tester, 'OK');
    friends.list = const Friends();
    await tapLabel(tester, 'Add friends');
    expect(find.text('No one to add'), findsOneWidget);
  });

  testWidgets('pełna grupa nie ma przycisku dodawania', (tester) async {
    await openGroup(tester, FakeGroups(details: group(members: ['me', for (var i = 1; i < groupPlaces; i++) 'g$i'])));
    expect(find.text('Add friends'), findsNothing);
  });

  testWidgets('limit miejsc podaje serwer, także mniejszy niż liczba graczy po zwrocie zakupu', (tester) async {
    final twelve = ['me', for (var i = 1; i < 12; i++) 'g$i'];
    await openGroup(tester, FakeGroups(details: group(limit: 16, members: twelve)));
    expect(find.text('Players 12/16'), findsOneWidget);
    expect(find.text('Add friends'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await openGroup(tester, FakeGroups(details: group(members: twelve)));
    expect(find.text('Players 12/10'), findsOneWidget);
    expect(find.text('Add friends'), findsNothing);
    expect(groupErrorText(GroupError.full), isNot(contains('10')));
  });

  testWidgets('ekran znajomych mieści się na małym telefonie przy dużym tekście', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 1400);
    addTearDown(tester.view.reset);
    final long = Friend(userId: 'x', nick: 'W' * 16);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.6)), child: child!),
      home: GroupsScreen(
          source: FakeGroups(groups: [summary(1)]),
          friends: FakeFriends(list: Friends(friends: [long], received: [long], sent: [long])),
          match: (id, mode) => const SizedBox()),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('menu pokazuje liczbę zaproszeń na przycisku Groups', (tester) async {
    final api = FakeApi({'enabled': false});
    await tester.pumpWidget(MaterialApp(
        home: MenuScreen(
            sources: (_) => (
                  NakamaRanking(api),
                  NakamaProfile(api),
                  FakeGroups(),
                  NakamaEnergy(api),
                  FakeCosmetics(fail: true),
                  FakeFriends(list: Friends(received: [friend('ala'), friend('ola')])),
                FakePurchases(available: false),
                FakeRooms(),
                ))));
    await tester.pumpAndSettle();
    expect(find.text('Groups · 2 new'), findsOneWidget);
  });
}
