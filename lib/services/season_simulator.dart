import 'dart:math' as math;

import '../models/parcel_profile.dart';
import 'irrigation_service.dart';

enum ClimateScenario {
  normal('Normal sezon', 0.08, 8.0, 0.0, 55.0, 0.0),
  dry('Kurak sezon', 0.02, 5.0, 1.0, 42.0, 3.0),
  rainy('Yağışlı sezon', 0.22, 11.0, -1.0, 68.0, -2.0);

  const ClimateScenario(
    this.label,
    this.rainProb,
    this.meanRainMm,
    this.et0Offset,
    this.meanHumidity,
    this.tempOffset,
  );

  final String label;
  final double rainProb;
  final double meanRainMm;
  final double et0Offset;
  final double meanHumidity;
  final double tempOffset;
}

class SeasonDayPoint {
  const SeasonDayPoint({
    required this.day,
    required this.mlMoisturePct,
    required this.baselineMoisturePct,
    required this.mlIrrigationMm,
    required this.baselineIrrigationMm,
    required this.rainMm,
  });

  final int day;
  final double mlMoisturePct;
  final double baselineMoisturePct;
  final double mlIrrigationMm;
  final double baselineIrrigationMm;
  final double rainMm;
}

class SeasonSimulationResult {
  const SeasonSimulationResult({
    required this.scenario,
    required this.days,
    required this.fcPercent,
    required this.wpPercent,
    required this.stressThresholdPercent,
    required this.baselineWaterMm,
    required this.mlWaterMm,
    required this.baselineDrainageMm,
    required this.mlDrainageMm,
    required this.baselineStressDays,
    required this.mlStressDays,
    required this.baselineEvents,
    required this.mlEvents,
    required this.areaM2,
    required this.flowM3PerHour,
  });

  final ClimateScenario scenario;
  final List<SeasonDayPoint> days;
  final double fcPercent;
  final double wpPercent;
  final double stressThresholdPercent;

  final double baselineWaterMm;
  final double mlWaterMm;
  final double baselineDrainageMm;
  final double mlDrainageMm;
  final int baselineStressDays;
  final int mlStressDays;
  final int baselineEvents;
  final int mlEvents;
  final double areaM2;
  final double flowM3PerHour;

  /// 1 mm × 1 m² = 1 Litre = 0.001 m³ (ton)
  double get baselineWaterM3 => baselineWaterMm * areaM2 / 1000.0;
  double get mlWaterM3 => mlWaterMm * areaM2 / 1000.0;
  double get savedWaterM3 => math.max(0.0, baselineWaterM3 - mlWaterM3);

  double get waterSavedPercent => baselineWaterMm > 0
      ? ((baselineWaterMm - mlWaterMm) / baselineWaterMm * 100.0)
      : 0.0;

  double get baselineDrainageM3 => baselineDrainageMm * areaM2 / 1000.0;
  double get mlDrainageM3 => mlDrainageMm * areaM2 / 1000.0;
  double get preventedDrainageM3 =>
      math.max(0.0, baselineDrainageM3 - mlDrainageM3);

  double get baselinePumpHours =>
      flowM3PerHour > 0 ? baselineWaterM3 / flowM3PerHour : 0.0;
  double get mlPumpHours =>
      flowM3PerHour > 0 ? mlWaterM3 / flowM3PerHour : 0.0;
  double get savedPumpHours =>
      math.max(0.0, baselinePumpHours - mlPumpHours);

  double get mlEfficiencyPercent => mlWaterMm > 0
      ? ((mlWaterMm - mlDrainageMm).clamp(0.0, mlWaterMm) / mlWaterMm * 100.0)
      : 100.0;

  double get baselineEfficiencyPercent => baselineWaterMm > 0
      ? ((baselineWaterMm - baselineDrainageMm).clamp(0.0, baselineWaterMm) /
          baselineWaterMm *
          100.0)
      : 100.0;
}

/// Çiftçinin kayıtlı parselini ve MEVCUT sulama sistemini (Damla/Yağmurlama/Salma)
/// 90 gün boyunca hem "Eski Usul (Sabit Takvim / Göz Kararı Sulama)" hem de
/// "Akıllı Sulama (MLP + Kök Kapasite Koruması)" ile simüle eder.
class SeasonSimulator {
  static double _round1(double v) => (v * 10).round() / 10.0;

  static double _normal(math.Random rng, double mean, double std) {
    final u1 = math.max(1e-7, rng.nextDouble());
    final u2 = rng.nextDouble();
    final z = math.sqrt(-2.0 * math.log(u1)) * math.cos(2.0 * math.pi * u2);
    return mean + z * std;
  }

  static double _exp(math.Random rng, double scale) {
    final u = math.max(1e-7, rng.nextDouble());
    return -scale * math.log(u);
  }

