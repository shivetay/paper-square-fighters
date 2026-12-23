// Drabinka turnieju jak w sporcie (ADR 0015): rundy w kolumnach, linie prowadzą zwycięzcę do kolejnego meczu,
// a przyszłe mecze są pustymi polami. Szeroka drabinka przewija się w bok, do bieżącej rundy sama.

import 'dart:math';

import 'package:flutter/material.dart';

import '../net/tournament.dart';
import 'materials.dart';
import 'notebook.dart';
import 'palette.dart';

/// Pole drabinki: para albo miejsce na przyszły mecz ([pair] == null).
class _Slot {
  _Slot(this.pair, this.center, this.feeders);

  final TournamentPair? pair;
  final double center; // środek pola w pionie, w jednostkach wysokości pola
  final List<_Slot> feeders; // pola poprzedniej rundy, z których przychodzą gracze

  /// Gracze pola; w przyszłym meczu ci, którzy już awansowali (np. wolny los).
  (String?, String?) get players {
    final p = pair;
    if (p != null) return (p.a, p.b);
    return (feeders.first.pair?.winner, feeders.length > 1 ? feeders.last.pair?.winner : null);
  }

  bool get bye => pair != null && pair!.b == null;
}

/// Układ rund. Wolny los z pierwszej rundy zajmuje pół miejsca i nie jest rysowany: gracz pojawia się od razu w drugiej.
List<List<_Slot>> _layout(List<List<TournamentPair>> rounds) {
  final columns = <List<_Slot>>[];
  var top = 0.0;
  columns.add([
    for (final p in rounds.first)
      () {
        final height = p.b == null ? 0.5 : 1.0;
        top += height;
        return _Slot(p, top - height / 2, const []);
      }(),
  ]);
  while (columns.length < rounds.length || columns.last.length > 1) {
    final before = columns.last;
    final pairs = columns.length < rounds.length
        ? rounds[columns.length]
        : List<TournamentPair?>.filled((before.length + 1) ~/ 2, null);
    final column = <_Slot>[];
    for (final (i, p) in pairs.indexed) {
      // Rozegrane rundy łączy zwycięzca, bo para bez zwycięzcy przesuwa kolejne; przyszłe łączy kolejność.
      final feeders = p == null
          ? before.sublist(2 * i, min(2 * i + 2, before.length))
          : [for (final s in before) if (s.pair?.winner case final id? when p.has(id)) s];
      var center = feeders.isEmpty ? 0.5 : feeders.map((s) => s.center).reduce((a, b) => a + b) / feeders.length;
      if (column.isNotEmpty) center = max(center, column.last.center + 1);
      column.add(_Slot(p, max(center, 0.5), feeders));
    }
    columns.add(column);
  }
  return columns;
}

String _roundTitle(int pairs) =>
    switch (pairs) { 1 => 'Final', 2 => 'Semifinals', <= 4 => 'Quarterfinals', _ => 'First round' };

class BracketView extends StatefulWidget {
  const BracketView({super.key, required this.tournament, required this.nick, required this.me});

  final Tournament tournament;
  final String Function(String userId) nick;
  final String? me;

  @override
  State<BracketView> createState() => _BracketViewState();
}

class _BracketViewState extends State<BracketView> {
  final _scroll = ScrollController();
  double _step = 0; // szerokość kolumny z odstępem

  @override
  void initState() {
    super.initState();
    _showCurrentRound(animate: false);
  }

  @override
  void didUpdateWidget(BracketView old) {
    super.didUpdateWidget(old);
    if (old.tournament.rounds.length != widget.tournament.rounds.length) _showCurrentRound(animate: true);
  }

