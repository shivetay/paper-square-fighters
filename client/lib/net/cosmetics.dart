// Kosmetyki (ADR 0022): co jest w sklepie, co gracz ma i co wybrał. Posiadanie zapisuje tylko serwer.
// Te same listy są w server/src/cosmetics.ts. Bez Fluttera, bo używa go też tool/profile_smoke.dart.

import 'account.dart';

/// Awatary o numerach 0–3 są darmowe, pozostałe ze sklepu.
const freeAvatars = 4;

/// Kolejność kategorii to kolejność sześciu emotek na liście w meczu.
enum EmoteCategory {
  greeting('Greeting'),
  sad('Sad'),
  taunt('Taunt'),
  funny('Funny'),
  farewell('Farewell'),
  praise('Praise');

  const EmoteCategory(this.label);

  final String label;

  Iterable<Emote> get emotes => Emote.values.where((e) => e.category == this);
}

/// Emotki. Nazwa wartości to identyfikator w protokole.
enum Emote {
  hello(EmoteCategory.greeting, 'Hi!'),
  oops(EmoteCategory.sad, 'Oops!'),
  bringItOn(EmoteCategory.taunt, 'Bring it on!'),
  haha(EmoteCategory.funny, 'Ha ha!'),
  gg(EmoteCategory.farewell, 'GG'),
  niceMove(EmoteCategory.praise, 'Nice move!'),
  fast(EmoteCategory.praise, 'You are fast!'),
  wave(EmoteCategory.greeting, 'Hey there!', free: false),
  brokenPencil(EmoteCategory.sad, 'Oh no…', free: false),
  tooSlow(EmoteCategory.taunt, 'Too slow!', free: false),
  moustache(EmoteCategory.funny, 'Fancy!', free: false),
  bye(EmoteCategory.farewell, 'Bye!', free: false),
  superstar(EmoteCategory.praise, 'Superstar!', free: false);

  const Emote(this.category, this.text, {this.free = true});

  final EmoteCategory category;
  final String text;
  final bool free;
}

/// Kartka, na której rysuje się plansza. Widzi ją tylko jej właściciel.
enum BoardPaper {
  grid('Squared', free: true),
  lined('Lined'),
  millimeter('Graph paper'),
  cardboard('Cardboard');

  const BoardPaper(this.label, {this.free = false});

  final String label;
  final bool free;
}

/// Po jednej emotce z każdej kategorii.
const defaultEmotes = [Emote.hello, Emote.oops, Emote.bringItOn, Emote.haha, Emote.gg, Emote.niceMove];

class Cosmetics {
  const Cosmetics({this.owned = const {}, this.emotes = defaultEmotes, this.board = BoardPaper.grid});

  /// Nieznane nazwy (np. z nowszej wersji gry) zastępuje darmowymi.
  factory Cosmetics.parse({required Iterable<String> owned, required List<String> emotes, required String? board}) =>
      Cosmetics(
        owned: owned.toSet(),
        emotes: [
          for (final (i, free) in defaultEmotes.indexed)
            free.category.emotes.firstWhere((e) => i < emotes.length && e.name == emotes[i], orElse: () => free),
        ],
        board: BoardPaper.values.asNameMap()[board] ?? BoardPaper.grid,
      );

  /// Posiadane rzeczy ze sklepu, np. „avatar:4”, „emote:wave”, „board:lined”. Bez darmowych.
  final Set<String> owned;

  /// Sześć aktywnych emotek w kolejności [EmoteCategory].
  final List<Emote> emotes;
  final BoardPaper board;

  bool hasAvatar(int index) => index < freeAvatars || owned.contains('avatar:$index');
  bool hasEmote(Emote e) => e.free || owned.contains('emote:${e.name}');
  bool hasBoard(BoardPaper b) => b.free || owned.contains('board:${b.name}');

  Cosmetics withEmote(Emote e) =>
      Cosmetics(owned: owned, emotes: [...emotes]..[e.category.index] = e, board: board);
  Cosmetics withBoard(BoardPaper b) => Cosmetics(owned: owned, emotes: emotes, board: b);
  Cosmetics withOwnedAvatar(int index) =>
      hasAvatar(index) ? this : Cosmetics(owned: {...owned, 'avatar:$index'}, emotes: emotes, board: board);

  /// Czy wybór (emotki i kartka) jest taki sam. Posiadane rzeczy się nie liczą.
  bool sameChoice(Cosmetics o) => board == o.board && emotes.indexed.every((e) => o.emotes[e.$1] == e.$2);
}

/// Źródło kosmetyków: Nakama albo atrapa w testach.
abstract interface class CosmeticsSource {
  Future<Cosmetics> load();

  /// Zapisuje wybór: emotki i kartkę. Rzuca [CosmeticsRefused], gdy serwer odmówi.
  Future<void> save(Cosmetics choice);
}

class CosmeticsRefused implements Exception {
  const CosmeticsRefused();
}

class NakamaCosmetics implements CosmeticsSource {
  NakamaCosmetics(this._api);

  final NakamaApi _api;

  @override
  Future<Cosmetics> load() async {
    final b = await _api.rpc('get_cosmetics');
    return Cosmetics.parse(
      owned: (b['owned'] as List).cast<String>(),
      emotes: (b['emotes'] as List).cast<String>(),
      board: b['board'] as String?,
    );
  }

  @override
  Future<void> save(Cosmetics choice) async {
    final res = await _api
        .rpc('update_cosmetics', {'emotes': [for (final e in choice.emotes) e.name], 'board': choice.board.name});
    if (res['error'] != null) throw const CosmeticsRefused();
  }
}
