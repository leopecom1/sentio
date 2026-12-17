import 'dart:io';
import 'package:health/health.dart';

/// Lectura del reloj o pulsera: Apple Health (iOS) o Health Connect (Android).
/// Solo lee sueño, variabilidad del ritmo cardíaco, ritmo en reposo y pasos.
/// Cada día se resume en una fila; el detalle por minuto nunca sale del teléfono.
class WearableService {
  WearableService._();
  static final instance = WearableService._();

  final Health _health = Health();
  bool _configured = false;

  static final List<HealthDataType> types = [
    HealthDataType.SLEEP_ASLEEP,
    HealthDataType.SLEEP_IN_BED,
    HealthDataType.HEART_RATE_VARIABILITY_SDNN,
    HealthDataType.RESTING_HEART_RATE,
    HealthDataType.STEPS,
  ];

  bool get isSupported => Platform.isIOS || Platform.isAndroid;
  String get platformName => Platform.isIOS ? 'Apple Health' : 'Health Connect';

  Future<bool> connect() async {
    if (!_configured) {
      await _health.configure();
      _configured = true;
    }
    final permissions = types.map((_) => HealthDataAccess.READ).toList();
    return _health.requestAuthorization(types, permissions: permissions);
  }

  /// Devuelve lo leído en los últimos [days] días, una entrada por día con datos.
  Future<List<WearableDay>> readLastDays(int nDays) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = today.subtract(Duration(days: nDays - 1));
    final data = await _health.getHealthDataFromTypes(types: types, startTime: start, endTime: now);

    final byDay = <DateTime, _Acc>{};
    for (final p in data) {
      final v = p.value;
      if (v is! NumericHealthValue) continue;
      final day = DateTime(p.dateFrom.year, p.dateFrom.month, p.dateFrom.day);
      final a = byDay.putIfAbsent(day, _Acc.new);
      final num value = v.numericValue;
      if (p.type == HealthDataType.SLEEP_ASLEEP) {
        a.asleepMin += _minutes(p, value);
      } else if (p.type == HealthDataType.SLEEP_IN_BED) {
        a.inBedMin += _minutes(p, value);
      } else if (p.type == HealthDataType.HEART_RATE_VARIABILITY_SDNN) {
        final hrv = value.toDouble();
        if (hrv > 0 && hrv < 500) a.hrv.add(hrv.round());
      } else if (p.type == HealthDataType.RESTING_HEART_RATE) {
        final rhr = value.toDouble();
        if (rhr > 20 && rhr < 200) a.rhr.add(rhr.round());
      } else if (p.type == HealthDataType.STEPS) {
        a.steps += value.round();
      }
    }

    final out = <WearableDay>[];
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
    for (final d in days) {
      final a = byDay[d]!;
      out.add(WearableDay(
        day: d,
        sleepMinutes: a.asleepMin > 0 ? a.asleepMin : (a.inBedMin > 0 ? a.inBedMin : null),
        hrvMs: a.hrv.isEmpty ? null : (a.hrv.reduce((x, y) => x + y) ~/ a.hrv.length),
        restingHr: a.rhr.isEmpty ? null : (a.rhr.reduce((x, y) => x + y) ~/ a.rhr.length),
        steps: a.steps > 0 ? a.steps : null,
      ));
    }
    return out;
  }

  /// Minutos de una muestra de sueño: por duración del intervalo y, si no, por su valor.
  int _minutes(HealthDataPoint p, num value) {
    final dur = p.dateTo.difference(p.dateFrom).inMinutes;
    if (dur > 0 && dur < 48 * 60) return dur;
    return value.round();
  }
}

class _Acc {
  int asleepMin = 0;
  int inBedMin = 0;
  int steps = 0;
  final List<int> hrv = [];
  final List<int> rhr = [];
}

class WearableDay {
  final DateTime day;
  final int? sleepMinutes;
  final int? hrvMs;
  final int? restingHr;
  final int? steps;
  const WearableDay({required this.day, this.sleepMinutes, this.hrvMs, this.restingHr, this.steps});
}
