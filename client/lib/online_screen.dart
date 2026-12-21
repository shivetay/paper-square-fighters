// Mecz online: serwer (Nakama) liczy wszystko, klient pokazuje stan i wysyła tylko tapy.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'game/board.dart';
import 'game/moment.dart' show Grade, gradeLabel;
import 'net/nakama_service.dart';
import 'ui/notebook.dart';
import 'ui/painters.dart';

/// Szybki mecz: kolejka, a bez przeciwnika mecz z botem na serwerze.
class OnlineScreen extends StatefulWidget {
  const OnlineScreen({super.key, required this.host});

  final String host;

  @override
  State<OnlineScreen> createState() => _OnlineScreenState();
}

class _Moment {
  _Moment(this.id, this.startAt, this.perfectAt, this.power);

  final int id;
  final int startAt; // czas serwera, ms
  final int perfectAt;
  final int power;
}

class _OnlineScreenState extends State<OnlineScreen> with SingleTickerProviderStateMixin {
  late final NakamaService net = NakamaService(widget.host);
  late final Ticker _ticker = createTicker((_) => setState(() {}));
  StreamSubscription<MatchMessage>? _sub;

  final board = Board();
  String status = 'Łączę z serwerem...';
  String phase = 'lobby';
  int phaseEndsAt = 0; // czas serwera końca odliczania lub walki
  int me = playerA;
  bool vsBot = false;
  _Moment? moment;
  bool tapped = false;
  List<int> scores = [1, 1];
  String? lastResult;
  Color lastResultColor = inkA;
  String? endText;

  @override
  void initState() {
    super.initState();
    _ticker.start();
    _start();
  }

  Future<void> _start() async {
    try {
      await net.connect();
      _sub = net.messages.listen(_onMessage);
      setState(() => status = 'Szukam przeciwnika (10 s, potem bot)...');
      await net.findMatch();
      if (mounted && phase == 'lobby') setState(() => status = 'Czekam na start...');
    } catch (e) {
      // Graczowi bez adresu serwera i treści wyjątku; szczegóły tylko w konsoli buildu debug.
      if (kDebugMode) debugPrint('Nakama: $e');
      if (!mounted) return;
      setState(() => status = '');
      await showTornNote(context, title: 'Brak połączenia', message: 'Nie udało się połączyć z serwerem. Spróbuj za chwilę.');
      if (mounted) Navigator.pop(context); // bez serwera nie ma meczu: wracamy do menu
    }
  }

  void _onMessage(MatchMessage m) {
    final b = m.body;
    setState(() {
      switch (m.op) {
        case Op.phase:
          phase = b['phase'] as String;
          phaseEndsAt = net.serverNow + ((b['seconds'] as num?) ?? 0).toInt() * 1000;
          final sides = (b['sides'] as Map?)?.cast<String, dynamic>() ?? {};
          if (sides.containsKey(net.userId)) me = (sides[net.userId] as num).toInt();
          vsBot = sides.containsKey('bot');
          status = '';
        case Op.stateDelta:
          for (final c in (b['changes'] as List).cast<List<dynamic>>()) {
            board.setCell((c[0] as num).toInt(), (c[1] as num).toInt(), (c[2] as num).toInt());
          }
          scores = (b['scores'] as List).map((e) => (e as num).toInt()).toList();
        case Op.moment:
          moment = _Moment((b['id'] as num).toInt(), (b['startAt'] as num).toInt(), (b['perfectAt'] as num).toInt(),
              (b['power'] as num?)?.toInt() ?? 1);
          tapped = false;
        case Op.momentResult:
          _showMomentResult(b);
          moment = null;
        case Op.result:
          final winner = b['winner'] as String?;
          final reason = b['reason'] as String;
          final how = {'ko': 'przez nokaut', 'cells': 'na kratki', 'final': 'w Finale', 'forfeit': 'walkowerem'}[reason] ?? '';
          endText = winner == null ? 'Remis' : winner == net.userId ? 'Wygrywasz $how!' : 'Przegrywasz $how';
          phase = 'end';
          moment = null;
      }
    });
  }

  void _showMomentResult(Map<String, dynamic> b) {
    final mine = me == playerA ? 'A' : 'B';
    final theirs = me == playerA ? 'B' : 'A';
    String fmt(String side) {
      final g = Grade.values.byName(b['grades'][side] as String);
      final off = b['offsets'][side];
      return off == null ? 'brak tapu' : '${gradeLabel[g]} (${(off as num).round()} ms)';
    }

    final winner = (b['winner'] as num).toInt();
    final cells = (b['cells'] as num).toInt();
    final who = vsBot ? 'Bot' : 'Rywal';
    final head = winner == 0 ? 'Nikt nic nie zyskuje' : winner == me ? 'Ty +$cells' : '$who +$cells';
    lastResult = '$head\nTy: ${fmt(mine)}. $who: ${fmt(theirs)}';
    lastResultColor = winner == 0 ? Colors.black87 : winner == me ? inkA : inkB;
  }

  void _onTap() {
    final m = moment;
    if (m == null || tapped || phase == 'end') return;
    tapped = true;
    HapticFeedback.lightImpact();
    net.tap(m.id, DateTime.now().millisecondsSinceEpoch);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _sub?.cancel();
    net.leave().whenComplete(net.close).ignore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = net.serverNow;
    final m = moment;
    final double? ring = m == null || tapped
        ? null
        : now < m.startAt
            ? 0.0
            : ((now - m.startAt) / (m.perfectAt - m.startAt)).clamp(0.0, 1.3).toDouble();
    final secs = ((phaseEndsAt - now) / 1000).ceil().clamp(0, 99);
    final label = switch (phase) {
      'countdown' => '$secs',
      'fight' => '0:${secs.toString().padLeft(2, '0')}',
      'final' => 'FINAŁ',
      'end' => 'KONIEC',
      _ => '',
    };
    final mine = scores[me == playerA ? 0 : 1];
    final theirs = scores[me == playerA ? 1 : 0];
    return Scaffold(
      backgroundColor: paper,
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Ty $mine', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: inkA)),
                      Text(label, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                      Text('$theirs ${vsBot ? 'Bot' : 'Rywal'}',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: inkB)),
                    ],
                  ),
                ),
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: board.w / board.h,
                      child: Opacity(
                        opacity: m != null && now >= m.startAt ? 0.6 : 1, // plansza przygasa w trakcie Momentu
                        child: CustomPaint(painter: BoardPainter(board, me: me)),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 170,
                  child: Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 16),
                          child: Text(endText ?? (status.isNotEmpty ? status : lastResult ?? ''),
                              style: TextStyle(
                                  fontSize: endText != null ? 26 : 17,
                                  fontWeight: FontWeight.bold,
                                  color: endText != null ? Colors.black87 : lastResultColor)),
                        ),
                      ),
                      if (phase == 'end')
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Menu')),
                        )
                      else
                        // Listener zamiast GestureDetector: tap liczy się w chwili dotknięcia, bez czekania na gest.
                        Listener(
                          onPointerDown: (_) => _onTap(),
                          child: SizedBox(
                            width: 170,
                            height: 170,
                            child: CustomPaint(
                              painter: MomentRingPainter(progress: ring, power: m?.power ?? 1, faint: m != null && now < m.startAt),
                              child: Center(
                                child: Container(
                                  width: 90,
                                  height: 90,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: m != null && !tapped ? inkA : const Color(0xFF8FA3CF),
                                    border: Border.all(color: Colors.black87, width: 2),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text((m?.power ?? 1) > 1 ? 'TAP ×2' : 'TAP',
                                      style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