  static SeasonSimulationResult simulate(
    ParcelProfile parcel, {
    ClimateScenario scenario = ClimateScenario.normal,
  }) {
    const totalDays = 90;
    final soil = TrainedMlIrrigationService.soilPhysicsFor(
      parcel.soilTexture,
      parcel.gravel,
    );
    final (kcTuple, pFrac) =
        TrainedMlIrrigationService.cropParametersFor(parcel.crop);

    final fc = soil.fcPercent / 100.0;
    final wp = soil.wpPercent / 100.0;
    final rootMm = parcel.rootDepthCm * 10.0;
    final taw = math.max(18.0, (fc - wp) * rootMm);
    final stressFloorPct =
        _round1((wp + (1.0 - pFrac) * (fc - wp)) * 100.0);

    // Mevcut sulama sisteminin uygulama çarpanı (her iki yöntemde de aynı boru/vana!)
    final sysLossFactor = switch (parcel.systemType) {
      SystemType.floodSurface => 1.25,
      SystemType.sprinkler => 1.10,
      _ => 1.02,
    };

    // Eski usulde çiftçi sensör ve yağış tahmini olmadan sabit aralıkla (her 5 günde bir)
    // ve göz kararı bol su (yaklaşık 32 mm net) verir; yağmuru veya kök kapasitesini bilmez.
    const baselineIntervalDays = 5;
    const baselineHabitNetMm = 32.0;

    final seed = 42 +
        scenario.index * 17 +
        parcel.crop.index * 5 +
        parcel.soilTexture.index * 3;
    final rng = math.Random(seed);

    final temps = List<double>.filled(totalDays, 0);
    final et0s = List<double>.filled(totalDays, 0);
    final rains = List<double>.filled(totalDays, 0);
    final hums = List<double>.filled(totalDays, 0);
    final forecasts = List<double>.filled(totalDays, 0);

    for (var g = 0; g < totalDays; g++) {
      final wave = math.sin(2 * math.pi * g / totalDays);
      temps[g] = _round1(
        26.0 + 4.0 * wave + scenario.tempOffset + _normal(rng, 0, 1.4),
      );
      et0s[g] = ((5.5 + 1.0 * wave + scenario.et0Offset + _normal(rng, 0, 0.45))
                  .clamp(1.5, 9.0) *
              100)
          .round() /
          100.0;
      rains[g] = rng.nextDouble() < scenario.rainProb
          ? _round1(_exp(rng, scenario.meanRainMm))
          : 0.0;
      hums[g] = _round1(
        (scenario.meanHumidity +
                _normal(rng, 0, 5.5) +
                (rains[g] > 0 ? 14.0 : 0.0))
            .clamp(18.0, 96.0),
      );
    }

    for (var g = 0; g < totalDays; g++) {
      final nextRain = g + 1 < totalDays ? rains[g + 1] : 0.0;
      if (nextRain > 0) {
        forecasts[g] = _round1(nextRain * (0.65 + rng.nextDouble() * 0.70));
      } else if (rng.nextDouble() < 0.05) {
        forecasts[g] = _round1(2.0 + rng.nextDouble() * 5.5);
      }
    }

    var sBase = taw * 0.85;
    var sMl = taw * 0.85;
    var d60Ml = 0.0;
    var daysSinceBaseIrr = 3;

    var baseWater = 0.0;
    var mlWater = 0.0;
    var baseDrain = 0.0;
    var mlDrain = 0.0;
    var baseStress = 0;
    var mlStress = 0;
    var baseEvents = 0;
    var mlEvents = 0;

    final points = <SeasonDayPoint>[];
    final cal = parcel.learningState.retentionCalibrationFactor.clamp(0.85, 1.10);

    for (var g = 0; g < totalDays; g++) {
      final kc = TrainedMlIrrigationService.kcForDay(kcTuple, g + 1);
      final etc = et0s[g] * kc;

      // --- 1. Eski Usul (Sensörsüz sabit takvim + bol su alışkanlığı) ---
      final morningBasePct = _round1((wp + sBase / rootMm) * 100.0);
      final defBase = taw - sBase;
      final ksBase = defBase <= pFrac * taw
          ? 1.0
          : math.max(0.0, (taw - defBase) / ((1.0 - pFrac) * taw));
      if (ksBase < 0.99) baseStress++;
      final etaBase = etc * ksBase;

      daysSinceBaseIrr++;
      // Çok şiddetli yağmur yağmadıysa sabit 5. günde alışkanlıkla sular
      final shouldBaseIrr =
          daysSinceBaseIrr >= baselineIntervalDays && rains[g] < 12.0;
      final applyBaseNet = shouldBaseIrr ? baselineHabitNetMm : 0.0;
      if (shouldBaseIrr) daysSinceBaseIrr = 0;

      final applyBaseGross = applyBaseNet * sysLossFactor;
      final sBaseNext = sBase + rains[g] + applyBaseNet - etaBase;
      final drainBase = math.max(0.0, sBaseNext - taw);
      final irrDrainBase =
          math.min(drainBase, applyBaseNet) + (applyBaseGross - applyBaseNet);
      sBase = sBaseNext.clamp(0.0, taw);

      if (applyBaseGross > 0) {
        baseWater += applyBaseGross;
        baseDrain += irrDrainBase;
        baseEvents++;
      }

      // --- 2. Mevcut Sistem + Akıllı Sulama (Hibrit LightGBM + Güvenlik Katmanı) ---
      final defMl = taw - sMl;
      final ksMl = defMl <= pFrac * taw
          ? 1.0
          : math.max(0.0, (taw - defMl) / ((1.0 - pFrac) * taw));
      if (ksMl < 0.99) mlStress++;
      final etaMl = etc * ksMl;
      final thetaMl = wp + sMl / rootMm;
      // Grafikte o günün sabahki (sulama kararı verildiği andaki) nemi gösterilir;
      // böylece "Sula" noktası tepede değil, nemin düştüğü alt noktada yer alır ve
      // verilen suyun etkisi ertesi günün nem yükselişinde net biçimde görülür.
      final morningMlPct = _round1(thetaMl * 100.0);

      final n15Ml = _round1(
        ((thetaMl - 0.02 + _normal(rng, 0, 0.003)).clamp(0.02, 0.58)) * 100,
      );
      final n30Ml = _round1(
        ((thetaMl + _normal(rng, 0, 0.003)).clamp(0.02, 0.58)) * 100,
      );
      final n60Ml = _round1(
        ((thetaMl + 0.03 + d60Ml + _normal(rng, 0, 0.003)).clamp(0.02, 0.58)) *
            100,
      );

      final rainFcTmrw = forecasts[g];

      final cleaned = TrainedMlIrrigationService.detectAndCleanMoisture(
        nem15: n15Ml,
        nem30: n30Ml,
        nem60: n60Ml,
        fcPercent: soil.fcPercent,
        wpPercent: soil.wpPercent,
      );
      final span = math.max(1.0, soil.fcPercent - soil.wpPercent);
      final relAw = ((cleaned.$1 - soil.wpPercent) / span).clamp(0.0, 1.25);
      final stresMarji = (relAw - (1.0 - pFrac)) * taw;

      final recNetMm = TrainedMlIrrigationService.runLightGbmOnline(
        day: g + 1,
        kcVal: kc,
        pFrac: pFrac,
        rootDepthCm: parcel.rootDepthCm,
        soil: soil,
        nem15: n15Ml,
        nem30Repaired: cleaned.$3,
        nem60: n60Ml,
        temperatureC: temps[g],
        humidityPercent: hums[g],
        et0Mm: et0s[g],
        rainForecast24hMm: rainFcTmrw,
      );

      final needsProtectiveIrr = (defMl + etc) >= (pFrac * taw * 0.90);
      final rainComing = rainFcTmrw >= 6.0 && stresMarji > 2.5;

      double applyMlNet = 0.0;
      if (!rainComing && (recNetMm >= 3.0 || needsProtectiveIrr)) {
        final safeMaxMm = math.max(
          0.0,
          (defMl + etc * 0.75) - math.min(10.0, rainFcTmrw * 0.65),
        );
        final rawTarget = recNetMm >= 3.0
            ? math.max(recNetMm * cal, defMl * 0.85)
            : safeMaxMm;
        final bounded = math.min(rawTarget, safeMaxMm);
        if (bounded >= 3.0) {
          applyMlNet = (bounded * 2).round() / 2.0;
        }
      }

      final applyMlGross = applyMlNet * sysLossFactor;
      final sMlNext = sMl + rains[g] + applyMlNet - etaMl;
      final drainMl = math.max(0.0, sMlNext - taw);
      final irrDrainMl =
          math.min(drainMl, applyMlNet) + (applyMlGross - applyMlNet) * 0.35;
      sMl = sMlNext.clamp(0.0, taw);
      d60Ml = math.min(0.08, d60Ml * 0.5 + drainMl * 0.004);

      if (applyMlGross > 0) {
        mlWater += applyMlGross;
        mlDrain += irrDrainMl;
        mlEvents++;
      }

      points.add(
        SeasonDayPoint(
          day: g + 1,
          mlMoisturePct: morningMlPct,
          baselineMoisturePct: morningBasePct,
          mlIrrigationMm: _round1(applyMlGross),
          baselineIrrigationMm: _round1(applyBaseGross),
          rainMm: rains[g],
        ),
      );
    }

    return SeasonSimulationResult(
      scenario: scenario,
      days: points,
      fcPercent: soil.fcPercent,
      wpPercent: soil.wpPercent,
      stressThresholdPercent: stressFloorPct,
      baselineWaterMm: _round1(baseWater),
      mlWaterMm: _round1(mlWater),
      baselineDrainageMm: _round1(baseDrain),
      mlDrainageMm: _round1(mlDrain),
      baselineStressDays: baseStress,
      mlStressDays: mlStress,
      baselineEvents: baseEvents,
      mlEvents: mlEvents,
      areaM2: parcel.areaM2,
      flowM3PerHour: parcel.flowM3PerHour,
    );
  }
}
