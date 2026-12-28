import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/feedback/settings.dart';
import 'package:paper_square_fighters/net/account.dart';
import 'package:paper_square_fighters/net/cosmetics.dart';
import 'package:paper_square_fighters/net/device_id.dart';
import 'package:paper_square_fighters/net/nakama_service.dart';
import 'package:paper_square_fighters/profile_screen.dart';
import 'package:paper_square_fighters/purchases/shop_purchases.dart';
import 'package:paper_square_fighters/settings_screen.dart';
import 'package:paper_square_fighters/ui/notebook.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_cosmetics.dart';
import 'fake_purchases.dart';

class FakeProfile implements ProfileSource {
  FakeProfile({this.profile = const Profile(nick: 'InkFox4821'), this.refuse, this.fail = false, this.saved});

  Profile profile;
  NickError? refuse;
  Profile? saved; // profil, który ma już to konto Google
  GoogleError? refuseGoogle;
  bool fail;
  bool refuseAvatar = false;
  final calls = <String>[];

  void _check() {
    if (fail) throw Exception('brak serwera');
  }

  @override
  Future<Profile> load() async {
    _check();
    return profile;
  }

  @override
  Future<Profile> setNick(String nick) async {
    calls.add('nick:$nick');
    _check();
    if (refuse != null) throw NickRefused(refuse!);
    final next = DateTime.now().add(const Duration(days: 7)).millisecondsSinceEpoch;
    return profile = Profile(nick: nick, avatar: profile.avatar, nextNickAt: next);
  }

  @override
  Future<void> setAvatar(int avatar) async {
    calls.add('avatar:$avatar');
    _check();
    if (refuseAvatar) throw const AvatarRefused();
  }

  @override
  Future<Profile> linkGoogle(String token) async {
    calls.add('link:$token');
    _check();
    if (refuseGoogle != null) throw GoogleRefused(refuseGoogle!);
    if (saved != null) throw GoogleRefused(GoogleError.inUse, nick: saved!.nick);
    return profile = Profile(nick: profile.nick, avatar: profile.avatar, google: true);
  }

  @override
  Future<Profile> switchToGoogle(String token) async {
    calls.add('switch:$token');
    _check();
    return profile = saved!;
  }

  @override
  Future<void> deleteAccount() async {
    calls.add('delete');
    _check();
  }
}

/// Serwer zalicza do posiadanych dawny darmowy awatar, którego używa zapisany profil.
const _usesAvatar5 = Cosmetics(owned: {'avatar:5'});