  /// Poprzednia runda zostaje na lewym brzegu, żeby było widać, skąd przyszli gracze.
  void _showCurrentRound({required bool animate}) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        final view = _scroll.position;
        // Gdy obok siebie nie mieszczą się dwie kolumny, ważniejsza jest bieżąca.
        final before = view.viewportDimension >= _step * 1.8 ? 2 : 1;
        final to = min(view.maxScrollExtent, max(0, widget.tournament.rounds.length - before) * _step);
        if (animate) {
          _scroll.animateTo(to, duration: const Duration(milliseconds: 400), curve: Curves.easeOut);
        } else {
          _scroll.jumpTo(to);
        }
      });

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tournament;
    final columns = _layout(t.rounds);
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final row = 30 * scale; // jeden gracz
    final width = 136 * scale;
    final gap = 26.0;
    final unit = row * 2 + 16; // para z odstępem
    final head = 30 * scale;
    _step = width + gap;
    final height = head + unit * columns.expand((c) => c).map((s) => s.center + 0.5).reduce(max);
    final all = t.rounds.expand((r) => r);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: columns.length * _step - gap,
            height: height,
            child: CustomPaint(
              painter: _LinesPainter(columns, color: context.palette.pencil, unit: unit, head: head, width: width, gap: gap),
              child: Stack(
                children: [
                  for (final (i, column) in columns.indexed) ...[
                    Positioned(
                      left: i * _step,
                      top: 0,
                      width: width,
                      height: head,
                      child: Semantics(
                        header: true,
                        child: Text(_roundTitle(column.length),
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: hand(20, color: context.palette.inkA)),
                      ),
                    ),
                    for (final s in column)
                      if (i > 0 || !s.bye)
                        Positioned(
                          left: i * _step,
                          top: head + s.center * unit - row,
                          width: width,
                          height: row * 2,
                          child: _PairBox(pair: s.pair, players: s.players, nick: widget.nick, me: widget.me),
                        ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (all.any((p) => p.end == PairEnd.noShow))
          Text('w/o: the opponent did not come', style: hand(16, color: context.palette.pencil)),
        if (all.any((p) => p.end == PairEnd.lots))
          Text('lot: two draws, decided by lot', style: hand(16, color: context.palette.pencil)),
      ],
    );
  }
}

/// Linie od pary do meczu, w którym gra jej zwycięzca.
class _LinesPainter extends CustomPainter {
  _LinesPainter(this.columns,
      {required this.color, required this.unit, required this.head, required this.width, required this.gap});

  final List<List<_Slot>> columns;
  final Color color;
  final double unit;
  final double head;
  final double width;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i < columns.length; i++) {
      final right = i * (width + gap);
      final left = right - gap;
      final middle = left + gap / 2;
      for (final s in columns[i]) {
        final y = head + s.center * unit;
        for (final f in s.feeders) {
          if (i == 1 && f.bye) continue; // wolny los nie jest narysowany
          final from = head + f.center * unit;
          canvas.drawPath(
              Path()
                ..moveTo(left, from)
                ..lineTo(middle, from)
                ..lineTo(middle, y)
                ..lineTo(right, y),
              pen);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_LinesPainter old) => true; // widok odświeża się co 2 s, nie co klatkę
}

/// Para: gracz nad graczem, po prawej kratki. Przegrany jest przekreślony, żeby wyniku nie pokazywał tylko kolor.
class _PairBox extends StatelessWidget {
  const _PairBox({required this.pair, required this.players, required this.nick, required this.me});

  final TournamentPair? pair; // null = mecz przyszłej rundy
  final (String?, String?) players;
  final String Function(String userId) nick;
  final String? me;

  String get _label {
    final p = pair;
    if (p == null) {
      final known = [players.$1, players.$2].nonNulls.map(nick).join(' and ');
      return known.isEmpty ? 'Match to come' : 'Match to come: $known';
    }
    final b = p.b;
    if (b == null) return '${nick(p.a)}, straight to the next round';
    final winner = p.winner;
    final score = p.score;
    final result = p.end == null ? 'playing' : (winner == null ? 'nobody came' : '${nick(winner)} won');
    return '${nick(p.a)} against ${nick(b)}, $result${score == null ? '' : ', ${score.$1} : ${score.$2}'}'
        '${p.end == PairEnd.lots ? ', decided by lot' : ''}'
        '${p.end == PairEnd.noShow && winner != null ? ', the opponent did not come' : ''}';
  }

  Widget _player(BuildContext context, String? id, int? score) {
    final p = pair;
    final won = p?.end != null && id != null && p!.winner == id;
    final out = p?.end != null && id != null && !won;
    final mark = [
      if (score != null) '$score',
      if (won && p.end == PairEnd.noShow) 'w/o',
      if (won && p.end == PairEnd.lots) 'lot',
    ].join(' ');
    final ink = out ? context.palette.pencil : (id == me ? context.palette.inkA : context.palette.text);
    return Expanded(
      child: Container(
        color: id != null && id == me ? context.palette.highlight : null,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          children: [
            Expanded(
              child: Text(id == null ? '' : nick(id),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: hand(19, color: ink).copyWith(decoration: out ? TextDecoration.lineThrough : null)),
            ),
            if (mark.isNotEmpty)
              Padding(padding: const EdgeInsets.only(left: 4), child: Text(mark, style: hand(17, color: ink))),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = pair;
    final live = p != null && p.end == null;
    return Semantics(
      label: _label,
      excludeSemantics: true,
      child: Container(
        // Mecz w toku ma grubszą ramkę w drugim kolorze; przyszły bladą.
        foregroundDecoration: BoxDecoration(
          border: Border.all(color: live ? context.palette.inkB : (p == null ? context.palette.gridLine : context.palette.inkA), width: live ? 2.4 : 1.4),
          borderRadius: BorderRadius.circular(3),
        ),
        child: CustomPaint(
          painter: FillPainter(seed: players.$1.hashCode & 0xff, palette: context.palette),
          child: Column(
            children: [
              _player(context, players.$1, p?.score?.$1),
              Container(height: 1, color: context.palette.gridLine),
              _player(context, players.$2, p?.score?.$2),
            ],
          ),
        ),
      ),
    );
  }
}
