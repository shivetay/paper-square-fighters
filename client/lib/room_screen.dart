// Wyzwanie przez link (ADR 0029): wysłanie linku, wejście kodem i czekanie w pokoju na drugą osobę.
// Dopóki ekran jest na wierzchu, pyta serwer co 2 s; to jest obecność gracza. Mecz tworzy serwer.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'crash/crash_place.dart';
import 'feedback/game_feedback.dart';
import 'net/codes.dart';
import 'net/nakama_service.dart' show GameMode;
import 'net/rooms.dart';
import 'room_links.dart';
import 'tournament_screen.dart' show MatchScreenBuilder;
import 'ui/group_notes.dart';
import 'ui/match_hud.dart' show AfterMatch;
import 'ui/materials.dart';
import 'ui/mode_choice.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';
import 'ui/tutorial_note.dart';

/// Czy gracz widzi grę. Pod oknem udostępniania i w tle go w pokoju nie ma.
bool get appInFront => (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) == AppLifecycleState.resumed;

/// Systemowe okno udostępniania.
Future<void> _shareText(String text) => SharePlus.instance.share(ShareParams(text: text));

class RoomScreen extends StatefulWidget {
  const RoomScreen(
      {super.key,
      required this.source,
      required this.match,
      required this.botMatch,
      this.code,
      this.mode = GameMode.moment,
      this.share = _shareText});

  final RoomsSource source;

  /// Ekran meczu z pokoju; zwraca [AfterMatch].
  final MatchScreenBuilder match;

  /// Mecz z botem dla gościa, który czeka.
  final Widget Function(GameMode mode) botMatch;

  /// Kod z linku; null = własne wyzwanie.
  final String? code;

  /// Tryb nowego pokoju na starcie.
  final GameMode mode;

  /// Wysłanie wiadomości z linkiem; podmieniane w testach.
  final Future<void> Function(String text) share;

  static const refreshEvery = Duration(seconds: 2);

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  /// Zerwane połączenie potrafi nie zgłosić błędu.
  static const _requestTimeout = Duration(seconds: 6);

  late final Timer _timer = Timer.periodic(RoomScreen.refreshEvery, (_) => _poll());
  late final _lifecycle = AppLifecycleListener(onResume: _poll);
  late GameMode _mode = widget.mode;

  /// Pokój, w którym jest gracz; null = wybór trybu i wysłanie linku.
  late String? _code = widget.code;
  RoomState? _room;
  String? _done; // ostatni mecz z tego pokoju
  bool _notesRead = false; // karteczki z zasadami są przed wejściem, bo potem mecz może ruszyć od razu

