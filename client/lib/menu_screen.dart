// Ekran główny: kartka zeszytu z paskiem gracza (ranking, ustawienia, awatar) i wyborem trybu gry.

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'frenzy_training_screen.dart';
import 'game/frenzy.dart';
import 'net/nakama_service.dart' show GameMode;
import 'net/ranking.dart';
import 'online_screen.dart';
import 'ranking_screen.dart';
import 'settings_screen.dart';
import 'training_screen.dart';
import 'ui/avatars.dart';
import 'ui/notebook.dart';
import 'ui/painters.dart';

/// Adres serwera Nakamy. Można go nadpisać: flutter run --dart-define=NAKAMA_HOST=192.168.1.10
/// Szyfrowanie, porty i klucz wynikają z adresu: net/server_endpoint.dart.
String defaultHost() {
  const fromEnv = String.fromEnvironment('NAKAMA_HOST');
  if (fromEnv.isNotEmpty) return fromEnv;
  if (kIsWeb) return Uri.base.host.isEmpty ? '127.0.0.1' : Uri.base.host;
  if (Platform.isAndroid) return '10.0.2.2'; // emulator Androida widzi komputer pod tym adresem
  return '127.0.0.1';
}

/// Precyzja bota offline dla poziomów; te same wartości co BOT_SIGMA_MS w server/src/main.ts.
const botSigmaMs = {'easy': 140.0, 'normal': 70.0, 'hard': 35.0};

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key, this.rankingSource = NakamaRanking.new});

  /// Źródło tablic rankingu dla adresu serwera; w testach atrapa.
  final RankingSource Function(String host) rankingSource;

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  late final _host = TextEditingController(text: defaultHost());

  /// Wybrany awatar. Etap 2: zapis w profilu Nakamy razem z trwałym kontem.
  int _avatar = 0;
  String _botLevel = 'normal';
  GameMode _mode = GameMode.moment;

  /// Własne punkty w wybranym trybie; null = jeszcze nie wiadomo albo brak serwera.
  int? _points;
  RankingSource? _ranking;
  String? _rankingHost;
  int _pointsRequest = 0;

  @override
  void initState() {
    super.initState();
    _loadPoints();
  }

  @override
  void dispose() {
    _host.dispose();
    super.dispose();
  }

  /// Źródło rankingu dla bieżącego adresu serwera (adres można zmienić w ustawieniach).
  RankingSource _source() {
    final host = _host.text.trim();
    if (_ranking == null || _rankingHost != host) {
      _ranking = widget.rankingSource(host);
      _rankingHost = host;
    }
    return _ranking!;
  }

  Future<void> _loadPoints() async {
    final request = ++_pointsRequest;
    setState(() => _points = null);
    int? points;
    try {
      points = await _source().myPoints(_mode);
    } catch (e) {
      // Bez serwera pasek pokazuje „—”; szczegóły tylko w konsoli buildu debug.
      if (kDebugMode) debugPrint('Nakama: $e');
    }
    if (mounted && request == _pointsRequest) setState(() => _points = points);
  }

  void _setMode(GameMode mode) {
    setState(() => _mode = mode);
    _loadPoints();
  }

  /// Po powrocie z meczu albo rankingu punkty mogły się zmienić.
  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) _loadPoints();
  }

  Future<void> _editProfile() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      // Na niskim ekranie (poziomo) arkusz rośnie do pełnej wysokości i przewija się.
      isScrollControlled: true,
      backgroundColor: paper,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (_) => _AvatarPicker(current: _avatar),
    );
    if (picked != null) setState(() => _avatar = picked);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: PaperBackground(
          child: SafeArea(
            child: Column(
              children: [
                _TopBar(
                  points: _points,
                  mode: _mode,
                  onRanking: () => _open(RankingScreen(source: _source(), mode: _mode)),
                  avatar: _avatar,
                  onAvatar: _editProfile,
                  onSettings: () => _open(SettingsScreen(host: _host)),
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(marginX + 12, 8, 16, 24),
                      child: Column(
                        children: [
                          const _Title(),
                          const SizedBox(height: 24),
                          // Tryb dla szybkiego meczu i gry z botem (ADR 0009).
                          CircledChoice<GameMode>(
                            options: const [(GameMode.moment, 'Moment'), (GameMode.frenzy, 'Frenzy')],
                            value: _mode,
                            onChanged: _setMode,
                          ),
                          const SizedBox(height: 16),
                          InkButton(
                            label: 'Quick match',
                            primary: true,
                            seed: 11,
                            onPressed: () => _open(OnlineScreen(host: _host.text.trim(), avatar: _avatar, mode: _mode)),
                          ),
                          const SizedBox(height: 22),
                          InkButton(
                            label: 'Play vs bot',
                            seed: 23,
                            onPressed: () => _open(_mode == GameMode.frenzy
                                ? FrenzyTrainingScreen(
                                    botTapsPerS: frenzyBotTapsPerS[_botLevel]!,
                                    botFace: botFaceForLevel[_botLevel]!,
                                    avatar: _avatar)
                                : TrainingScreen(
                                    botSigmaMs: botSigmaMs[_botLevel]!,
                                    botFace: botFaceForLevel[_botLevel]!,
                                    avatar: _avatar)),
                          ),
                          const SizedBox(height: 14),
                          CircledChoice<String>(
                            options: const [('easy', 'easy'), ('normal', 'normal'), ('hard', 'hard')],
                            value: _botLevel,
                            onChanged: (level) => setState(() => _botLevel = level),
                            // Poziom pokazuje twarz bota, tę samą, którą bot ma potem w meczu.
                            icon: (level, selected) =>
                                BotAvatar(face: botFaceForLevel[level]!, size: 44, ink: selected ? inkB : pencil),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// Pasek u góry: własne punkty rankingu po lewej (tap otwiera ranking), ustawienia i awatar w prawym rogu.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.points,
    required this.mode,
    required this.onRanking,
    required this.avatar,
    required this.onAvatar,
    required this.onSettings,
  });

  final int? points;
  final GameMode mode;
  final VoidCallback onRanking;
  final int avatar;
  final VoidCallback onAvatar;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(marginX + 12, 6, 10, 0),
        child: Row(
          children: [
            // Punkty z tablicy trybu wybranego przełącznikiem (ADR 0011); zapisuje je tylko serwer.
            Semantics(
              button: true,
              label: 'Ranking: ${points == null ? 'unknown' : pointsText(points!)} in ${mode == GameMode.frenzy ? 'Frenzy' : 'Moment'}. '
                  'Open ranking',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onRanking,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text('Ranking', style: hand(20, color: pencil)),
                      const SizedBox(width: 8),
                      Text(points == null ? '—' : pointsText(points!), style: hand(28, color: inkA)),
                    ],
                  ),
                ),
              ),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Settings',
              onPressed: onSettings,
              icon: const Icon(Icons.settings_outlined, color: inkA, size: 26),
            ),
            const SizedBox(width: 4),
            Semantics(
              button: true,
              label: 'Profile: change avatar',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onAvatar,
                child: DoodleAvatar(index: avatar, size: 52),
              ),
            ),
          ],
        ),
      );
}

