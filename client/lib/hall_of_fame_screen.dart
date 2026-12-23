// Hall of Fame (ADR 0024): numer 1 każdego zakończonego roku, osobno dla trybów. Listę układa serwer.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'net/nakama_service.dart' show GameMode;
import 'net/ranking.dart';
import 'ui/holo_card.dart';
import 'ui/mode_choice.dart';
import 'ui/materials.dart';
import 'ui/notebook.dart';
import 'ui/palette.dart';

class HallOfFameScreen extends StatefulWidget {
  const HallOfFameScreen({super.key, required this.source, this.mode = GameMode.moment});

  final RankingSource source;

  /// Zakładka na starcie: tryb wybrany w rankingu.
  final GameMode mode;

  @override
  State<HallOfFameScreen> createState() => _HallOfFameScreenState();
}

class _HallOfFameScreenState extends State<HallOfFameScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _shine = AnimationController(vsync: this, duration: holoCycle);
  late GameMode _mode = widget.mode;
  Map<GameMode, List<Champion>>? _hall;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _shine.stop();
    } else if (!_shine.isAnimating) {
      _shine.repeat();
    }
  }

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final hall = await widget.source.hallOfFame();
      if (mounted) setState(() => _hall = hall);
    } catch (e) {
      // Graczowi bez adresu serwera i treści wyjątku; szczegóły tylko w konsoli buildu debug.
      if (kDebugMode) debugPrint('Nakama: $e');
      if (!mounted) return;
      await showNote(context,
          title: 'No connection', message: 'Could not load the Hall of Fame. Try again in a moment.');
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text('Hall of Fame', style: bigHand(context.palette, 34, color: context.palette.inkA)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ModeChoice(value: _mode, onChanged: (mode) => setState(() => _mode = mode)),
                Expanded(child: _body()),
              ],
            ),
          ),
        ),
      );

  Widget _body() {
    final hall = _hall;
    if (hall == null) return Center(child: Text('Loading…', style: hand(22, color: context.palette.pencil)));
    final champions = hall[_mode] ?? const <Champion>[];
    final animate = !MediaQuery.disableAnimationsOf(context);
    return ListView.builder(
      key: ValueKey(_mode), // każda zakładka zaczyna od góry
      padding: const EdgeInsets.fromLTRB(marginX + 12, 8, 16, 24),
      itemCount: champions.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
                champions.isEmpty
                    ? 'No champions yet. The first one gets the cup on January 1.'
                    : 'Number 1 of each year',
                style: hand(20, color: context.palette.pencil)),
          );
        }
        final champion = champions[i - 1];
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Semantics(
            label: '${champion.mine ? 'You, ' : ''}${champion.nick}, champion of ${champion.year}',
            excludeSemantics: true,
            child: HoloCard(
              animation: _shine,
              index: i - 1,
              strong: champion.mine,
              animate: animate,
              child: Row(
                children: [
                  const TrophyIcon(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(champion.mine ? '${champion.nick} (you)' : champion.nick,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: hand(25, color: holoInk)),
                  ),
                  const SizedBox(width: 8),
                  Text('${champion.year}', style: hand(27, color: holoInk)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
