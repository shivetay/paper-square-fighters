// Profil gracza: nick, awatar, emotki, kartka, motyw i powiązanie z Google. Nick sprawdza i zapisuje serwer;
// wygląd można zmienić też offline.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'ads/ad_banner.dart';
import 'cosmetics_choice.dart';
import 'feedback/settings.dart';
import 'net/account.dart';
import 'net/cosmetics.dart';
import 'net/google_token.dart';
import 'purchases/group_places.dart';
import 'purchases/shop_purchases.dart';
import 'ui/avatars.dart';
import 'ui/cosmetic_tiles.dart';
import 'ui/materials.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';

const _nickRules = '3–16 letters, digits or _. You can change it once every 7 days.';
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _nickErrorText(NickError e) => switch (e) {
      NickError.invalid => 'Use 3–16 letters, digits or _.',
      NickError.profanity => 'Please pick a different nick.',
      NickError.taken => 'This nick is taken.',
      NickError.cooldown => 'You changed your nick recently. Try again later.',
    };

String _googleErrorText(GoogleError e) => switch (e) {
      GoogleError.unavailable => 'Google sign-in is not available yet.',
      GoogleError.alreadyLinked => 'This profile is already connected to another Google account.',
      GoogleError.token || GoogleError.inUse || GoogleError.notFound => 'Google sign-in did not work. Try again.',
    };

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.source, required this.cosmetics, this.googleToken});

  final ProfileSource source;
  final CosmeticsSource cosmetics;

  /// Pyta gracza o konto Google; null = bez logowania Google na tej platformie.
  final GoogleTokenProvider? googleToken;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _nick = TextEditingController();
  Profile? _profile;
  bool _offline = false;
  bool _saving = false;
  String? _error;
  bool _connecting = false;
  String? _googleError;

  @override
  void initState() {
    super.initState();
    _load();
    _syncCosmetics();
  }

  @override
  void dispose() {
    _nick.dispose();
    super.dispose();
  }

  Future<void> _syncCosmetics() async {
    try {
      await syncCosmetics(widget.cosmetics);
    } catch (e) {
      // Bez serwera widać rzeczy znane z ostatniego połączenia.
      if (kDebugMode) debugPrint('Nakama: $e');
    }
  }

  Future<void> _load() async {
    try {
      final p = await widget.source.load();
      // Wybór z urządzenia ma pierwszeństwo (mógł powstać offline); bez niego bierzemy awatar z serwera.
      final local = gameSettings.avatar;
      if (local == null) {
        if (p.avatar != null) await gameSettings.setAvatar(p.avatar);
      } else if (local != p.avatar) {
        try {
          await widget.source.setAvatar(local);
        } on AvatarRefused {
          await gameSettings.setAvatar(p.avatar); // gracz nie ma tego awatara
        }
      }
      if (!mounted) return;
      setState(() {
        _profile = p;
        _nick.text = p.nick;
      });
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      if (mounted) setState(() => _offline = true);
    }
  }

  Future<void> _saveNick() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    String? error;
    try {
      final p = await widget.source.setNick(_nick.text.trim());
      if (!mounted) return;
      _profile = p;
      _nick.text = p.nick;
    } on NickRefused catch (e) {
      error = _nickErrorText(e.error);
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      error = 'No connection. Try again in a moment.';
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  Future<void> _connectGoogle() async {
    if (_connecting) return;
    setState(() {
      _connecting = true;
      _googleError = null;
    });
    String? error;
    try {
      final token = await widget.googleToken!();
      if (token != null) await _link(token);
    } on GoogleRefused catch (e) {
      error = _googleErrorText(e.error);
    } catch (e) {
      if (kDebugMode) debugPrint('Google: $e');
      error = 'Could not connect Google. Try again in a moment.';
    }
    if (!mounted) return;
    setState(() {
      _connecting = false;
      _googleError = error;
    });
  }

  /// Powiązuje profil, a gdy konto Google ma już inny, pyta, czy na niego przejść. Profili nie łączymy.
  Future<void> _link(String token) async {
    try {
      final p = await widget.source.linkGoogle(token);
      if (mounted) _show(p);
    } on GoogleRefused catch (e) {
      if (e.error != GoogleError.inUse) rethrow;
      if (!mounted || !await _confirmSwitch(e.nick ?? '')) return;
      final p = await widget.source.switchToGoogle(token);
      await gameSettings.setAvatar(p.avatar);
      await gameSettings.setCosmetics(null); // wybór z zapisanego profilu
      _syncCosmetics();
      unawaited(shopPurchases.profileSwitched());
      groupPlacesPack.profileChanged();
      if (mounted) _show(p);
    }
  }

  void _show(Profile p) => setState(() {
        _profile = p;
        _nick.text = p.nick;
      });

  Future<bool> _confirmSwitch(String saved) async =>
      await showPanel<bool>(
        context,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Switch profile?', style: bigHand(context.palette, 30, color: context.palette.inkB)),
            const SizedBox(height: 8),
            Text(
              'This Google account already has the profile $saved. If you switch to it, ${_profile!.nick} '
              'and its ranking points will be deleted. This cannot be undone.',
              style: hand(22, color: context.palette.inkA),
            ),
          ],
        ),
        buttons: [
          Builder(
              builder: (context) =>
                  InkButton(label: 'Switch', width: 150, seed: 41, onPressed: () => Navigator.pop(context, true))),
          Builder(
              builder: (context) => InkButton(
                  label: 'Keep this one', width: 150, seed: 43, onPressed: () => Navigator.pop(context, false))),
        ],
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    // Scaffold zabiera tę wartość swojej treści, więc czytamy ją nad nim.
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      body: PaperBackground(
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(marginX + 12, 4, 20, 24),
                  children: [
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Back',
                          onPressed: () => Navigator.pop(context),
                          icon: InkIcon(Icons.arrow_back, color: context.palette.inkA),
                        ),
                        Semantics(header: true, child: Text('Profile', style: bigHand(context.palette, 34, color: context.palette.inkA))),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ..._nickSection(),
                    if (widget.googleToken != null && _profile != null) ..._googleSection(_profile!),
                    const SizedBox(height: 28),
                    ListenableBuilder(listenable: gameSettings, builder: (context, _) => _look()),
                  ],
                ),
              ),
              // Przy pisaniu nicku miejsce należy do pola tekstowego.
              Offstage(offstage: keyboardOpen, child: const AdBanner()),
            ],
          ),
        ),
      ),
    );
  }

  /// Awatar, sześć emotek, kartka, styl rysowania i motyw. Widać tylko darmowe i posiadane; resztę pokazuje sklep.
  Widget _look() {
    final c = gameSettings.cosmetics;
    Widget title(String text) => Semantics(header: true, child: Text(text, style: bigHand(context.palette, 26, color: context.palette.inkA)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title('Your avatar'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            for (var i = 0; i < avatarCount; i++)
              if (c.hasAvatar(i) || i == currentAvatar)
                Semantics(
                  button: true,
                  selected: i == currentAvatar,
                  label: 'Avatar: ${avatarNames[i]}',
                  excludeSemantics: true,
                  child: GestureDetector(
                    onTap: () => chooseAvatar(widget.source, i),
                    child: DoodleAvatar(index: i, size: 68, selected: i == currentAvatar),
                  ),
                ),
          ],
        ),
        const SizedBox(height: 28),
        title('Your emotes'),
        Text('Six for a match, one of each kind.', style: hand(20, color: context.palette.pencil)),
        for (final category in EmoteCategory.values) ...[
          const SizedBox(height: 12),
          Text(category.label, style: hand(20, color: context.palette.inkB)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              for (final e in category.emotes)
                if (c.hasEmote(e))
                  PickTile(
                    label: 'Emote: ${e.text}',
                    selected: c.emotes.contains(e),
                    onTap: () => chooseEmote(widget.cosmetics, e),
                    child: EmoteSample(e),
                  ),
            ],
          ),
        ],
        const SizedBox(height: 28),
        title('Your board'),
        if (c.theme != GameTheme.notebook) Text(boardThemeNote, style: hand(20, color: context.palette.pencil)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 14,
          children: [
            for (final b in BoardPaper.values)
              if (c.hasBoard(b))
                PickTile(
                  label: 'Board: ${b.label}',
                  selected: c.board == b,
                  onTap: () => chooseBoard(widget.cosmetics, b),
                  child: BoardSample(theme: GameTheme.notebook, paper: b),
                ),
          ],
        ),
        const SizedBox(height: 28),
        title('Your pen'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 14,
          children: [
            for (final p in CellPen.values)
              if (c.hasPen(p))
                PickTile(
                  label: 'Pen: ${p.label}',
                  selected: c.pen == p,
                  onTap: () => choosePen(widget.cosmetics, p),
                  child: BoardSample(pen: p),
                ),
          ],
        ),
        const SizedBox(height: 28),
        title('Your theme'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 14,
          children: [
            for (final t in GameTheme.values)
              if (c.hasTheme(t))
                PickTile(
                  label: 'Theme: ${t.label}',
                  selected: c.theme == t,
                  onTap: () => chooseTheme(widget.cosmetics, t),
                  child: BoardSample(theme: t),
                ),
          ],
        ),
      ],
    );
  }

  List<Widget> _googleSection(Profile p) => [
        const SizedBox(height: 28),
        Text('Google', style: bigHand(context.palette, 26, color: context.palette.inkA)),
        const SizedBox(height: 6),
        Text(
          p.google
              ? 'Connected. Sign in with the same Google account on a new phone to get this profile back.'
              : 'Connect Google to keep your nick and points if you change or lose your phone.',
          style: hand(20, color: context.palette.pencil),
        ),
        if (!p.google) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: InkButton(
                label: _connecting ? 'Connecting…' : 'Connect Google', width: 200, seed: 47, onPressed: _connectGoogle),
          ),
        ],
        if (_googleError != null) ...[
          const SizedBox(height: 8),
          Semantics(liveRegion: true, child: Text(_googleError!, style: hand(20, color: context.palette.inkB))),
        ],
      ];

  List<Widget> _nickSection() {
    final p = _profile;
    if (p == null) {
      return [Text(_offline ? 'No connection. Your nick will show up here online.' : 'Loading…', style: hand(22, color: context.palette.pencil))];
    }
    final next = DateTime.fromMillisecondsSinceEpoch(p.nextNickAt);
    final locked = next.isAfter(DateTime.now());
    return [
      TextField(
        controller: _nick,
        enabled: !locked,
        maxLength: 16,
        autocorrect: false,
        style: bigHand(context.palette, 28, color: context.palette.inkA),
        onSubmitted: (_) => _saveNick(),
        decoration: InputDecoration(
          labelText: 'Your nick',
          labelStyle: hand(20, color: context.palette.pencil),
          helperText: locked ? 'You can change it again on ${_months[next.month - 1]} ${next.day}.' : _nickRules,
          helperMaxLines: 3,
          helperStyle: hand(18, color: context.palette.pencil),
          errorText: _error,
          errorMaxLines: 3,
          errorStyle: hand(18, color: context.palette.inkB),
        ),
      ),
      if (!locked) ...[
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: InkButton(label: _saving ? 'Saving…' : 'Save nick', width: 160, seed: 37, onPressed: _saveNick),
        ),
      ],
    ];
  }
}
