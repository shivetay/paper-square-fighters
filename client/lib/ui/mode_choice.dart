// Przełącznik trybu gry: ten sam w menu, rankingu, grupie i turnieju.

import 'package:flutter/widgets.dart';

import '../net/nakama_service.dart' show GameMode;
import 'notebook.dart';

class ModeChoice extends StatelessWidget {
  const ModeChoice({super.key, required this.value, required this.onChanged});

  final GameMode value;
  final ValueChanged<GameMode> onChanged;

  @override
  Widget build(BuildContext context) => CircledChoice<GameMode>(
        options: [for (final mode in GameMode.values) (mode, mode.label)],
        value: value,
        onChanged: onChanged,
      );
}
