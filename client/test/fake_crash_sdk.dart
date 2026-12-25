// Atrapa SDK raportów awarii.

import 'dart:async';

import 'package:paper_square_fighters/crash/crash_reports.dart';

/// Zapisuje wywołania. [enabled] i [unsent] to stan, który SDK trzyma na telefonie.
class FakeCrashSdk implements CrashSdk {
  final calls = <String>[];
  bool initFails = false;
  bool recordFails = false;
  Completer<void>? starting;
  bool unsent = false;

  @override
  bool enabled = false;

  @override
  Future<void> init() async {
    calls.add('init');
    await starting?.future;
    if (initFails) throw StateError('no Firebase');
  }

  @override
  Future<void> setEnabled(bool on) async {
    calls.add('enabled $on');
    enabled = on;
  }

  @override
  Future<bool> hasUnsent() async => unsent;

  @override
  Future<void> deleteUnsent() async {
    calls.add('delete');
    unsent = false;
  }

  @override
  Future<void> setKey(String key, String value) async => calls.add('$key=$value');

  @override
  Future<void> record(String error, StackTrace? stack) async {
    calls.add('record $error');
    if (recordFails) throw StateError('record');
  }
}
