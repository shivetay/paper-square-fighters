// Paper Square Fighters: menu, trening offline i mecz online przez Nakamę.

import 'package:flutter/material.dart';

import 'menu_screen.dart';
import 'ui/painters.dart';

void main() => runApp(const PaperSquareFightersApp());

class PaperSquareFightersApp extends StatelessWidget {
  const PaperSquareFightersApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Paper Square Fighters',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: inkA, scaffoldBackgroundColor: paper),
        home: const MenuScreen(),
      );
}
