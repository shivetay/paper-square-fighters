import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/cosmetics_choice.dart';
import 'package:paper_square_fighters/feedback/settings.dart';
import 'package:paper_square_fighters/net/cosmetics.dart';
import 'package:paper_square_fighters/profile_screen.dart';
import 'package:paper_square_fighters/purchases/shop_purchases.dart';
import 'package:paper_square_fighters/shop_screen.dart';
import 'package:paper_square_fighters/theme_preview_screen.dart';
import 'package:paper_square_fighters/ui/avatars.dart';
import 'package:paper_square_fighters/ui/cosmetic_tiles.dart';
import 'package:paper_square_fighters/ui/notebook.dart';
import 'package:paper_square_fighters/ui/palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_cosmetics.dart';
import 'fake_purchases.dart';
import 'profile_test.dart' show FakeProfile;

void main() {
  setUpAll(() async {
    final font = FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'));
    await font.load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await gameSettings.load();
    shopPurchases = ShopPurchases(); // serwer bez kluczy Google
    await (shopPurchases..start(() => FakePurchases(available: false))).refresh();
  });

  group('lista kosmetyków', () {
    test('taka sama jak na serwerze', () {
      final src = File('../server/src/cosmetics.ts').readAsStringSync();
      int number(String name) => int.parse(RegExp('$name = (\\d+)').firstMatch(src)!.group(1)!);
      expect(avatarCount, number('AVATAR_COUNT'));
      expect(freeAvatars, number('FREE_AVATARS'));
      List<String> names(String list) => [for (final m in RegExp("'(\\w+)'").allMatches(list)) m.group(1)!];
      final rows = RegExp(r'\{ free: \[(.*?)\], paid: \[(.*?)\] \}').allMatches(src).toList();
      expect(rows, hasLength(EmoteCategory.values.length));
      for (final (i, c) in EmoteCategory.values.indexed) {
        expect(c.emotes.where((e) => e.free).map((e) => e.name), names(rows[i].group(1)!));
        expect(c.emotes.where((e) => !e.free).map((e) => e.name), names(rows[i].group(2)!));
      }
      expect(BoardPaper.values.where((b) => !b.free).map((b) => b.name),
          names(RegExp(r'PAID_BOARDS = \[(.*?)\]').firstMatch(src)!.group(1)!));
      expect(CellPen.values.where((p) => !p.free).map((p) => p.name),
          names(RegExp(r'PAID_PENS = \[(.*?)\]').firstMatch(src)!.group(1)!));
      expect(GameTheme.values.where((t) => !t.free).map((t) => t.name),
          names(RegExp(r'PAID_THEMES = \[(.*?)\]').firstMatch(src)!.group(1)!));
    });

    test('nieznane nazwy z serwera zastępują darmowe rzeczy', () {
      final c = Cosmetics.parse(owned: ['emote:future'], emotes: ['future', 'hello', 'bringItOn'], board: 'future', pen: 'future', theme: 'future');
      expect(c.emotes, defaultEmotes);
      expect(c.board, BoardPaper.grid);
      expect(c.pen, CellPen.hatch);
      expect(c.theme, GameTheme.notebook);
    });

    test('starszy serwer bez pola theme daje zeszyt', () {
      final c = Cosmetics.parse(owned: [], emotes: [], board: 'grid', pen: null, theme: null);
      expect(c.theme, GameTheme.notebook);
    });
  });

  group('zgranie z serwerem', () {
    const paid = Cosmetics(
        owned: {'board:lined', 'pen:splat', 'theme:chalkboard'},
        emotes: [Emote.hello, Emote.oops, Emote.bringItOn, Emote.haha, Emote.gg, Emote.fast],
        board: BoardPaper.lined,
        pen: CellPen.splat,
        theme: GameTheme.chalkboard);

    test('nowe urządzenie bierze wybór z serwera i niczego nie wysyła', () async {
      final source = FakeCosmetics(stored: paid);
      await syncCosmetics(source);
      expect(gameSettings.cosmetics.board, BoardPaper.lined);
      expect(gameSettings.cosmetics.emotes.last, Emote.fast);
      expect(source.saves, 0);
      final restarted = GameSettings();
      await restarted.load();
      expect(restarted.cosmetics.sameChoice(paid), isTrue);
      expect(restarted.cosmetics.owned, paid.owned);
      expect(restarted.cosmetics.theme, GameTheme.chalkboard);
      // Po usunięciu konta motyw nie wraca.
      await gameSettings.setCosmetics(null);
      await gameSettings.setCosmetics(const Cosmetics());
      await restarted.load();
      expect(restarted.cosmetics.theme, GameTheme.notebook);
    });

    test('wybór zrobiony offline trafia na serwer', () async {
      final source = FakeCosmetics(fail: true);
      await chooseEmote(source, Emote.fast);
      source.fail = false;
      await syncCosmetics(source);
      expect(source.stored.emotes.last, Emote.fast);
    });

    test('rzecz, której serwer nie potwierdza, znika z wyboru', () async {
      await gameSettings.setCosmetics(paid);
      await syncCosmetics(FakeCosmetics());
      expect(gameSettings.cosmetics.board, BoardPaper.grid);
      expect(gameSettings.cosmetics.pen, CellPen.hatch);
      expect(gameSettings.cosmetics.theme, GameTheme.notebook);
      expect(gameSettings.cosmetics.owned, isEmpty);
    });

    test('awatar, którego serwer nie potwierdza, wraca do pierwszego; darmowy i posiadany zostają', () async {
      for (final (avatar, owned, left) in [(9, <String>{}, 0), (9, {'avatar:9'}, 9), (2, <String>{}, 2)]) {
        await gameSettings.setAvatar(avatar);
        await syncCosmetics(FakeCosmetics(stored: Cosmetics(owned: owned)));
        expect(currentAvatar, left);
      }
    });
  });

  group('sklep', () {
    Future<void> open(WidgetTester tester, {FakeProfile? profile, FakeCosmetics? cosmetics}) async {
      await tester.pumpWidget(
          MaterialApp(home: ShopScreen(profile: profile ?? FakeProfile(), cosmetics: cosmetics ?? FakeCosmetics())));
      await tester.pumpAndSettle();
    }

    Future<void> tab(WidgetTester tester, String name) async {
      await tester.tap(find.bySemanticsLabel(name));
      await tester.pumpAndSettle();
    }

    testWidgets('awatary: darmowy się włącza, płatny nie', (tester) async {
      final p = FakeProfile();
      await open(tester, profile: p);
      expect(find.text('Coming soon'), findsNWidgets(avatarCount - freeAvatars + 2), reason: 'rzeczy, pakiet i „Bez reklam”');
      await tester.tap(find.bySemanticsLabel('Avatar: cap, Owned'));
      await tester.pumpAndSettle();
      expect(gameSettings.avatar, 3);
      expect(find.bySemanticsLabel('Avatar: cap, In use'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Avatar: ghost, Coming soon'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(gameSettings.avatar, 3);
      expect(p.calls, ['avatar:3']);
    });

    testWidgets('emotki: wybór zastępuje emotkę z tej samej kategorii', (tester) async {
      final c = FakeCosmetics();
      await open(tester, cosmetics: c);
      await tab(tester, 'Emotes');
      for (final category in EmoteCategory.values) {
        await tester.scrollUntilVisible(find.text(category.label), 60, scrollable: find.byType(Scrollable).first);
      }
      final fast = find.bySemanticsLabel('Emote: You are fast!, Owned');
      await tester.ensureVisible(fast);
      await tester.tap(fast);
      await tester.pumpAndSettle();
      expect(c.stored.emotes, [...defaultEmotes.take(5), Emote.fast]);
    });

    testWidgets('kartki: posiadaną można włączyć, płatnej bez zakupu nie', (tester) async {
      final c = FakeCosmetics(stored: const Cosmetics(owned: {'board:lined'}));
      await open(tester, cosmetics: c);
      await tab(tester, 'Boards');
      await tester.tap(find.bySemanticsLabel(RegExp('^Board: Lined')));
      await tester.pumpAndSettle();
      expect(c.stored.board, BoardPaper.lined);
      await tester.tap(find.bySemanticsLabel(RegExp('^Board: Cardboard')), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(gameSettings.cosmetics.board, BoardPaper.lined);
    });

    testWidgets('style rysowania: posiadany można włączyć, płatnego bez zakupu nie', (tester) async {
      final c = FakeCosmetics(stored: const Cosmetics(owned: {'pen:splat'}));
      await open(tester, cosmetics: c);
      await tab(tester, 'Pens');
      expect(find.byType(PickTile), findsNWidgets(CellPen.values.length));
      await tester.tap(find.bySemanticsLabel(RegExp('^Pen: Paint splat')));
      await tester.pumpAndSettle();
      expect(c.stored.pen, CellPen.splat);
      await tester.tap(find.bySemanticsLabel(RegExp('^Pen: Crayon')), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(gameSettings.cosmetics.pen, CellPen.splat);
    });

    for (final theme in GameTheme.values.where((t) => !t.free)) {
      testWidgets('motyw ${theme.label}, którego gracz nie ma: tap pokazuje podgląd i niczego nie zapisuje', (tester) async {
        final c = FakeCosmetics();
        await open(tester, cosmetics: c);
        await tab(tester, 'Themes');
        final tile = find.bySemanticsLabel(RegExp('^Theme: ${theme.label}'));
        await tester.ensureVisible(tile);
        await tester.pumpAndSettle();
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.byType(ThemePreviewScreen), findsOneWidget);
        expect(tester.element(find.byType(GameTitle)).palette, paletteOf(theme));
        expect(find.text('Coming soon'), findsOneWidget);
        expect(find.text('Use this theme'), findsNothing);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(tester.element(find.byType(ShopScreen)).palette, paletteOf(GameTheme.notebook));
        expect(gameSettings.cosmetics.theme, GameTheme.notebook);
        expect(c.saves, 0);
      });
    }

    testWidgets('posiadany motyw włącza się z podglądu', (tester) async {
      final c = FakeCosmetics(stored: const Cosmetics(owned: {'theme:chalkboard', 'board:mint'}, board: BoardPaper.mint));
      await open(tester, cosmetics: c);
      await tab(tester, 'Boards');
      expect(find.text(boardThemeNote), findsNothing);
      await tab(tester, 'Themes');
      await tester.tap(find.bySemanticsLabel(RegExp('^Theme: Chalkboard')));
      await tester.pumpAndSettle();
      expect(c.saves, 0);
      await tester.tap(find.text('Use this theme'));
      await tester.pumpAndSettle();
      expect(c.stored.theme, GameTheme.chalkboard);
      expect(c.stored.board, BoardPaper.mint, reason: 'wybrana kartka jest pamiętana');
      await tab(tester, 'Boards');
      expect(find.text(boardThemeNote), findsOneWidget);
    });

    for (final theme in GameTheme.values) {
      testWidgets('podgląd ${theme.label} mieści się na małym telefonie przy dużym tekście', (tester) async {
        tester.view.physicalSize = const Size(320, 480);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(MaterialApp(home: ThemePreviewScreen(theme: theme)));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }

    for (final name in ['Avatars', 'Emotes', 'Boards', 'Pens', 'Themes']) {
      testWidgets('$name mieszczą się na małym telefonie przy dużym tekście', (tester) async {
        tester.view.physicalSize = const Size(320, 480);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await open(tester);
        await tab(tester, name);
        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      });
    }
  });

  group('profil', () {
    Future<void> open(WidgetTester tester, FakeProfile p, FakeCosmetics c) async {
      await tester.pumpWidget(MaterialApp(home: ProfileScreen(source: p, cosmetics: c)));
      await tester.pumpAndSettle();
    }

    testWidgets('pokazuje tylko posiadane awatary; dawny darmowy zostaje po zmianie na inny', (tester) async {
      await gameSettings.setAvatar(4);
      await open(tester, FakeProfile(), FakeCosmetics(fail: true));
      expect(find.byType(DoodleAvatar), findsNWidgets(freeAvatars + 1));
      await tester.tap(find.bySemanticsLabel('Avatar: smile'));
      await tester.pumpAndSettle();
      expect(gameSettings.avatar, 0);
      expect(find.bySemanticsLabel('Avatar: cat'), findsOneWidget);
      expect(find.bySemanticsLabel('Avatar: robot'), findsNothing);
    });

    testWidgets('nieposiadany awatar z urządzenia wraca do zapisanego na serwerze', (tester) async {
      await gameSettings.setAvatar(9);
      await open(tester, FakeProfile()..refuseAvatar = true, FakeCosmetics());
      expect(gameSettings.avatar, isNull);
    });

    testWidgets('wybór jednej z sześciu emotek', (tester) async {
      final c = FakeCosmetics();
      await open(tester, FakeProfile(), c);
      await tester.scrollUntilVisible(find.bySemanticsLabel('Emote: You are fast!'), 200,
          scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.bySemanticsLabel('Emote: You are fast!'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Emote: You are fast!'));
      await tester.pumpAndSettle();
      expect(c.stored.emotes.last, Emote.fast);
      expect(tester.widgetList<PickTile>(find.byType(PickTile)).where((t) => t.selected), hasLength(9),
          reason: 'sześć emotek, kartka, styl rysowania i motyw');
    });

    testWidgets('posiadany motyw włącza jedno dotknięcie, nieposiadanego nie widać', (tester) async {
      final c = FakeCosmetics(stored: const Cosmetics(owned: {'theme:chalkboard'}));
      await open(tester, FakeProfile(), c);
      final chalk = find.bySemanticsLabel('Theme: Chalkboard');
      await tester.scrollUntilVisible(chalk, 200, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(chalk);
      await tester.pumpAndSettle();
      await tester.tap(chalk);
      await tester.pumpAndSettle();
      expect(c.stored.theme, GameTheme.chalkboard);
      c.stored = const Cosmetics();
      await syncCosmetics(c);
      await tester.pumpAndSettle();
      expect(chalk, findsNothing);
    });
  });
}
