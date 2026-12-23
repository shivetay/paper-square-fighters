// Kosmetyki (ADR 0022, 0023, 0025): co jest w sklepie, co gracz ma i co wybrał. Posiadanie zapisuje tylko serwer.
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

/// Kartka, na której rysuje się plansza w motywie [GameTheme.notebook]. Widzi ją tylko jej właściciel.
enum BoardPaper {
  grid('Squared', free: true),
  lined('Lined'),
  millimeter('Graph paper'),
  cardboard('Cardboard'),
  cream('Cream'),
  mint('Mint'),
  sky('Sky'),
  lavender('Lavender'),
  bristolWhite('White bristol'),
  bristolPink('Pink bristol');

  const BoardPaper(this.label, {this.free = false});

  final String label;
  final bool free;
}

/// Styl rysowania własnych kratek. Widzi go też rywal. Nazwa wartości to identyfikator w protokole.
enum CellPen {
  hatch('Ballpoint', free: true),
  splat('Paint splat'),
  highlighter('Highlighter'),
  crayon('Crayon'),
  dots('Dots'),
  crosses('Crosses'),
  spiral('Spiral');

  const CellPen(this.label, {this.free = false});

  /// Nieznana nazwa (np. z nowszej wersji gry) albo jej brak (starszy serwer) to zwykły długopis.
  factory CellPen.parse(Object? name) => values.asNameMap()[name] ?? hatch;

  final String label;
  final bool free;
}

/// Motyw całej gry: tło i kolory wszystkich ekranów. Widzi go tylko jego właściciel.
enum GameTheme {
  notebook('Notebook', free: true),
  chalkboard('Chalkboard'),
  wood('Wood'),
  brick('Brick wall');

  const GameTheme(this.label, {this.free = false});

  final String label;
  final bool free;
}

/// Po jednej emotce z każdej kategorii.
const defaultEmotes = [Emote.hello, Emote.oops, Emote.bringItOn, Emote.haha, Emote.gg, Emote.niceMove];

class Cosmetics {
  const Cosmetics({
    this.owned = const {},
    this.emotes = defaultEmotes,
    this.board = BoardPaper.grid,
    this.pen = CellPen.hatch,
    this.theme = GameTheme.notebook,
  });

  /// Nieznane nazwy (np. z nowszej wersji gry) i brakujące pola (starszy serwer) zastępuje darmowymi.
  factory Cosmetics.parse({
    required Iterable<String> owned,
    required List<String> emotes,
    required String? board,
    required String? pen,
    required String? theme,
  }) =>
      Cosmetics(
        owned: owned.toSet(),
        emotes: [
          for (final (i, free) in defaultEmotes.indexed)
            free.category.emotes.firstWhere((e) => i < emotes.length && e.name == emotes[i], orElse: () => free),
        ],
        board: BoardPaper.values.asNameMap()[board] ?? BoardPaper.grid,
        pen: CellPen.parse(pen),
        theme: GameTheme.values.asNameMap()[theme] ?? GameTheme.notebook,
      );

  /// Posiadane rzeczy ze sklepu, np. „avatar:4”, „emote:wave”, „board:lined”, „pen:splat”, „theme:chalkboard”. Bez darmowych.
  final Set<String> owned;

  /// Sześć aktywnych emotek w kolejności [EmoteCategory].
  final List<Emote> emotes;
  final BoardPaper board;
  final CellPen pen;
  final GameTheme theme;

  bool hasAvatar(int index) => index < freeAvatars || owned.contains('avatar:$index');
  bool hasEmote(Emote e) => e.free || owned.contains('emote:${e.name}');
  bool hasBoard(BoardPaper b) => b.free || owned.contains('board:${b.name}');
  bool hasPen(CellPen p) => p.free || owned.contains('pen:${p.name}');
  bool hasTheme(GameTheme t) => t.free || owned.contains('theme:${t.name}');

  Cosmetics _copy({Set<String>? owned, List<Emote>? emotes, BoardPaper? board, CellPen? pen, GameTheme? theme}) =>
      Cosmetics(
          owned: owned ?? this.owned,
          emotes: emotes ?? this.emotes,
          board: board ?? this.board,
          pen: pen ?? this.pen,
          theme: theme ?? this.theme);

  Cosmetics withEmote(Emote e) => _copy(emotes: [...emotes]..[e.category.index] = e);
  Cosmetics withBoard(BoardPaper b) => _copy(board: b);
  Cosmetics withPen(CellPen p) => _copy(pen: p);
  Cosmetics withTheme(GameTheme t) => _copy(theme: t);
  Cosmetics withOwned(Set<String> items) => _copy(owned: items);
  Cosmetics withOwnedAvatar(int index) => hasAvatar(index) ? this : _copy(owned: {...owned, 'avatar:$index'});

  /// Czy gracz ma wszystko, co wybrano w [choice].
  bool allows(Cosmetics choice) =>
      choice.emotes.every(hasEmote) && hasBoard(choice.board) && hasPen(choice.pen) && hasTheme(choice.theme);

  /// Czy wybór (emotki, kartka, styl rysowania i motyw) jest taki sam. Posiadane rzeczy się nie liczą.
  bool sameChoice(Cosmetics o) =>
      board == o.board && pen == o.pen && theme == o.theme && emotes.indexed.every((e) => o.emotes[e.$1] == e.$2);
}

/// Źródło kosmetyków: Nakama albo atrapa w testach.
abstract interface class CosmeticsSource {
  Future<Cosmetics> load();

  /// Zapisuje wybór: emotki, kartkę, styl rysowania i motyw. Rzuca [CosmeticsRefused], gdy serwer odmówi.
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
      pen: b['pen'] as String?,
      theme: b['theme'] as String?,
    );
  }

  @override
  Future<void> save(Cosmetics choice) async {
    final res = await _api.rpc('update_cosmetics', {
      'emotes': [for (final e in choice.emotes) e.name],
      'board': choice.board.name,
      'pen': choice.pen.name,
      'theme': choice.theme.name,
    });
    if (res['error'] != null) throw const CosmeticsRefused();
  }
}
