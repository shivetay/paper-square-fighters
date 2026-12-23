import 'package:paper_square_fighters/net/cosmetics.dart';

/// Kosmetyki w pamięci zamiast serwera. Odmawia rzeczy, których gracz nie ma, tak jak serwer.
class FakeCosmetics implements CosmeticsSource {
  FakeCosmetics({this.stored = const Cosmetics(), this.fail = false});

  Cosmetics stored;
  bool fail;
  int saves = 0;

  @override
  Future<Cosmetics> load() async {
    if (fail) throw Exception('brak serwera');
    return stored;
  }

  @override
  Future<void> save(Cosmetics choice) async {
    if (fail) throw Exception('brak serwera');
    if (!choice.emotes.every(stored.hasEmote) || !stored.hasBoard(choice.board)) throw const CosmeticsRefused();
    saves++;
    stored = Cosmetics(owned: stored.owned, emotes: choice.emotes, board: choice.board);
  }
}