/// Tytuł „napisany” dwoma długopisami, z podkreśleniem.
class _Title extends StatelessWidget {
  const _Title();

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        label: 'Paper Square Fighters',
        excludeSemantics: true,
        child: Transform.rotate(
          angle: -0.04,
          child: Column(
            children: [
              Text('Paper Square', style: hand(44, color: inkA)),
              Text('FIGHTERS', style: hand(58, color: inkB).copyWith(letterSpacing: 3, height: 0.95)),
              const ScribbleUnderline(width: 220),
            ],
          ),
        ),
      );
}

/// Arkusz wyboru awatara. Zwraca wybrany indeks.
class _AvatarPicker extends StatelessWidget {
  const _AvatarPicker({required this.current});

  final int current;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Your avatar', style: hand(30, color: inkA)),
              const SizedBox(height: 16),
              Wrap(
                spacing: 14,
                runSpacing: 14,
                alignment: WrapAlignment.center,
                children: [
                  for (var i = 0; i < avatarCount; i++)
                    Semantics(
                      button: true,
                      selected: i == current,
                      label: 'Avatar: ${avatarNames[i]}',
                      excludeSemantics: true,
                      child: GestureDetector(
                        onTap: () => Navigator.pop(context, i),
                        child: DoodleAvatar(index: i, size: 68, selected: i == current),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
}
