// Ekran główny: kartka zeszytu z paskiem gracza (ranking, ustawienia, awatar) i wyborem trybu gry.

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'ads/ad_banner.dart';
import 'crash/crash_place.dart';
import 'crash/crash_reports.dart';
import 'frenzy_training_screen.dart';
import 'feedback/settings.dart';
import 'game/frenzy.dart';
import 'groups_screen.dart';
import 'menu_gate.dart';
import 'net/account.dart';
import 'net/cosmetics.dart';
import 'net/device_id.dart';
import 'net/energy.dart';
import 'net/friends.dart';
import 'net/google_token.dart';
import 'net/groups.dart';
import 'net/nakama_service.dart' show GameMode;
import 'net/purchases.dart';
import 'net/ranking.dart';
import 'net/rooms.dart';
import 'online_screen.dart';
import 'profile_screen.dart';
import 'purchases/group_places.dart';
import 'purchases/shop_purchases.dart';
import 'ranking_screen.dart';
import 'room_links.dart';
import 'room_screen.dart';
import 'settings_screen.dart';
import 'shop_screen.dart';
import 'training_screen.dart';
import 'ui/avatars.dart';
import 'ui/energy.dart';
import 'ui/match_hud.dart' show AfterMatch;
import 'ui/mode_choice.dart';
import 'ui/materials.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';
import 'ui/tutorial_note.dart';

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
typedef MenuSources = (
  RankingSource,
  ProfileSource,
  GroupsSource,
  EnergySource,
  CosmeticsSource,
  FriendsSource,
  PurchasesSource,
  RoomsSource,
);

