// Energia (ADR 0017): stan z serwera. Klient go tylko pokazuje; opłatę za mecz pobiera serwer.

import 'account.dart';

/// Pojemność pokazywana, zanim serwer odpowie; ta sama co ENERGY_MAX w server/src/energy.ts.
const energyMax = 25;

class Energy {
  const Energy({required this.value, this.max = energyMax, this.nextAt});

  final int value;
  final int max;
  final DateTime? nextAt; // zegar telefonu; null = nic się nie odnawia

  bool get empty => value < 1;

  /// Czas do następnej energii, nie mniej niż zero.
  Duration? leftAt(DateTime now) {
    final next = nextAt;
    if (next == null) return null;
    final left = next.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// Odpowiedź `get_energy`; null = serwer nie ma limitu meczów.
  static Energy? fromJson(Map<String, dynamic> b, DateTime now) {
    if (b['enabled'] != true) return null;
    final next = (b['nextInMs'] as num).toInt();
    return Energy(
      value: (b['energy'] as num).toInt(),
      max: (b['max'] as num).toInt(),
      nextAt: next > 0 ? now.add(Duration(milliseconds: next)) : null,
    );
  }
}

/// Czas do następnej energii, np. „14:20”. Zaokrągla w górę, żeby 0:00 znaczyło „już”.
String energyClock(Duration left) {
  final s = (left.inMilliseconds / 1000).ceil();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Źródło energii: Nakama albo atrapa w testach.
abstract interface class EnergySource {
  /// null = serwer nie ma limitu meczów. Rzuca wyjątek bez połączenia.
  Future<Energy?> load();
}

class NakamaEnergy implements EnergySource {
  NakamaEnergy(this._api);

  final NakamaApi _api;

  @override
  Future<Energy?> load() async => Energy.fromJson(await _api.rpc('get_energy'), DateTime.now());
}
