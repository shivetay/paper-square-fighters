// Profil gracza: nick, awatar i powiązanie z Google. Nick sprawdza i zapisuje serwer; awatar działa też offline.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'ads/ad_banner.dart';
import 'feedback/settings.dart';
import 'net/account.dart';
import 'net/google_token.dart';
import 'ui/avatars.dart';
import 'ui/notebook.dart';
import 'ui/painters.dart';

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
  const ProfileScreen({super.key, required this.source, this.googleToken});

  final ProfileSource source;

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
  }

  @override
  void dispose() {
    _nick.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final p = await widget.source.load();
      // Wybór z urządzenia ma pierwszeństwo (mógł powstać offline); bez niego bierzemy awatar z serwera.
      final local = gameSettings.avatar;
      if (local == null) {
        if (p.avatar != null) await gameSettings.setAvatar(p.avatar);
      } else if (local != p.avatar) {
        await widget.source.setAvatar(local);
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
      if (mounted) _show(p);
    }
  }

  void _show(Profile p) => setState(() {
        _profile = p;
        _nick.text = p.nick;
      });

  Future<bool> _confirmSwitch(String saved) async =>
      await showTornPage<bool>(
        context,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Switch profile?', style: hand(30, color: inkB)),
            const SizedBox(height: 8),
            Text(
              'This Google account already has the profile $saved. If you switch to it, ${_profile!.nick} '
              'and its ranking points will be deleted. This cannot be undone.',
              style: hand(22, color: inkA),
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

  Future<void> _pickAvatar(int i) async {
    final saved = gameSettings.setAvatar(i);
    setState(() {});
    await saved;
    try {
      await widget.source.setAvatar(i);
    } catch (e) {
      // Zostaje na urządzeniu; serwer dostanie go przy następnym otwarciu profilu.
      if (kDebugMode) debugPrint('Nakama: $e');
    }
  }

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
                          icon: const Icon(Icons.arrow_back, color: inkA),
                        ),
                        Semantics(header: true, child: Text('Profile', style: hand(34, color: inkA))),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ..._nickSection(),
                    const SizedBox(height: 28),
                    Text('Your avatar', style: hand(26, color: inkA)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 14,
                      runSpacing: 14,
                      children: [
                        for (var i = 0; i < avatarCount; i++)
                          Semantics(
                            button: true,
                            selected: i == (gameSettings.avatar ?? 0),
                            label: 'Avatar: ${avatarNames[i]}',
                            excludeSemantics: true,
                            child: GestureDetector(
                              onTap: () => _pickAvatar(i),
                              child: DoodleAvatar(index: i, size: 68, selected: i == (gameSettings.avatar ?? 0)),
                            ),
                          ),
                      ],
                    ),
                    if (widget.googleToken != null && _profile != null) ..._googleSection(_profile!),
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

  List<Widget> _googleSection(Profile p) => [
        const SizedBox(height: 28),
        Text('Google', style: hand(26, color: inkA)),
        const SizedBox(height: 6),
        Text(
          p.google
              ? 'Connected. Sign in with the same Google account on a new phone to get this profile back.'
              : 'Connect Google to keep your nick and points if you change or lose your phone.',
          style: hand(20, color: pencil),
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
          Semantics(liveRegion: true, child: Text(_googleError!, style: hand(20, color: inkB))),
        ],
      ];

  List<Widget> _nickSection() {
    final p = _profile;
    if (p == null) {
      return [Text(_offline ? 'No connection. Your nick will show up here online.' : 'Loading…', style: hand(22, color: pencil))];
    }
    final next = DateTime.fromMillisecondsSinceEpoch(p.nextNickAt);
    final locked = next.isAfter(DateTime.now());
    return [
      TextField(
        controller: _nick,
        enabled: !locked,
        maxLength: 16,
        autocorrect: false,
        style: hand(28, color: inkA),
        onSubmitted: (_) => _saveNick(),
        decoration: InputDecoration(
          labelText: 'Your nick',
          labelStyle: hand(20, color: pencil),
          helperText: locked ? 'You can change it again on ${_months[next.month - 1]} ${next.day}.' : _nickRules,
          helperMaxLines: 3,
          helperStyle: hand(18, color: pencil),
          errorText: _error,
          errorMaxLines: 3,
          errorStyle: hand(18, color: inkB),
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
