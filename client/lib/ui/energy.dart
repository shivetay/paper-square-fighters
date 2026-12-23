// Energia w interfejsie (ADR 0017): znacznik przy awatarze i kartka ze stanem.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../net/energy.dart';
import 'materials.dart';
import 'notebook.dart';
import 'palette.dart';

/// Znacznik „⚡25/25 +” w pasku menu. [energy] null = brak połączenia.
class EnergyBadge extends StatelessWidget {
  const EnergyBadge({super.key, required this.energy, required this.onTap});

  final Energy? energy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = energy;
    final color = e != null && e.empty ? context.palette.inkB : context.palette.inkA;
    return Semantics(
      button: true,
      label: e == null ? 'Energy: unknown. Open energy' : 'Energy: ${e.value} of ${e.max}. Open energy',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkIcon(Icons.bolt, color: color, size: 20),
              Text('${e?.value ?? '—'}/${e?.max ?? energyMax}', style: hand(20, color: color)),
              const SizedBox(width: 3),
              InkIcon(Icons.add_circle_outline, color: context.palette.inkB, size: 16),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kartka z energią: stan i czas do następnej.
Future<void> showEnergyPage(BuildContext context, EnergySource source) => showPanel<void>(
      context,
      content: _EnergyNote(source: source),
      buttons: [
        Builder(
          builder: (context) => InkButton(label: 'OK', width: 120, seed: 19, onPressed: () => Navigator.pop(context)),
        ),
      ],
    );

class _EnergyNote extends StatefulWidget {
  const _EnergyNote({required this.source});

  final EnergySource source;

  @override
  State<_EnergyNote> createState() => _EnergyNoteState();
}

class _EnergyNoteState extends State<_EnergyNote> {
  Energy? _energy;
  String _status = 'Checking…';
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    _timer?.cancel();
    Energy? energy;
    var failed = false;
    try {
      energy = await widget.source.load();
    } catch (e) {
      if (kDebugMode) debugPrint('Nakama: $e');
      failed = true;
    }
    if (!mounted) return;
    _energy = energy;
    if (energy == null) {
      setState(() => _status = failed ? 'No connection. Try again in a moment.' : 'No match limit right now.');
      return;
    }
    if (energy.nextAt != null) _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _tick();
  }

  void _tick() {
    final left = _energy?.leftAt(DateTime.now());
    if (left == Duration.zero) {
      _load(); // energia wróciła: stan zna serwer
      return;
    }
    setState(() => _status = left == null ? 'Full' : 'Next in ${energyClock(left)}');
  }

  @override
  Widget build(BuildContext context) {
    final e = _energy;
    final empty = e != null && e.empty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(empty ? 'Out of energy' : 'Energy', style: bigHand(context.palette, 30, color: context.palette.inkB)),
        const SizedBox(height: 8),
        // Przy dużym tekście stan zmniejsza się, zamiast wychodzić poza kartkę.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkIcon(Icons.bolt, color: empty ? context.palette.inkB : context.palette.inkA, size: 34),
              Text('${e?.value ?? '—'}/${e?.max ?? energyMax}', style: hand(38, color: empty ? context.palette.inkB : context.palette.inkA)),
            ],
          ),
        ),
        Text(_status, style: hand(22, color: context.palette.inkA)),
        const SizedBox(height: 10),
        Text('A quick match with a player costs 1. Bots, groups and tournaments are free.', style: hand(19, color: context.palette.pencil)),
      ],
    );
  }
}