  late bool _loaded = widget.code != null; // czy własny pokój jest już sprawdzony
  bool _busy = false; // jedno odpytanie naraz
  bool _away = false; // gracz jest w meczu albo czyta karteczkę
  bool _creating = false;
  bool _replacing = false; // nowy link zastąpi działający
  bool _offline = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _timer; // start odpytywania
    _lifecycle;
    WidgetsBinding.instance.addPostFrameCallback((_) => _poll());
  }

  @override
  void dispose() {
    _timer.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  /// Czy gracz jest w pokoju. Zamykany ekran żyje jeszcze przez czas animacji, a wtedy nie może zacząć meczu.
  bool get _present => mounted && !_away && appInFront && ModalRoute.of(context)!.isCurrent;

  Future<void> _poll() async {
    if (_busy || !_present) return;
    final code = _code;
    if (code == null && _loaded) return;
    _busy = true;
    RoomState? room;
    try {
      if (code == null) {
        await _loadOwn();
      } else if (_notesRead || await _readNotes(code)) {
        room = await widget.source.enter(code, done: _done).timeout(_requestTimeout);
      }
      if (!mounted) return;
      if (room != null && code != _code) room = null; // gracz zdążył zmienić pokój
      setState(() {
        _offline = false;
        if (room != null) _room = room;
      });
    } on RoomRefused catch (e) {
      if (mounted && code == _code) _leave(e.error);
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      if (mounted) setState(() => _offline = true);
    } finally {
      _busy = false;
    }
    if (room?.matchId case final id?) {
      if (_present) await _play(id, room!.mode);
    } else if (code == null && _code != null) {
      await _poll(); // własny pokój wczytany: wejście bez czekania na zegar
    }
  }

  Future<void> _loadOwn() async {
    final own = await widget.source.load().timeout(_requestTimeout);
    if (!mounted || _code != null) return;
    setState(() {
      _loaded = true;
      if (own != null) _showOwn(own);
    });
  }

  void _showOwn(Room own) {
    _code = own.code;
    _room = RoomState(host: true, mode: own.mode, expiresIn: own.expiresIn);
    _mode = own.mode;
    _done = null;
    _notesRead = false;
    _replacing = false;
  }

  /// Karteczki samouczka przed meczem (ADR 0028). Tryb zna serwer, więc gość najpierw podgląda pokój.
  /// false = jeszcze nie wchodzimy.
  Future<bool> _readNotes(String code) async {
    if (GameMode.values.any(modeNotesLeft)) {
      final room = _room ?? await widget.source.enter(code, look: true).timeout(_requestTimeout);
      if (!_present || code != _code) return false;
      setState(() => _room = room);
      _away = true;
      final read = await showModeNotes(context, room.mode);
      _away = false;
      if (!mounted || code != _code) return false;
      if (!read) {
        // Kartkę zamknął gracz albo otwierany link, który zamknie też ten ekran.
        if (ModalRoute.of(context)!.isCurrent) Navigator.pop(context);
        return false;
      }
    }
    _notesRead = true;
    return true;
  }

  /// Pokoju już nie ma albo jest zajęty: wraca wysyłanie własnego linku, a jeśli gracz ma swój pokój, to on.
  void _leave(RoomError error) {
    final host = _room?.host ?? false;
    setState(() {
      _notice = error == RoomError.taken
          ? 'This room is taken. Your friend is playing someone else.'
          : host
              ? 'This link has expired. Send a new one.'
              : 'This link no longer works. Ask your friend for a new one.';
      _code = null;
      _room = null;
      _offline = false;
      _loaded = false;
    });
  }

  Future<void> _play(String matchId, GameMode mode) async {
    _away = true;
    gameFeedback.opponentFound();
    final choice = await Navigator.push(
        context,
        MaterialPageRoute<AfterMatch>(
            settings: CrashPlace(CrashScreen.online, mode), builder: (_) => widget.match(matchId, mode)));
    _away = false;
    if (!mounted) return;
    if (choice != AfterMatch.retry) _done = matchId;
    if (roomLinks.pending != null) return roomLinks.remind();
    if (choice != AfterMatch.next && choice != AfterMatch.retry) return Navigator.pop(context);
    await _poll();
  }

  Future<void> _playBot(GameMode mode) async {
    _away = true;
    await Navigator.push(
        context,
        MaterialPageRoute<AfterMatch>(
            settings: CrashPlace(CrashScreen.training, mode), builder: (_) => widget.botMatch(mode)));
    _away = false;
    if (!mounted) return;
    roomLinks.remind();
    await _poll();
  }

  Future<void> _create() async {
    if (_creating) return;
    _creating = true;
    setState(() => _notice = null);
    try {
      final own = await widget.source.create(_mode).timeout(_requestTimeout);
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _showOwn(own);
      });
      await _send(own.code);
    } on RoomRefused {
      if (mounted) setState(() => _notice = 'Too many new links. Try again in an hour.');
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      if (mounted) setState(() => _notice = 'No connection. Try again in a moment.');
    } finally {
      _creating = false;
    }
  }

  Future<void> _send(String code) async {
    try {
      await widget.share(roomMessage(code));
    } catch (e) {
      if (kDebugMode) debugPrint('Share: ${e.runtimeType}');
      if (mounted) setState(() => _notice = 'Could not open sharing. Send your friend the code.');
    }
  }

  Future<void> _askCode() async {
    final code = await askAndSend<String>(context,
        title: 'Have a code?',
        label: 'Room code',
        button: 'Enter',
        maxLength: 9,
        capitals: true,
        send: (text) async => parseCode(text) ?? (throw const RoomRefused(RoomError.invalid)),
        invalid: 'A code has 8 letters and digits, like K7QX-2MPA.');
    if (code == null || !mounted) return;
    setState(() {
      _code = code;
      _room = null;
      _done = null;
      _notesRead = false;
      _notice = null;
    });
    await _poll();
  }

  void _newLink() => setState(() {
        _code = null;
        _room = null;
        _notice = null;
        _replacing = true;
      });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final room = _room;
    return Scaffold(
      body: PaperBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(marginX + 12, 4, 16, 24),
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.pop(context),
                    icon: InkIcon(Icons.arrow_back, color: palette.inkA),
                  ),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text('Challenge',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: bigHand(palette, 34, color: palette.inkA)),
                    ),
                  ),
                ],
              ),
              if (_offline || _notice != null)
                Semantics(
                  liveRegion: true,
                  child: Text(_offline ? 'No connection. Trying again…' : _notice!, style: hand(22, color: palette.inkB)),
                ),
              const SizedBox(height: 12),
              if (_code case final code?)
                if (room == null) _pencil('Loading…') else if (room.host) ..._own(code, room) else ..._guest(room)
              else ...[
                if (_loaded) ..._setup() else _pencil('Loading…'),
                const SizedBox(height: 28),
                _haveCode(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _left(Widget child) => Align(alignment: Alignment.centerLeft, child: child);

  Widget _haveCode() => _left(InkButton(label: 'Have a code?', seed: 113, onPressed: _askCode));

  Widget _pencil(String text) => Text(text, style: hand(20, color: context.palette.pencil));

  Widget _status(String text) => Semantics(
      liveRegion: true, child: Text(text, style: bigHand(context.palette, 26, color: context.palette.inkB)));

  List<Widget> _setup() => [
        _pencil('Pick a mode and send the link. Friends without the game can get it from the link.'),
        const SizedBox(height: 8),
        _left(ModeChoice(value: _mode, onChanged: (mode) => setState(() => _mode = mode))),
        const SizedBox(height: 12),
        _left(InkButton(label: 'Send link', primary: true, seed: 109, onPressed: _create)),
        if (_replacing) ...[
          const SizedBox(height: 10),
          _pencil('Your old link will stop working.'),
        ],
      ];

  List<Widget> _own(String code, RoomState room) => [
        _status('Waiting for ${room.nick ?? 'your friend'}…'),
        const SizedBox(height: 4),
        _pencil('The match starts when you are both here. You can come back later, the link still works.'),
        const SizedBox(height: 20),
        _pencil('${room.mode.label} · room code'),
        _left(FittedBox(
          fit: BoxFit.scaleDown,
          child: SelectableText(displayCode(code), style: bigHand(context.palette, 40, color: context.palette.inkA)),
        )),
        _pencil('The link works for ${_timeLeft(room.expiresIn)}.'),
        const SizedBox(height: 16),
        _left(InkButton(label: 'Send link', primary: true, seed: 109, onPressed: () => _send(code))),
        const SizedBox(height: 14),
        _left(InkButton(label: 'New link', seed: 127, onPressed: _newLink)),
        const SizedBox(height: 14),
        _haveCode(),
      ];

  List<Widget> _guest(RoomState room) => [
        _status('Waiting for ${room.nick ?? 'your friend'}…'),
        const SizedBox(height: 4),
        _pencil('${room.mode.label} · the match starts when you are both here. Tell your friend you are waiting!'),
        const SizedBox(height: 20),
        _left(InkButton(label: 'Play vs bot', seed: 23, onPressed: () => _playBot(room.mode))),
      ];

  static String _timeLeft(Duration left) {
    final minutes = (left.inSeconds / 60).ceil();
    return minutes > 60 ? '${(minutes / 60).ceil()} h' : '$minutes min';
  }
}