void main() {
  setUpAll(() async {
    final font = FontLoader('PatrickHand')..addFont(rootBundle.load('assets/fonts/PatrickHand-Regular.ttf'));
    await font.load();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await gameSettings.load();
  });

  group('identyfikator konta', () {
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

    test('ten sam po ponownym uruchomieniu, nowy po usunięciu konta', () async {
      final first = await DeviceId(persistent: true).get();
      final restarted = DeviceId(persistent: true);
      expect(await restarted.get(), first);
      await restarted.forget();
      expect(await restarted.get(), isNot(first));
    });

    test('równoczesne pierwsze odczyty dają jedno konto', () async {
      final id = DeviceId(persistent: true);
      final all = await Future.wait([id.get(), id.get(), id.get()]);
      expect(all.toSet(), hasLength(1));
    });

    test('długość mieści się w limicie Nakamy (10–128), identyfikatory się nie powtarzają', () {
      expect(NakamaService.newDeviceId(), matches(RegExp(r'^[0-9a-f]{32}$')));
      expect({for (var i = 0; i < 1000; i++) NakamaService.newDeviceId()}, hasLength(1000));
    });
  });

  group('profil', () {
    Future<void> open(WidgetTester tester, FakeProfile p, {Cosmetics cosmetics = const Cosmetics()}) async {
      await tester.pumpWidget(MaterialApp(home: ProfileScreen(source: p, cosmetics: FakeCosmetics(stored: cosmetics))));
      await tester.pumpAndSettle();
    }

    testWidgets('zmiana nicku: po zapisie pole jest zablokowane i widać datę', (tester) async {
      final p = FakeProfile();
      await open(tester, p);
      expect(find.text('InkFox4821'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Anna');
      await tester.tap(find.byType(InkButton));
      await tester.pumpAndSettle();
      expect(p.calls, contains('nick:Anna'));
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      expect(find.textContaining('You can change it again on'), findsOneWidget);
    });

    for (final (error, text) in [
      (NickError.taken, 'This nick is taken.'),
      (NickError.profanity, 'Please pick a different nick.'),
      (NickError.invalid, 'Use 3–16 letters, digits or _.'),
    ]) {
      testWidgets('odmowa ${error.name} pokazuje powód i zostawia wpisany tekst', (tester) async {
        await open(tester, FakeProfile(refuse: error));
        await tester.enterText(find.byType(TextField), 'Anna');
        await tester.tap(find.byType(InkButton));
        await tester.pumpAndSettle();
        expect(find.text(text), findsOneWidget);
        expect(find.text('Anna'), findsOneWidget);
      });
    }

    testWidgets('bez serwera awatar nadal działa i jest zapisany na urządzeniu', (tester) async {
      await open(tester, FakeProfile(fail: true));
      expect(find.textContaining('No connection'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Avatar: cap'));
      await tester.pumpAndSettle();
      final again = GameSettings();
      await again.load();
      expect(again.avatar, 3);
    });

    testWidgets('awatar wybrany offline trafia na serwer przy następnym otwarciu', (tester) async {
      await gameSettings.setAvatar(3);
      final p = FakeProfile(profile: const Profile(nick: 'Anna', avatar: 1));
      await open(tester, p);
      expect(p.calls, ['avatar:3']);
      expect(gameSettings.avatar, 3);
    });

    testWidgets('urządzenie bez wyboru bierze awatar z serwera', (tester) async {
      final p = FakeProfile(profile: const Profile(nick: 'Anna', avatar: 5));
      await open(tester, p, cosmetics: _usesAvatar5);
      expect(gameSettings.avatar, 5);
      expect(p.calls, isEmpty);
    });

    testWidgets('profil mieści się na małym telefonie przy dużym tekście', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, FakeProfile());
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    });
  });

  group('Google', () {
    Future<void> open(WidgetTester tester, FakeProfile p,
        {Future<String?> Function()? token, Size size = const Size(400, 1600), Cosmetics cosmetics = const Cosmetics()}) async {
      // Domyślnie wysoki ekran: nick i sekcja Google widoczne razem.
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: ProfileScreen(
              source: p, cosmetics: FakeCosmetics(stored: cosmetics), googleToken: token ?? () async => 'tok')));
      await tester.pumpAndSettle();
    }

    Future<void> press(WidgetTester tester, String label) async {
      final button = find.widgetWithText(InkButton, label);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    testWidgets('powiązanie: przycisk znika, profil zostaje', (tester) async {
      final p = FakeProfile();
      await open(tester, p);
      await press(tester, 'Connect Google');
      expect(p.calls, ['link:tok']);
      expect(find.textContaining('Connected.'), findsOneWidget);
      expect(find.widgetWithText(InkButton, 'Connect Google'), findsNothing);
      expect(find.text('InkFox4821'), findsOneWidget);
    });

    testWidgets('rezygnacja z wyboru konta nic nie robi i nie pokazuje błędu', (tester) async {
      final p = FakeProfile();
      await open(tester, p, token: () async => null);
      await press(tester, 'Connect Google');
      expect(p.calls, isEmpty);
      expect(find.widgetWithText(InkButton, 'Connect Google'), findsOneWidget);
      expect(find.textContaining('Try again'), findsNothing);
    });

    testWidgets('konto Google z innym profilem: bez zgody nic się nie zmienia', (tester) async {
      final p = FakeProfile(saved: const Profile(nick: 'Anna', avatar: 5, google: true));
      await open(tester, p);
      await press(tester, 'Connect Google');
      expect(find.textContaining('InkFox4821 and its ranking points will be deleted'), findsOneWidget);
      await press(tester, 'Keep this one');
      expect(p.calls, ['link:tok']);
      expect(find.text('InkFox4821'), findsOneWidget);
    });

    testWidgets('konto Google z innym profilem: po zgodzie wchodzi zapisany nick i awatar', (tester) async {
      await gameSettings.setAvatar(3);
      final p = FakeProfile(
          profile: const Profile(nick: 'InkFox4821', avatar: 3),
          saved: const Profile(nick: 'Anna', avatar: 5, google: true));
      await open(tester, p, cosmetics: _usesAvatar5);
      await press(tester, 'Connect Google');
      await press(tester, 'Switch');
      expect(p.calls, ['link:tok', 'switch:tok']);
      expect(gameSettings.avatar, 5);
      expect(find.text('Anna'), findsOneWidget);
      expect(find.textContaining('Connected.'), findsOneWidget);
    });

    testWidgets('po przejściu na inny profil liczy się jego „Bez reklam”', (tester) async {
      await gameSettings.setAdsRemoved(true);
      final server = FakePurchases(available: false, removeAds: true);
      shopPurchases.start(() => server);
      await open(tester, FakeProfile(saved: const Profile(nick: 'Anna', google: true)));
      expect(gameSettings.adsRemoved, isTrue);
      server.removeAds = false;
      await press(tester, 'Connect Google');
      await press(tester, 'Switch');
      expect(gameSettings.adsRemoved, isFalse);
    });

    testWidgets('odmowa i błąd Google pokazują powód, a przycisk zostaje', (tester) async {
      await open(tester, FakeProfile()..refuseGoogle = GoogleError.unavailable);
      await press(tester, 'Connect Google');
      expect(find.text('Google sign-in is not available yet.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await open(tester, FakeProfile(), token: () async => throw StateError('google'));
      await press(tester, 'Connect Google');
      expect(find.textContaining('Could not connect Google'), findsOneWidget);
      expect(find.widgetWithText(InkButton, 'Connect Google'), findsOneWidget);
    });

    testWidgets('bez logowania Google na platformie i bez serwera sekcji nie ma', (tester) async {
      await tester.pumpWidget(MaterialApp(home: ProfileScreen(source: FakeProfile(), cosmetics: FakeCosmetics())));
      await tester.pumpAndSettle();
      expect(find.text('Google'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await open(tester, FakeProfile(fail: true));
      expect(find.text('Google'), findsNothing);
    });

    testWidgets('mieści się na małym telefonie przy dużym tekście, razem z pytaniem o przełączenie', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, FakeProfile(saved: const Profile(nick: 'Anna', google: true)), size: const Size(320, 480));
      await tester.scrollUntilVisible(find.widgetWithText(InkButton, 'Connect Google'), 200,
          scrollable: find.byType(Scrollable).first);
      await press(tester, 'Connect Google');
      expect(tester.takeException(), isNull);
      expect(find.text('Switch profile?'), findsOneWidget);
    });
  });

  group('usuwanie konta', () {
    late FakeProfile p;
    late int forgotten;

    Future<void> open(WidgetTester tester) async {
      forgotten = 0;
      await tester.pumpWidget(MaterialApp(
          home: SettingsScreen(host: TextEditingController(), profile: () => p, forgetDevice: () async => forgotten++)));
      await tester.tap(find.text('Delete account'));
      await tester.pumpAndSettle();
    }

    Future<void> press(WidgetTester tester, String label) async {
      await tester.tap(find.bySemanticsLabel(label));
      await tester.pumpAndSettle();
    }

    testWidgets('dopiero po dwóch potwierdzeniach', (tester) async {
      p = FakeProfile();
      await gameSettings.setAvatar(3);
      await open(tester);
      await press(tester, 'Delete');
      expect(p.calls, isEmpty);
      await press(tester, 'Delete forever');
      expect(p.calls, ['delete']);
      expect(forgotten, 1);
      expect(gameSettings.avatar, isNull);
      expect(find.text('Account deleted'), findsOneWidget);
    });

    testWidgets('„Keep it” na każdym kroku nic nie usuwa', (tester) async {
      p = FakeProfile();
      await open(tester);
      await press(tester, 'Keep it');
      await tester.tap(find.text('Delete account'));
      await tester.pumpAndSettle();
      await press(tester, 'Delete');
      await press(tester, 'Keep it');
      expect(p.calls, isEmpty);
      expect(forgotten, 0);
    });

    testWidgets('błąd serwera: konto na urządzeniu zostaje', (tester) async {
      p = FakeProfile(fail: true);
      await open(tester);
      await press(tester, 'Delete');
      await press(tester, 'Delete forever');
      expect(forgotten, 0);
      expect(find.text('Something went wrong'), findsOneWidget);
    });
  });
}