/// Ranking, profil, grupy, energia, kosmetyki, znajomi, zakupy i pokój wyzwania z serwera [host], na jednej
/// sesji konta urządzenia.
MenuSources nakamaSources(String host) {
  final api = appApi(host);
  return (
    NakamaRanking(api),
    NakamaProfile(api),
    NakamaGroups(api),
    NakamaEnergy(api),
    NakamaCosmetics(api),
    NakamaFriends(api),
    NakamaPurchases(api),
    NakamaRooms(api),
  );
}

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key, this.sources = nakamaSources});

  /// Źródła dla adresu serwera; w testach atrapy.
  final MenuSources Function(String host) sources;

  /// Co ile menu sprawdza, czy ktoś czeka w pokoju.
  static const roomEvery = Duration(seconds: 5);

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

  /// Własny pokój wyzwania (ADR 0029); null = brak albo jeszcze nie wiadomo.
  Room? _room;
  Timer? _roomTimer;
  int _roomRequest = 0;
  bool _linkWaiting = false; // link czeka, aż na wierzchu będzie menu
  late final AppLifecycleListener _lifecycle;

  /// Czy to nowy gracz (ADR 0028); trwa, dopóki serwer nie odpowie.
  late Future<void> _veteranCheck;
  bool _starting = false; // „Quick match” już działa: drugi klik nic nie robi

  @override
  void initState() {
    super.initState();
    _loadPoints();
    _loadEnergy();
    _loadInvites();
    _loadRoom();
    _lifecycle = AppLifecycleListener(onResume: _loadRoom);
    roomLinks.addListener(_onLink);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onLink()); // link, który uruchomił aplikację
    _veteranCheck = _checkVeteran();
    shopPurchases.start(() => _current().$7);
    groupPlacesPack.start(() => _current().$7);
  }

  @override
  void dispose() {
    _energyTimer?.cancel();
    _roomTimer?.cancel();
    _lifecycle.dispose();
    roomLinks.removeListener(_onLink);
    _host.dispose();
    super.dispose();
  }

  Widget _tournamentMatch(String matchId, GameMode mode) =>
      OnlineScreen(host: _host.text.trim(), avatar: _avatar, mode: mode, tournamentMatch: matchId);

  Widget _roomMatch(String matchId, GameMode mode) =>
      OnlineScreen(host: _host.text.trim(), avatar: _avatar, mode: mode, roomMatch: matchId);

  /// Źródła dla bieżącego adresu serwera (adres można zmienić w ustawieniach).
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

  /// Kto czeka w pokoju. Dopóki gracz ma pokój, menu pyta co 5 s, a w tle przestaje.
  Future<void> _loadRoom() async {
    final request = ++_roomRequest;
    _roomTimer?.cancel();
    Room? room;
    try {
      room = await _current().$8.load();
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      // Chwilowy brak sieci nie kończy sprawdzania.
      if (_room case final known?) room = Room(code: known.code, mode: known.mode, expiresIn: known.expiresIn);
    }
    if (!mounted || request != _roomRequest) return;
    setState(() => _room = room);
    if (room != null) _roomTimer = Timer(MenuScreen.roomEvery, _refreshRoom);
  }

  void _refreshRoom() {
    if (!appInFront) return; // wznowi powrót aplikacji
    if (ModalRoute.of(context)!.isCurrent) {
      _loadRoom();
    } else {
      _roomTimer = Timer(MenuScreen.roomEvery, _refreshRoom);
    }
  }

  Future<void> _openRoom([String? code]) => _open(
      const CrashPlace(CrashScreen.room),
      RoomScreen(
          source: _current().$8,
          code: code,
          mode: _mode,
          match: _roomMatch,
          botMatch: (mode) => _botMatch(mode, _botLevel)));

  /// Pokój z linku otwiera się nad menu: inne ekrany się zamykają, a trwający mecz kończy się najpierw.
  void _onLink() {
    if (!mounted || roomLinks.pending == null) return;
    menuGate.closeScreens();
    if (_linkWaiting) return;
    _linkWaiting = true;
    unawaited(menuGate.onMenu(() async {
      _linkWaiting = false;
      if (!mounted) return;
      final code = roomLinks.take();
      if (code != null) unawaited(_openRoom(code));
    }));
  }

  Future<void> _openEnergy() async {
    await showEnergyPage(context, _current().$4);
    if (mounted) _loadEnergy();
  }

  /// Punkty w którymkolwiek trybie: gracz sprzed samouczka albo na nowym telefonie nie potrzebuje rozgrzewki.
  Future<void> _checkVeteran() async {
    if (gameSettings.warmupDone) return;
    final ranking = _current().$1;
    Future<void> check(GameMode mode) async {
      try {
        if (await ranking.myPoints(mode) > 0) await gameSettings.skipTutorial();
      } catch (e) {
        // Bez serwera rozgrzewka zostaje.
        if (kDebugMode) debugPrint('Nakama: $e');
      }
    }

    await Future.wait(GameMode.values.map(check));
  }

  /// Dwa pierwsze mecze są z botem w telefonie (ADR 0028), następne z ludźmi.
  Future<void> _quickMatch() async {
    if (_starting) return;
    _starting = true;
    final mode = _mode;
    try {
      if (!gameSettings.warmupDone) {
        await _veteranCheck.timeout(const Duration(milliseconds: 1500), onTimeout: () {});
        // W czasie czekania gracz mógł otworzyć inny ekran.
        if (!mounted || !ModalRoute.of(context)!.isCurrent) return;
      }
      if (!gameSettings.warmupDone) {
        final choice = await _open(CrashPlace(CrashScreen.training, mode), _botMatch(mode, 'easy', quick: true));
        if (choice != AfterMatch.next || !mounted) return;
      }
      await _onlineMatch(mode);
    } finally {
      _starting = false;
    }
  }

  /// Bez energii od razu kartka; ostatecznie i tak decyduje serwer przy wejściu do kolejki.
  Future<void> _onlineMatch(GameMode mode) async {
    if (_energy?.empty ?? false) return _openEnergy();
    // Bez karteczek mecz otwiera się od razu: czekanie wpuściłoby tu okno z menuGate.
    if (modeNotesLeft(mode) && (!await showModeNotes(context, mode) || !mounted)) return;
    await _open(CrashPlace(CrashScreen.online, mode), OnlineScreen(host: _host.text.trim(), avatar: _avatar, mode: mode));
  }

  Widget _botMatch(GameMode mode, String level, {bool quick = false}) => mode == GameMode.frenzy
      ? FrenzyTrainingScreen(
          botTapsPerS: frenzyBotTapsPerS[level]!, botFace: botFaceForLevel[level]!, avatar: _avatar, quick: quick)
      : TrainingScreen(
          combo: mode == GameMode.combo,
          botSigmaMs: botSigmaMs[level]!,
          botFace: botFaceForLevel[level]!,
          avatar: _avatar,
          quick: quick);

  void _setMode(GameMode mode) {
    setState(() => _mode = mode);
    _loadPoints();
  }

  /// Po powrocie z innego ekranu punkty, energia, zaproszenia i pokój mogły się zmienić.
  Future<AfterMatch?> _open(CrashPlace place, Widget screen) async {
    final choice =
        await Navigator.push(context, MaterialPageRoute<AfterMatch>(settings: place, builder: (_) => screen));
    if (!mounted) return choice;
    _loadPoints();
    _loadEnergy();
    _loadInvites();
    _loadRoom();
    _veteranCheck = _checkVeteran();
    // Po „Next match” od razu rusza następny mecz, więc pytanie o raporty awarii czeka na powrót z niego.
    if (choice != AfterMatch.next) unawaited(crashReports.askIfDue());
    return choice;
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
                  onRanking: () => _open(const CrashPlace(CrashScreen.ranking), RankingScreen(source: _current().$1, mode: _mode)),
                  avatar: _avatar,
                  onAvatar: () => _open(const CrashPlace(CrashScreen.profile), ProfileScreen(
                      source: _current().$2, cosmetics: _current().$5, googleToken: appGoogleToken)),
                  energy: _showEnergy ? EnergyBadge(energy: _energy, onTap: _openEnergy) : null,
                  onSettings: () => _open(const CrashPlace(CrashScreen.settings), SettingsScreen(host: _host, profile: () => _current().$2)),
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
                          const _WarmupLine(),
                          InkButton(
                            label: _room?.waiting == null ? 'Challenge a friend' : 'Challenge · ${_room!.waiting} is waiting',
                            seed: 37,
                            onPressed: _openRoom,
                          ),
                          const SizedBox(height: 14),
                          InkButton(
                            label: 'Play vs bot',
                            seed: 23,
                            onPressed: () => _open(CrashPlace(CrashScreen.training, _mode), _botMatch(_mode, _botLevel)),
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
                            onPressed: () => _open(const CrashPlace(CrashScreen.groups), GroupsScreen(
                                source: _current().$3, friends: _current().$6, mode: _mode, match: _tournamentMatch)),
                          ),
                          const SizedBox(height: 14),
                          InkButton(
                            label: 'Shop',
                            seed: 31,
                            onPressed: () => _open(const CrashPlace(CrashScreen.shop), ShopScreen(profile: _current().$2, cosmetics: _current().$5)),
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

/// Odstęp pod „Quick match”, a w rozgrzewce dopisek, że to jeszcze mecz z botem.
class _WarmupLine extends StatelessWidget {
  const _WarmupLine();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: gameSettings,
        builder: (context, _) => gameSettings.warmupDone
            ? const SizedBox(height: 22)
            : Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 14),
                child: Transform.rotate(
                  angle: -0.03,
                  child: Text('warm-up vs bot · ${gameSettings.warmupMatches + 1} of $warmupGoal',
                      textAlign: TextAlign.center, style: hand(20, color: context.palette.pencil)),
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
