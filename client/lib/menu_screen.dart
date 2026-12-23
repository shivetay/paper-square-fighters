// Ekran główny: kartka zeszytu z paskiem gracza (ranking, ustawienia, awatar) i wyborem trybu gry.

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'ads/ad_banner.dart';
import 'frenzy_training_screen.dart';
import 'feedback/settings.dart';
import 'game/frenzy.dart';
import 'groups_screen.dart';
import 'net/account.dart';
import 'net/cosmetics.dart';
import 'net/device_id.dart';
import 'net/energy.dart';
import 'net/friends.dart';
import 'net/google_token.dart';
import 'net/groups.dart';
import 'net/nakama_service.dart' show GameMode;
import 'net/ranking.dart';
import 'online_screen.dart';
import 'profile_screen.dart';
import 'ranking_screen.dart';
import 'settings_screen.dart';
import 'shop_screen.dart';
import 'training_screen.dart';
import 'ui/avatars.dart';
import 'ui/energy.dart';
import 'ui/mode_choice.dart';
import 'ui/materials.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';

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

/// Źródła danych z serwera dla menu i ekranów, które z niego się otwierają.
typedef MenuSources = (RankingSource, ProfileSource, GroupsSource, EnergySource, CosmeticsSource, FriendsSource);

/// Ranking, profil, grupy, energia, kosmetyki i znajomi z serwera [host], na jednej sesji konta urządzenia.
MenuSources nakamaSources(String host) {
  final api = NakamaApi(host, appDeviceId.get);
  return (
    NakamaRanking(api),
    NakamaProfile(api),
    NakamaGroups(api),
    NakamaEnergy(api),
    NakamaCosmetics(api),
    NakamaFriends(api),
  );
}

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key, this.sources = nakamaSources});

  /// Źródła dla adresu serwera; w testach atrapy.
  final MenuSources Function(String host) sources;

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  late final _host = TextEditingController(text: defaultHost());

  int get _avatar => gameSettings.avatar ?? 0;
  String _botLevel = 'normal';
  GameMode _mode = GameMode.moment;

  /// Własne punkty w wybranym trybie; null = jeszcze nie wiadomo albo brak serwera.
  int? _points;
  MenuSources? _sources;
  String? _sourcesHost;
  int _pointsRequest = 0;

  /// Energia (ADR 0017); null = jeszcze nie wiadomo, brak serwera albo serwer bez limitu.
  Energy? _energy;
  bool _showEnergy = false;
  Timer? _energyTimer;
  int _energyRequest = 0;

  /// Zaproszenia do znajomych czekające na odpowiedź.
  int _invites = 0;

  @override
  void initState() {
    super.initState();
    _loadPoints();
    _loadEnergy();
    _loadInvites();
  }

  @override
  void dispose() {
    _energyTimer?.cancel();
    _host.dispose();
    super.dispose();
  }

  /// Źródła dla bieżącego adresu serwera (adres można zmienić w ustawieniach).
  Widget _tournamentMatch(String matchId, GameMode mode) =>
      OnlineScreen(host: _host.text.trim(), avatar: _avatar, mode: mode, tournamentMatch: matchId);

  MenuSources _current() {
    final host = _host.text.trim();
    if (_sources == null || _sourcesHost != host) {
      _sources = widget.sources(host);
      _sourcesHost = host;
    }
    return _sources!;
  }

  Future<void> _loadPoints() async {
    final request = ++_pointsRequest;
    setState(() => _points = null);
    int? points;
    try {
      points = await _current().$1.myPoints(_mode);
    } catch (e) {
      // Bez serwera pasek pokazuje „—”; szczegóły tylko w konsoli buildu debug.
      if (kDebugMode) debugPrint('Nakama: $e');
    }
    if (mounted && request == _pointsRequest) setState(() => _points = points);
  }

  Future<void> _loadEnergy() async {
    final request = ++_energyRequest;
    _energyTimer?.cancel();
    Energy? energy;
    var show = true;
    try {
      energy = await _current().$4.load();
      show = energy != null; // serwer bez limitu: nie ma czego pokazywać
    } catch (e) {
      // Bez serwera znacznik pokazuje „—/25”.
      if (kDebugMode) debugPrint('Nakama: $e');
    }
    if (!mounted || request != _energyRequest) return;
    final left = energy?.leftAt(DateTime.now());
    // Sekunda zapasu, żeby serwer na pewno już doliczył energię.
    if (left != null) _energyTimer = Timer(left + const Duration(seconds: 1), _loadEnergy);
    setState(() {
      _energy = energy;
      _showEnergy = show;
    });
  }

  Future<void> _loadInvites() async {
    try {
      final invites = (await _current().$6.load()).received.length;
      if (mounted) setState(() => _invites = invites);
    } catch (e) {
      // Bez serwera przycisk nie ma liczby.
      if (kDebugMode) debugPrint('Nakama: $e');
    }
  }

  Future<void> _openEnergy() async {
    await showEnergyPage(context, _current().$4);
    if (mounted) _loadEnergy();
  }

  /// Bez energii od razu kartka; ostatecznie i tak decyduje serwer przy wejściu do kolejki.
  void _quickMatch() => _energy?.empty ?? false
      ? _openEnergy()
      : _open(OnlineScreen(host: _host.text.trim(), avatar: _avatar, mode: _mode));

  void _setMode(GameMode mode) {
    setState(() => _mode = mode);
    _loadPoints();
  }

  /// Po powrocie z innego ekranu punkty, energia i zaproszenia mogły się zmienić.
  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));
    if (!mounted) return;
    _loadPoints();
    _loadEnergy();
    _loadInvites();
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
                  onRanking: () => _open(RankingScreen(source: _current().$1, mode: _mode)),
                  avatar: _avatar,
                  onAvatar: () => _open(ProfileScreen(
                      source: _current().$2, cosmetics: _current().$5, googleToken: appGoogleToken)),
                  energy: _showEnergy ? EnergyBadge(energy: _energy, onTap: _openEnergy) : null,
                  onSettings: () => _open(SettingsScreen(host: _host, profile: () => _current().$2)),
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(marginX + 12, 8, 16, 24),
                      child: Column(
                        children: [
                          const GameTitle(),
                          const SizedBox(height: 24),
                          // Tryb dla szybkiego meczu i gry z botem (ADR 0009).
                          ModeChoice(
                            value: _mode,
                            onChanged: _setMode,
                          ),
                          const SizedBox(height: 16),
                          InkButton(
                            label: 'Quick match',
                            primary: true,
                            seed: 11,
                            onPressed: _quickMatch,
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
                                    combo: _mode == GameMode.combo,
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
                                BotAvatar(face: botFaceForLevel[level]!, size: 44, ink: selected ? context.palette.inkB : context.palette.pencil),
                          ),
                          const SizedBox(height: 14),
                          InkButton(
                            label: _invites == 0 ? 'Groups' : 'Groups · $_invites new',
                            seed: 29,
                            onPressed: () => _open(GroupsScreen(
                                source: _current().$3, friends: _current().$6, mode: _mode, match: _tournamentMatch)),
                          ),
                          const SizedBox(height: 14),
                          InkButton(
                            label: 'Shop',
                            seed: 31,
                            onPressed: () => _open(ShopScreen(profile: _current().$2, cosmetics: _current().$5)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const AdBanner(),
              ],
            ),
          ),
        ),
      );
}

