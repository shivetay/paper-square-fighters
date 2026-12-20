// Paper Square Fighters: menu, trening offline i mecz online przez Nakamę.

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'online_screen.dart';
import 'training_screen.dart';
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

/// Adres serwera Nakamy. Można go nadpisać: flutter run --dart-define=NAKAMA_HOST=192.168.1.10
String defaultHost() {
  const fromEnv = String.fromEnvironment('NAKAMA_HOST');
  if (fromEnv.isNotEmpty) return fromEnv;
  if (kIsWeb) return Uri.base.host.isEmpty ? '127.0.0.1' : Uri.base.host;
  if (Platform.isAndroid) return '10.0.2.2'; // emulator Androida widzi komputer pod tym adresem
  return '127.0.0.1';
}

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key});

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  late final _host = TextEditingController(text: defaultHost());

  void _open(Widget screen) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    Widget button(String text, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: SizedBox(width: 240, child: FilledButton(onPressed: onTap, child: Text(text))),
        );
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Text('Paper Square Fighters', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                const SizedBox(
                  width: 300,
                  child: Text('Gdy okrąg zaciska się na przycisku, tapnij raz, dokładnie gdy go dotknie.',
                      textAlign: TextAlign.center),
                ),
                const SizedBox(height: 24),
                const Text('Online', style: TextStyle(fontWeight: FontWeight.bold)),
                button('Szybki mecz', () => _open(OnlineScreen(host: _host.text.trim()))),
                for (final (level, name) in [('easy', 'łatwy'), ('normal', 'normalny'), ('hard', 'trudny')])
                  button('Bot na serwerze: $name', () => _open(OnlineScreen(host: _host.text.trim(), botLevel: level))),
                const SizedBox(height: 16),
                const Text('Bez internetu', style: TextStyle(fontWeight: FontWeight.bold)),
                button('Trening z botem', () => _open(const TrainingScreen())),
                const SizedBox(height: 24),
                SizedBox(
                  width: 240,
                  child: TextField(controller: _host, decoration: const InputDecoration(labelText: 'Serwer Nakama')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
