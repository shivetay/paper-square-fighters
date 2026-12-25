// Ranking punktowy (ADR 0011): tablica roku dla trybu, top 100 i własna pozycja z sąsiadami.
// Tablice zapisuje tylko serwer; ekran je wyłącznie czyta.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'crash/crash_place.dart';
import 'hall_of_fame_screen.dart';
import 'net/nakama_service.dart' show GameMode;
import 'net/ranking.dart';
import 'ui/holo_card.dart';
import 'ui/mode_choice.dart';
import 'ui/materials.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';

class RankingScreen extends StatefulWidget {
  const RankingScreen({super.key, required this.source, this.mode = GameMode.moment, this.year});

  final RankingSource source;

  /// Zakładka na starcie: tryb z przełącznika w menu.
  final GameMode mode;

  /// Rok tablicy w nagłówku; domyślnie bieżący (tablice zerują się 01.01).
  final int? year;

  @override
  State<RankingScreen> createState() => _RankingScreenState();
}

class _RankingScreenState extends State<RankingScreen> {
  late GameMode _mode = widget.mode;
  RankingPage? _page;
  bool _loading = true;
  int _request = 0; // odrzuca odpowiedź dla zakładki, z której gracz już wyszedł

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() => _loading = true);
    try {
      final page = await widget.source.load(_mode);
      if (!mounted || request != _request) return;
      setState(() {
        _page = page;
        _loading = false;
      });
    } catch (e) {
      // Graczowi bez adresu serwera i treści wyjątku; szczegóły tylko w konsoli buildu debug.
      if (kDebugMode) debugPrint('Nakama: $e');
      if (!mounted || request != _request) return;
      await showNote(context, title: 'No connection', message: 'Could not load the ranking. Try again in a moment.');
      if (mounted) Navigator.pop(context);
    }
  }

  void _switch(GameMode mode) {
    if (mode == _mode) return;
    setState(() {
      _mode = mode;
      _page = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final year = widget.year ?? DateTime.now().year;
    return Scaffold(
      body: PaperBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(marginX + 4, 4, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      onPressed: () => Navigator.pop(context),
                      icon: InkIcon(Icons.arrow_back, color: context.palette.inkA),
                    ),
                    Semantics(header: true, child: Text('Ranking', style: bigHand(context.palette, 34, color: context.palette.inkA))),
                    const Spacer(),
                    Semantics(
                      label: 'Year $year. The ranking starts from zero every January 1.',
                      excludeSemantics: true,
                      child: Text('$year', style: bigHand(context.palette, 30, color: context.palette.inkB)),
                    ),
                  ],
                ),
              ),
              ModeChoice(
                value: _mode,
                onChanged: _switch,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(marginX + 12, 6, 16, 4),
                child: _HallButton(
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          settings: const CrashPlace(CrashScreen.hallOfFame),
                          builder: (_) => HallOfFameScreen(source: widget.source, mode: _mode))),
                ),
              ),
              Expanded(child: _body()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body() {
    final page = _page;
    if (_loading || page == null) {
      return Center(child: Text('Loading…', style: hand(22, color: context.palette.pencil)));
    }
    final me = widget.source.userId;
    return ListView(
      padding: const EdgeInsets.fromLTRB(marginX + 12, 8, 16, 24),
      children: [
        _Heading('Your position'),
        if (page.me == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('No points yet this year. Win or draw a quick match to get on the board.',
                style: hand(20, color: context.palette.pencil)),
          )
        else ...[
          const _ColumnLabels(),
          for (final e in page.around.isEmpty ? [page.me!] : page.around) RankingRow(entry: e, mine: e.userId == me),
        ],
        const SizedBox(height: 16),
        _Heading('Top $rankingTopLimit'),
        if (page.top.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('Nobody has scored yet this year. Be the first!', style: hand(20, color: context.palette.pencil)),
          )
        else ...[
          const _ColumnLabels(),
          for (final e in page.top) RankingRow(entry: e, mine: e.userId == me),
        ],
      ],
    );
  }
}

/// Wejście do Hall of Fame: puchar i podpis w ramce z długopisu.
class _HallButton extends StatelessWidget {
  const _HallButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Hall of Fame',
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: CustomPaint(
            painter: InkBoxPainter(seed: 73, fill: context.palette.paper, ink: context.palette.inkA, palette: context.palette, shadow: 2),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    TrophyIcon(size: 28, ink: context.palette.inkA),
                    const SizedBox(width: 10),
                    Expanded(child: Text('Hall of Fame', style: hand(24, color: context.palette.inkA))),
                    InkIcon(Icons.chevron_right, color: context.palette.inkA),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(text, style: bigHand(context.palette, 26, color: context.palette.inkA)),
        ),
      );
}

/// Podpisy kolumn nad listą.
class _ColumnLabels extends StatelessWidget {
  const _ColumnLabels();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            children: [
              SizedBox(width: 48, child: Text('#', style: hand(18, color: context.palette.pencil))),
              Expanded(child: Text('Player', style: hand(18, color: context.palette.pencil))),
              SizedBox(width: 72, child: Text('Points', textAlign: TextAlign.right, style: hand(18, color: context.palette.pencil))),
              SizedBox(width: 56, child: Text('Wins', textAlign: TextAlign.right, style: hand(18, color: context.palette.pencil))),
            ],
          ),
        ),
      );
}

/// Wiersz tablicy: miejsce, nazwa, punkty, wygrane. Własny wiersz jest zakreślony markerem
/// i ma dopisek „(you)”, żeby nie odróżniał go tylko kolor.
class RankingRow extends StatelessWidget {
  const RankingRow({super.key, required this.entry, this.mine = false});

  final RankingEntry entry;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final ink = mine ? context.palette.inkA : context.palette.text;
    final wins = entry.wins == 1 ? '1 win' : '${entry.wins} wins';
    return Semantics(
      label: '${mine ? 'You, ' : ''}place ${entry.rank}, ${entry.name}, ${pointsText(entry.points)}, $wins',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: mine
            ? BoxDecoration(color: context.palette.highlight, borderRadius: BorderRadius.circular(6))
            : null,
        child: Row(
          children: [
            SizedBox(width: 48, child: Text('${entry.rank}', style: hand(22, color: context.palette.pencil))),
            Expanded(
              child: Text(mine ? '${entry.name} (you)' : entry.name,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: hand(22, color: ink)),
            ),
            SizedBox(
                width: 72,
                child: Text(pointsText(entry.points), textAlign: TextAlign.right, style: hand(22, color: ink))),
            SizedBox(
                width: 56, child: Text('${entry.wins}', textAlign: TextAlign.right, style: hand(22, color: context.palette.pencil))),
          ],
        ),
      ),
    );
  }
}