/// Pasek u góry: własne punkty rankingu po lewej (tap otwiera ranking), ustawienia, energia i awatar w prawym rogu.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.points,
    required this.mode,
    required this.onRanking,
    required this.avatar,
    required this.onAvatar,
    required this.onSettings,
    required this.energy,
  });

  final int? points;
  final GameMode mode;
  final VoidCallback onRanking;
  final int avatar;
  final VoidCallback onAvatar;
  final VoidCallback onSettings;
  final Widget? energy;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(marginX + 12, 6, 10, 0),
        // Na wąskim telefonie znika podpis „Ranking”, żeby zmieściła się energia.
        child: LayoutBuilder(builder: (context, box) => _row(context, energy == null || box.maxWidth >= 330)),
      );

  Widget _row(BuildContext context, bool wide) => Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              // Punkty z tablicy trybu wybranego przełącznikiem (ADR 0011); zapisuje je tylko serwer.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Semantics(
                  button: true,
                  label: 'Ranking: ${points == null ? 'unknown' : pointsText(points!)} in ${mode.label}. '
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
                          if (wide) ...[
                            Text('Ranking', style: hand(20, color: context.palette.pencil)),
                            const SizedBox(width: 8),
                          ],
                          Text(points == null ? '—' : pointsText(points!), style: bigHand(context.palette, 28, color: context.palette.inkA)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: onSettings,
            icon: InkIcon(Icons.settings_outlined, color: context.palette.inkA, size: 26),
          ),
          if (energy != null) energy!,
          const SizedBox(width: 4),
          Semantics(
            button: true,
            label: 'Profile',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onAvatar,
              child: DoodleAvatar(index: avatar, size: 52),
            ),
          ),
        ],
      );
}
