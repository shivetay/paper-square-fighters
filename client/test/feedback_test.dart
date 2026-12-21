import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paper_square_fighters/feedback/game_feedback.dart';
import 'package:paper_square_fighters/feedback/settings.dart';
import 'package:paper_square_fighters/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Recorder implements SoundOutput {
  final played = <Sfx>[];
  @override
  void play(Sfx sfx) => played.add(sfx);
}

void main() {
  late List<String?> haptics;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    haptics = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments as String?);
      return null;
    });
  });

  testWidgets('tap: lekka wibracja i dźwięk od razu', (tester) async {
    final out = _Recorder();
    GameFeedback(GameSettings(), out).tap();
    expect(out.played, [Sfx.tap]);
    expect(haptics, ['HapticFeedbackType.lightImpact']);
  });

  testWidgets('PERFECT!: dzwonek i podwójna mocna wibracja', (tester) async {
    final out = _Recorder();
    GameFeedback(GameSettings(), out).perfect();
    expect(out.played, [Sfx.perfect]);
    expect(haptics, ['HapticFeedbackType.heavyImpact']);
    await tester.pump(const Duration(milliseconds: 150));
    expect(haptics, ['HapticFeedbackType.heavyImpact', 'HapticFeedbackType.heavyImpact']);
  });

  testWidgets('wyłączone ustawienia wyciszają dźwięk i wibracje', (tester) async {
    final settings = GameSettings();
    await settings.setSound(false);
    await settings.setVibration(false);
    final out = _Recorder();
    GameFeedback(settings, out)
      ..tap()
      ..frenzyTap()
      ..perfect()
      ..fightStart()
      ..opponentFound()
      ..matchEnd(won: true);
    await tester.pump(const Duration(milliseconds: 150));
    expect(out.played, isEmpty);
    expect(haptics, isEmpty);
  });

  testWidgets('wyłączone wibracje nie wyciszają dźwięku', (tester) async {
    final out = _Recorder();
    final settings = GameSettings();
    await settings.setVibration(false);
    GameFeedback(settings, out).perfect();
    await tester.pump(const Duration(milliseconds: 150));
    expect(out.played, [Sfx.perfect]);
    expect(haptics, isEmpty);
  });

  testWidgets('wynik Momentu z serwera: PERFECT! i długopis tylko, gdy przyszły w wyniku', (tester) async {
    final out = _Recorder();
    final f = GameFeedback(GameSettings(), out);
    f.tap(); // online przy samym tapie tylko lekka wibracja, bez oceny
    expect(out.played, [Sfx.tap]);
    expect(haptics, ['HapticFeedbackType.lightImpact']);

    f.momentResult(perfect: true, squaresWon: true);
    await tester.pump(const Duration(milliseconds: 150));
    expect(out.played, [Sfx.tap, Sfx.perfect, Sfx.pen]);
    expect(haptics.skip(1), ['HapticFeedbackType.heavyImpact', 'HapticFeedbackType.heavyImpact']);

    f.momentResult(perfect: false, squaresWon: false);
    await tester.pump(const Duration(milliseconds: 150));
    expect(out.played, [Sfx.tap, Sfx.perfect, Sfx.pen], reason: 'bez PERFECT! i bez kratek nic nie gra');
    expect(haptics.length, 3);
  });

  test('odliczanie: tik tylko przy zmianie cyfry, START zeruje licznik', () {
    final out = _Recorder();
    final f = GameFeedback(GameSettings(), out);
    for (final left in [3000, 2990, 2500, 2000, 1999, 1000, 400, 0]) {
      f.countdown(left);
    }
    expect(out.played, [Sfx.tick, Sfx.tick, Sfx.tick]);
    f.fightStart();
    f.countdown(3000);
    expect(out.played, [Sfx.tick, Sfx.tick, Sfx.tick, Sfx.start, Sfx.tick]);
  });

  test('koniec meczu: wygrana, przegrana, remis', () {
    final out = _Recorder();
    GameFeedback(GameSettings(), out)
      ..matchEnd(won: true)
      ..matchEnd(won: false)
      ..matchEnd(won: null);
    expect(out.played, [Sfx.win, Sfx.lose, Sfx.draw]);
  });

  test('ustawienia zapisują się na urządzeniu i wracają po restarcie', () async {
    SharedPreferences.setMockInitialValues({});
    final first = GameSettings();
    await first.load();
    expect((first.sound, first.vibration), (true, true));
    await first.setSound(false);
    final again = GameSettings();
    await again.load();
    expect((again.sound, again.vibration), (false, true));
  });

  testWidgets('ekran Settings: przełączniki Sound i Vibration', (tester) async {
    await gameSettings.load();
    addTearDown(() async {
      await gameSettings.setSound(true);
      await gameSettings.setVibration(true);
    });
    await tester.pumpWidget(MaterialApp(home: SettingsScreen(host: TextEditingController(), profile: () => throw UnimplementedError())));
    expect(find.text('Sound'), findsOneWidget);
    expect(find.text('Vibration'), findsOneWidget);
    expect(tester.getSize(find.ancestor(of: find.text('Vibration'), matching: find.byType(InkWell))).height,
        greaterThanOrEqualTo(48));

    await tester.tap(find.text('Vibration'));
    await tester.pump();
    expect(gameSettings.vibration, isFalse);
    expect(gameSettings.sound, isTrue);
    expect((await SharedPreferences.getInstance()).getBool('vibration'), isFalse);
  });
}
