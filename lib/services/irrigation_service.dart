import 'dart:math' as math;

import '../models/irrigation_models.dart';
import '../models/parcel_profile.dart';
import '../models/telemetry_snapshot.dart';
import 'trained_lgbm_models.dart';

/// Karar destek katmanı arayüzü.
abstract class IrrigationService {
  Future<IrrigationResponse> optimize(IrrigationRequest request);
}

/// Toprak bünyesinin FAO-56 / veri sözlüğü uyumlu fiziksel su tutma parametreleri.
class SoilPhysics {
  const SoilPhysics({
    required this.fcPercent,
    required this.wpPercent,
    required this.sandPercent,
    required this.clayPercent,
  });

  final double fcPercent;
  final double wpPercent;
  final double sandPercent;
  final double clayPercent;

  double get siltPercent =>
      (100.0 - sandPercent - clayPercent).clamp(0.0, 100.0);
}

/// 18.360 satırlık sızıntısız FAO-56 su dengesi veri seti üzerinde eğitilmiş
/// iki ayrı hafif **LightGBM (max_depth=5, n_estimators=65)** modelini hibrit çalıştırır:
/// - **Model A (LightGBM Online):** Canlı sensör + toprak/ürün/gün + güncel hava ve 24s yağış tahmini.
/// - **Model B (LightGBM Offline):** İnternet kesikken (1-3 gün gecikmeli son hava verisi +
///   dünkü nem değişim trendi, `yagis_tahmini_24s_mm` olmadan) cihaz içinde çalışır.
class TrainedMlIrrigationService implements IrrigationService {
  @override
  Future<IrrigationResponse> optimize(IrrigationRequest request) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    return IrrigationResponse.fromJson(buildJson(request, DateTime.now()));
  }

  /// Derin sensörde sızma işareti kabul edilen minimum nem artışı (%).
  static const double deepSensorDeltaThresholdPercent = 1.5;

  static double _round1(double v) => (v * 10).round() / 10;

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  static String _fmtDuration(int minutes) {
    if (minutes < 120) return '$minutes dk';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '$h saat' : '$h saat $m dk';
  }

  /// Toprak bünyesi ve çakıl oranından tarla kapasitesi (FC) ve solma noktası (WP).
  static SoilPhysics soilPhysicsFor(SoilTexture texture, GravelLevel gravel) {
    final base = switch (texture) {
      SoilTexture.sand => const SoilPhysics(
          fcPercent: 14.0, wpPercent: 6.0, sandPercent: 88.0, clayPercent: 5.0),
      SoilTexture.loamySand => const SoilPhysics(
          fcPercent: 18.0, wpPercent: 8.0, sandPercent: 78.0, clayPercent: 8.0),
      SoilTexture.sandyLoam => const SoilPhysics(
          fcPercent: 22.0,
          wpPercent: 10.0,
          sandPercent: 60.0,
          clayPercent: 15.0),
      SoilTexture.loam => const SoilPhysics(
          fcPercent: 29.0,
          wpPercent: 14.0,
          sandPercent: 42.0,
          clayPercent: 20.0),
      SoilTexture.siltLoam => const SoilPhysics(
          fcPercent: 33.0,
          wpPercent: 16.0,
          sandPercent: 25.0,
          clayPercent: 18.0),
      SoilTexture.clayLoam => const SoilPhysics(
          fcPercent: 36.0,
          wpPercent: 20.0,
          sandPercent: 30.0,
          clayPercent: 35.0),
      SoilTexture.clay => const SoilPhysics(
          fcPercent: 40.0,
          wpPercent: 24.0,
          sandPercent: 20.0,
          clayPercent: 50.0),
    };
    final gravelFactor = switch (gravel) {
      GravelLevel.none => 1.0,
      GravelLevel.low => 0.96,
      GravelLevel.medium => 0.90,
      GravelLevel.high => 0.84,
    };
    return SoilPhysics(
      fcPercent: _round1(base.fcPercent * gravelFactor),
      wpPercent: _round1(base.wpPercent * gravelFactor),
      sandPercent: base.sandPercent,
      clayPercent: base.clayPercent,
    );
  }

  /// Ürüne göre (Kc_ini, Kc_mid, Kc_end) ve izin verilen tüketim eşiği (p).
  static ((double, double, double), double) cropParametersFor(Crop crop) =>
      switch (crop) {
        Crop.tomato => ((0.60, 1.15, 0.80), 0.40),
        Crop.pepper => ((0.60, 1.05, 0.85), 0.35),
        Crop.corn => ((0.30, 1.20, 0.60), 0.55),
        Crop.cotton => ((0.35, 1.20, 0.70), 0.60),
        Crop.wheat => ((0.40, 1.15, 0.40), 0.55),
      };

  /// 90 günlük parçalı doğrusal FAO-56 Kc eğrisi (veri_uretici.py ile birebir aynı).
  static double kcForDay((double, double, double) kc, int dayOneBased) {
    final (ini, mid, end) = kc;
    final g = (dayOneBased - 1).clamp(0, 89);
    if (g < 20) return ini;
    if (g < 45) return ini + (mid - ini) * (g - 20) / 25.0;
    if (g < 75) return mid;
    return mid + (end - mid) * (g - 75) / 15.0;
  }

  /// Hava verisinden günlük referans buharlaşma-terleme (ET0, mm/gün).
  static double estimateEt0Mm(WeatherReading w) {
    final tempTerm = math.max(0.8, (w.temperatureC - 6.0) * 0.22);
    final dryFactor = 1.0 + ((60.0 - w.humidityPercent) / 100.0) * 0.38;
    final windFactor = 1.0 + (w.windSpeedKmh / 45.0) * 0.22;
    return ((tempTerm * dryFactor * windFactor).clamp(1.5, 9.5) * 100).round() /
        100.0;
  }

  /// Hava verisi ve ürün cinsinden günlük bitki su tüketimi (ETc, mm).
  static double estimateCropEtMm(
    WeatherReading w,
    Crop crop, {
    int daySincePlanting = 45,
  }) {
    final (kcTuple, _) = cropParametersFor(crop);
    final kc = kcForDay(kcTuple, daySincePlanting);
    return _round1((estimateEt0Mm(w) * kc).clamp(1.0, 12.0));
  }

  /// Kural 3: `sensor_ariza` sütununa bakmadan `nem_30cm` bozuk/eksik değerlerini
  /// (`null`/`NaN`, `<=2.5%`, `>=58%` veya 15 cm katmanıyla >9 puan fiziksel çelişki)
  /// yakalar ve `nem_15cm` + `nem_60cm` ile fiziksel olarak onarır.
  static (double repairedNem30, bool isFault) repairSensor30cm({
    required double? nem15,
    required double? nem30,
    required double? nem60,
    required double fcPercent,
    required double wpPercent,
  }) {
    bool isFault = false;
    if (nem30 == null || nem30.isNaN) {
      isFault = true;
    } else if (nem30 <= 2.5 || nem30 >= 58.0) {
      isFault = true;
    } else if (nem15 != null &&
        !nem15.isNaN &&
        (nem30 - (nem15 + 2.0)).abs() > 9.0) {
      isFault = true;
    }

    if (!isFault && nem30 != null) {
      return ((nem30 * 100).round() / 100.0, false);
    }

    final has15 = nem15 != null && !nem15.isNaN && nem15 > 2.5 && nem15 < 58.0;
    final has60 = nem60 != null && !nem60.isNaN && nem60 > 2.5 && nem60 < 58.0;

    double repaired;
    if (has15 && has60) {
      final est15 = nem15 + 2.0;
      final est60 = math.min(fcPercent, nem60 - 3.0);
      repaired = 0.72 * est15 + 0.28 * est60;
    } else if (has15) {
      repaired = nem15 + 2.0;
    } else if (has60) {
      repaired = math.min(fcPercent, nem60 - 3.0);
    } else {
      repaired = wpPercent + 0.5 * (fcPercent - wpPercent);
    }

    final clipped = repaired.clamp(wpPercent * 0.4, fcPercent * 1.15);
    return ((clipped * 100).round() / 100.0, true);
  }

  /// Gözlenen sensör okumalarından 30 cm arızasını onarır ve kök nemini döndürür.
  static (double thetaRoot, bool sensorFaultDetected, double repairedNem30)
      detectAndCleanMoisture({
    required double? nem15,
    required double? nem30,
    required double? nem60,
    required double fcPercent,
    required double wpPercent,
  }) {
    final (n30Rep, fault30) = repairSensor30cm(
      nem15: nem15,
      nem30: nem30,
      nem60: nem60,
      fcPercent: fcPercent,
      wpPercent: wpPercent,
    );
    // 30 cm sensörü hiç kurulu değilse (nem30 == null ve yalnızca tek sensör varsa) arıza sayılmaz.
    final reportedFault = nem30 != null && fault30;
    final eff15 = (nem15 != null && nem15 > 2.5 && nem15 < 58.0)
        ? nem15
        : (n30Rep - 2.0);
    final thetaRoot = 0.45 * (eff15 + 2.0) + 0.55 * n30Rep;
    return (thetaRoot, reportedFault, n30Rep);
  }

  /// Kural 5 — Fiziksel Güvenlik Katmanı:
  /// 1) Toprak nemi yeşil ideal bölgenin üst kısmındaysa (`bandPos > 0.35`) ve
  ///    yarına kadar susuzluk sınırına inme riski yoksa sulamayı sıfırlar (`0.0 mm`).
  /// 2) Küçük sulamaları sıfırlar (`< 3.0 mm -> 0.0 mm`).
  /// 3) Tarla kapasitesini (FC) aşacak miktarı kırpar.
  /// 4) Online modda kuvvetli yağış tahmini varsa taşma boşluğu bırakır.
  static double applyPhysicalSafetyLayer(
    double rawPredMm, {
    required double nem15,
    required double nem30Repaired,
    required double fcPercent,
    required double wpPercent,
    required double rootDepthCm,
    double pFrac = 0.45,
    double? dailyEtcMm,
    double? rainForecast24hMm,
  }) {
    if (rawPredMm < lgbmMinIrrigationMm) return 0.0;

    final thetaEst = 0.45 * (nem15 + 2.0) + 0.55 * nem30Repaired;
    final rootMm = rootDepthCm * 10.0;
    final stressThetaPct =
        wpPercent + (1.0 - pFrac) * (fcPercent - wpPercent);
    final idealBandPct = math.max(0.5, fcPercent - stressThetaPct);
    final bandPos = (thetaEst - stressThetaPct) / idealBandPct;
    final stresMarjiMm = (thetaEst - stressThetaPct) / 100.0 * rootMm;
    final etcGuardMm = (dailyEtcMm ?? 5.5) * 1.08;

    if (bandPos > 0.35 && stresMarjiMm > etcGuardMm) {
      return 0.0;
    }

    var safeFcCapMm =
        math.max(0.0, (fcPercent - thetaEst) / 100.0 * rootMm - 1.5);

    if (rainForecast24hMm != null && rainForecast24hMm >= 4.0) {
      final rainHeadroom = math.min(18.0, rainForecast24hMm * 0.70);
      safeFcCapMm = math.max(0.0, safeFcCapMm - rainHeadroom);
    }

    final clipped = math.min(rawPredMm, math.min(safeFcCapMm, 35.0));
    if (clipped < lgbmMinIrrigationMm) return 0.0;
    return (clipped * 2.0).round() / 2.0;
  }

  /// Model A (LightGBM Online — 18 özellik) + Fiziksel Güvenlik Katmanı.
  static double runLightGbmOnline({
    required int day,
    required double kcVal,
    required double pFrac,
    required double rootDepthCm,
    required SoilPhysics soil,
    required double nem15,
    required double nem30Repaired,
    required double nem60,
    required double temperatureC,
    required double humidityPercent,
    required double et0Mm,
    required double rainForecast24hMm,
  }) {
    final thetaEst = 0.45 * (nem15 + 2.0) + 0.55 * nem30Repaired;
    final rootMm = rootDepthCm * 10.0;
    final acikMm = math.max(0.0, (soil.fcPercent - thetaEst) / 100.0 * rootMm);
    final stressTheta =
        soil.wpPercent + (1.0 - pFrac) * (soil.fcPercent - soil.wpPercent);
    final stresMarjiMm = (thetaEst - stressTheta) / 100.0 * rootMm;

    final features = <double>[
      day.toDouble(),
      (kcVal * 10000).round() / 10000.0,
      pFrac,
      rootDepthCm,
      soil.sandPercent,
      soil.siltPercent,
      soil.clayPercent,
      soil.fcPercent,
      soil.wpPercent,
      nem15,
      nem30Repaired,
      nem60,
      (acikMm * 1000).round() / 1000.0,
      (stresMarjiMm * 1000).round() / 1000.0,
      temperatureC,
      humidityPercent,
      et0Mm,
      rainForecast24hMm,
    ];
    final rawMm = predictLgbmOnlineRaw(features);
    return applyPhysicalSafetyLayer(
      rawMm,
      nem15: nem15,
      nem30Repaired: nem30Repaired,
      fcPercent: soil.fcPercent,
      wpPercent: soil.wpPercent,
      rootDepthCm: rootDepthCm,
      pFrac: pFrac,
      dailyEtcMm: et0Mm * kcVal,
      rainForecast24hMm: rainForecast24hMm,
    );
  }

  /// Model B (LightGBM Offline — 19 özellik, yağış tahminsiz!) + Fiziksel Güvenlik Katmanı.
  static double runLightGbmOffline({
    required int day,
    required double kcVal,
    required double pFrac,
    required double rootDepthCm,
    required SoilPhysics soil,
    required double nem15,
    required double nem30Repaired,
    required double nem60,
    required double deltaNem15,
    required double deltaNem30,
    required double cachedTemperatureC,
    required double cachedHumidityPercent,
    required double cachedEt0Mm,
  }) {
    final thetaEst = 0.45 * (nem15 + 2.0) + 0.55 * nem30Repaired;
    final rootMm = rootDepthCm * 10.0;
    final acikMm = math.max(0.0, (soil.fcPercent - thetaEst) / 100.0 * rootMm);
    final stressTheta =
        soil.wpPercent + (1.0 - pFrac) * (soil.fcPercent - soil.wpPercent);
    final stresMarjiMm = (thetaEst - stressTheta) / 100.0 * rootMm;

    final features = <double>[
      day.toDouble(),
      (kcVal * 10000).round() / 10000.0,
      pFrac,
      rootDepthCm,
      soil.sandPercent,
      soil.siltPercent,
      soil.clayPercent,
      soil.fcPercent,
      soil.wpPercent,
      nem15,
      nem30Repaired,
      nem60,
      (acikMm * 1000).round() / 1000.0,
      (stresMarjiMm * 1000).round() / 1000.0,
      deltaNem15,
      deltaNem30,
      cachedTemperatureC,
      cachedHumidityPercent,
      cachedEt0Mm,
    ];
    final rawMm = predictLgbmOfflineRaw(features);
    return applyPhysicalSafetyLayer(
      rawMm,
      nem15: nem15,
      nem30Repaired: nem30Repaired,
      fcPercent: soil.fcPercent,
      wpPercent: soil.wpPercent,
      rootDepthCm: rootDepthCm,
      pFrac: pFrac,
      dailyEtcMm: cachedEt0Mm * kcVal,
      rainForecast24hMm: null,
    );
  }

  /// İstekten şemaya tam uyumlu ML karar yanıtı üretir.
  static Map<String, dynamic> buildJson(IrrigationRequest r, DateTime now) {
    final p = r.parcel;
    final m = r.measurements;
    final learning = p.learningState;
    final calFactor = learning.retentionCalibrationFactor;
    final today = DateTime(now.year, now.month, now.day);
    final plantingDay =
        DateTime(p.plantingDate.year, p.plantingDate.month, p.plantingDate.day);
    final notPlantedYet = plantingDay.isAfter(today);
    final daySincePlanting =
        notPlantedYet ? 1 : (today.difference(plantingDay).inDays + 1).clamp(1, 90);

    final soil = soilPhysicsFor(p.soilTexture, p.gravel);
    final (kcTuple, pFrac) = cropParametersFor(p.crop);
    final kcVal = kcForDay(kcTuple, daySincePlanting);

    final weather = m?.weather ??
        const WeatherReading(
          temperatureC: 28.0,
          humidityPercent: 50.0,
          windSpeedKmh: 10.0,
          rainfallForecast24hMm: 0.0,
        );
    final et0Mm = estimateEt0Mm(weather);
    final etcMm = _round1((et0Mm * kcVal).clamp(1.0, 12.0));
    final rain24h = weather.rainfallForecast24hMm;

    // --- 1. Su dengesi ve sensör arıza kontrolü ---
    Map<String, dynamic>? waterBalanceJson;
    double? lastLeachingMm;
    bool deepSensorLeaked = false;
    SoilMoistureReading? deepReading;

    double? nem15;
    double? nem15Before;
    double? nem30;
    double? nem30Before;
    double? nem60;
    if (m != null) {
      for (final reading in m.readings) {
        if (reading.depthCm <= 20) {
          nem15 = reading.moistureAfterPercent;
          nem15Before = reading.moistureBeforePercent;
        } else if (reading.depthCm <= 45) {
          nem30 = reading.moistureAfterPercent;
          nem30Before = reading.moistureBeforePercent;
        } else {
          nem60 = reading.moistureAfterPercent;
        }
      }

      final appliedMm = m.appliedWaterMm;
      final storageGainMm = m.rootZoneStorageGainMm;
      final leachingMm =
          _round1(math.max(0.0, appliedMm - (storageGainMm + etcMm)));
      lastLeachingMm = leachingMm;

      deepReading = m.deepControlReading;
      if (deepReading != null) {
        deepSensorLeaked =
            deepReading.deltaPercent >= deepSensorDeltaThresholdPercent;
      }

      waterBalanceJson = {
        'is_simulated': m.isSimulated,
        'applied_water_mm': appliedMm,
        'soil_storage_gain_mm': storageGainMm,
        'crop_evapotranspiration_mm': etcMm,
        'leaching_loss_mm': leachingMm,
        'deep_sensor_check': {
          'has_deep_sensor': deepReading != null,
          'sensor_depth_cm': deepReading?.depthCm,
          'moisture_delta_percent': deepReading?.deltaPercent,
          'leaching_detected': deepReading == null ? null : deepSensorLeaked,
        },
      };
    }

    final hasSensors = m != null && m.hasSoilSensors;
    final manualFeel = m?.manualObservation?.soilFeel;

    double thetaRoot;
    bool sensorFaultDetected = false;
    double effNem15;
    double effNem30Rep;
    double effNem60;
    double deltaN15 = 0.0;
    double deltaN30 = 0.0;

    if (hasSensors) {
      final cleaned = detectAndCleanMoisture(
        nem15: nem15,
        nem30: nem30,
        nem60: nem60,
        fcPercent: soil.fcPercent,
        wpPercent: soil.wpPercent,
      );
      thetaRoot = cleaned.$1;
      sensorFaultDetected = cleaned.$2;
      effNem30Rep = cleaned.$3;
      effNem15 = (nem15 != null && nem15 > 2.5 && nem15 < 58.0)
          ? nem15
          : (effNem30Rep - 2.0);
      effNem60 = (nem60 != null && nem60 > 2.5 && nem60 < 58.0)
          ? nem60
          : (effNem30Rep + 3.0);

      if (nem15 != null && nem15Before != null) {
        deltaN15 = ((nem15 - nem15Before) * 100).round() / 100.0;
      }
      if (!sensorFaultDetected && nem30 != null && nem30Before != null) {
        deltaN30 = ((nem30 - nem30Before) * 100).round() / 100.0;
      } else {
        deltaN30 = deltaN15;
      }
    } else if (manualFeel != null) {
      final relFromFeel = switch (manualFeel) {
        SoilFeel.dry => 0.35,
        SoilFeel.slightlyMoist => 0.54,
        SoilFeel.moist => 0.86,
        SoilFeel.wet => 1.08,
      };
      thetaRoot =
          soil.wpPercent + relFromFeel * (soil.fcPercent - soil.wpPercent);
      effNem30Rep = _round1(thetaRoot);
      effNem15 = _round1(thetaRoot - 2.0);
      effNem60 = _round1(thetaRoot + 3.0);
    } else {
      // Ölçüm verilmemişse sulama eşiğinin hemen altı varsayılır.
      thetaRoot = soil.wpPercent +
          (1.0 - pFrac * 0.88) * (soil.fcPercent - soil.wpPercent);
      effNem30Rep = _round1(thetaRoot);
      effNem15 = _round1(thetaRoot - 2.0);
      effNem60 = _round1(thetaRoot + 3.0);
    }

    final tawMm = math.max(
      10.0,
      (soil.fcPercent - soil.wpPercent) / 100.0 * p.rootDepthCm * 10.0,
    );
    final span = math.max(1.0, soil.fcPercent - soil.wpPercent);
    final relAw = ((thetaRoot - soil.wpPercent) / span).clamp(0.0, 1.25);
    final stresMarjiMm = (relAw - (1.0 - pFrac)) * tawMm;

    // --- 2. Online / Offline Hibrit LightGBM Çıkarımı + Fiziksel Güvenlik Katmanı ---
    final isOffline = weather.isOfflineCached;
    final double mlBaseMm = isOffline
        ? runLightGbmOffline(
            day: daySincePlanting,
            kcVal: kcVal,
            pFrac: pFrac,
            rootDepthCm: p.rootDepthCm,
            soil: soil,
            nem15: effNem15,
            nem30Repaired: effNem30Rep,
            nem60: effNem60,
            deltaNem15: deltaN15,
            deltaNem30: deltaN30,
            cachedTemperatureC: weather.temperatureC,
            cachedHumidityPercent: weather.humidityPercent,
            cachedEt0Mm: et0Mm,
          )
        : runLightGbmOnline(
            day: daySincePlanting,
            kcVal: kcVal,
            pFrac: pFrac,
            rootDepthCm: p.rootDepthCm,
            soil: soil,
            nem15: effNem15,
            nem30Repaired: effNem30Rep,
            nem60: effNem60,
            temperatureC: weather.temperatureC,
            humidityPercent: weather.humidityPercent,
            et0Mm: et0Mm,
            rainForecast24hMm: rain24h,
          );

    final systemFactor = switch (p.systemType) {
      SystemType.floodSurface => 1.18,
      SystemType.sprinkler => 1.05,
      _ => 1.0,
    };
    final startTime = switch (p.systemType) {
      SystemType.drip => '06:00',
      SystemType.sprinkler => '04:30',
      _ => '21:30',
    };

    final calibratedMm =
        ((mlBaseMm * systemFactor * calFactor) * 2).round() / 2.0;
    final volumeM3 = _round1(calibratedMm * p.areaM2 / 1000.0);
    final minutes = calibratedMm > 0
        ? (volumeM3 / p.flowM3PerHour * 60).round().clamp(1, 100000).toInt()
        : 0;

    final String action;
    final String? decisionStartTime;
    final String reason;

    if (notPlantedYet) {
      final d = p.plantingDate;
      action = 'WAIT';
      decisionStartTime = startTime;
      reason = 'Ekim tarihi (${d.day.toString().padLeft(2, '0')}.'
          '${d.month.toString().padLeft(2, '0')}) henüz gelmediği için '
          'şu an sulama yapılmıyor.';
    } else if (deepSensorLeaked && relAw >= 0.72) {
      action = 'STOP';
      decisionStartTime = null;
      reason =
          'Toprak suya doydu ve su köklerin altına kaçmaya başladı. '
          'Açık vana veya çalışan pompa varsa hemen kapatın.';
    } else if (!hasSensors && manualFeel == SoilFeel.wet) {
      action = 'STOP';
      decisionStartTime = null;
      reason = 'Toprak ıslak ve çamurlu olduğu için bitki köklerinin '
          'havasız kalmaması adına sulamayı durdurun.';
    } else if (!isOffline && rain24h >= 5.0 && (mlBaseMm <= 0.0 || stresMarjiMm > 2.0)) {
      action = 'WAIT';
      decisionStartTime = startTime;
      reason = 'Yakında yağış bekleniyor. Boşa su ve elektrik harcamamak '
          'için bugün sulama yapmayın.';
    } else if (!hasSensors && manualFeel == SoilFeel.moist) {
      action = 'WAIT';
      decisionStartTime = startTime;
      reason = 'Toprağın tavı ve nemi şu an yerinde; bugün sulamaya '
          'ihtiyaç yok, yarın sabah tekrar bakılacak.';
    } else if (mlBaseMm <= 0.0 || calibratedMm <= 0.0) {
      action = 'WAIT';
      decisionStartTime = startTime;
      reason =
          'Toprağın nemi (%${_fmt(_round1(thetaRoot))}) bitki için yeterli '
          'seviyede; bugün sulama yapmanıza gerek yok.';
    } else {
      action = 'IRRIGATE';
      decisionStartTime = startTime;
      final calNote = learning.completedCycles == 0 || calFactor == 1.0
          ? ''
          : (calFactor < 1.0
              ? ' Önceki sulamalarınıza göre suyun boşa kaçmaması için süre '
                  '%${((1.0 - calFactor) * 100).round()} kısaltıldı.'
              : ' Tarlanız hızlı kuruduğu için süre '
                  '%${((calFactor - 1.0) * 100).round()} artırıldı.');
      reason =
          'Toprağın nemi azaldı (%${_fmt(_round1(thetaRoot))}) ve hava '
          '${_fmt(weather.temperatureC)}°C. Bitkiyi susuz bırakmadan, suyu da '
          'boşa akıtmadan tam yetecek süre hesaplandı.$calNote';
    }

    final hasOrganic = p.organicMatterPercent != null;
    final effectiveSensors =
        sensorFaultDetected ? math.max(0, p.sensorCount - 1) : p.sensorCount;
    final sensorScore =
        effectiveSensors >= 2 ? 2 : (effectiveSensors == 1 ? 1 : 0);
    final organicScore = hasOrganic ? 1 : 0;
    final learningBonus = learning.completedCycles >= 6
        ? 2
        : (learning.completedCycles >= 3 ? 1 : 0);
    final totalScore = sensorScore + organicScore + learningBonus;
    final confidence =
        totalScore >= 3 ? 'HIGH' : (totalScore == 2 ? 'MEDIUM' : 'LOW');

    final effAmountMm = action == 'IRRIGATE' ? calibratedMm : 0.0;
    final effMinutes = action == 'IRRIGATE' ? minutes : 0;

    final executionPlanJson = _buildExecutionPlanJson(
      parcel: p,
      action: action,
      amountMm: effAmountMm,
      volumeM3: volumeM3,
      durationMinutes: effMinutes,
      startTime: decisionStartTime,
      reason: reason,
    );

    final adaptiveLearningJson = _buildAdaptiveLearningJson(
      parcel: p,
      learning: learning,
    );

    // --- 3. Anomali Tespiti (Vana Sayacı + Sensör + Hava Çapraz Kontrolü) ---
    final anomaliesJson = _detectAnomaliesJson(
      parcel: p,
      measurements: m,
      weather: weather,
      rain24h: rain24h,
      relAw: relAw,
      sensorFaultDetected: sensorFaultDetected,
      deepSensorLeaked: deepSensorLeaked,
    );

    // --- 3B. Uyarılar ---
    final warnings = <String>[
      for (final a in anomaliesJson) '${a['title']}: ${a['description']}',
    ];
    if (deepSensorLeaked &&
        deepReading != null &&
        !anomaliesJson.any((a) => a['code'] == 'STUCK_OPEN_VALVE')) {
      warnings.add(
          'Derin sensörde (${deepReading.depthCm} cm) ıslanma görüldü: '
          'son sulamada su köklerin altına kaçmış, bir sonraki sulama kısaltıldı.');
    }
    if (lastLeachingMm != null &&
        lastLeachingMm >= 3.0 &&
        anomaliesJson.isEmpty) {
      warnings.add(
          'Son sulamada suyun bir kısmı kök altına boşa sızdı; '
          'sonraki süre su tasarrufu için otomatik kısaltıldı.');
    }
    if ((p.salinityEc ?? 0) > 4) {
      warnings.add('Toprakta tuzluluk yüksek: teknisyen kontrolünde '
          'yıkama sulaması gerekebilir.');
    }
    if (p.gravel == GravelLevel.medium || p.gravel == GravelLevel.high) {
      warnings.add('Toprağınız çakıllı olduğu için suyu hızlı süzüyor; '
          'tek seferde uzun sulamak yerine ikiye bölerek sulamak daha verimlidir.');
    }
    if (p.sensorCount == 0) {
      warnings.add('Toprak nem sensörü bağlı değil: karar hava durumu ve '
          'sizin toprak gözleminize göre veriliyor.');
    } else if (p.sensorCount == 1) {
      warnings.add('Tarlada tek sensör takılı; kök altına ikinci bir sensör '
          'eklenirse su kaçağı daha net yakalanır.');
    }
    if (p.sensorDepthsCm.isNotEmpty) {
      final deepest = p.sensorDepthsCm.reduce((a, b) => a > b ? a : b);
      if (deepest <= p.rootDepthCm && deepest < p.rootDepthCm * 0.6) {
        warnings.add('Mevcut sensörler yüzeye yakın takılmış; derin kök '
            'bölgesini tam görmüyor.');
      }
    }
    if (p.systemType == SystemType.floodSurface) {
      warnings.add('Salma sulamada suyun tarla sonuna eşit dağıldığından '
          'emin olmak için karık/eğim kontrolü yapın.');
    }

    // --- 4. Sentetik 90 Günlük Sezon Simülasyonu Karşılaştırması (P01..P12) ---
    // Seçilen ürün ve toprak tipine karşılık gelen gerçek simülasyon ortalaması:
    final isCornLike = p.crop == Crop.corn || p.crop == Crop.cotton;
    final isSandyLike = soil.sandPercent >= 50;
    final (base90Water, base90Drain, base90Stress, ml90Water, ml90Drain) =
        switch ((isCornLike, isSandyLike)) {
      (false, false) => (340.0, 12.1, 5, 332.3, 0.0), // Domates + Killi tın (P01,P05,P09 ort.)
      (false, true) => (390.0, 21.3, 2, 361.0, 0.02), // Domates + Kumlu tın (P02,P06,P10 ort.)
      (true, false) => (290.0, 6.1, 1, 285.2, 0.0), // Mısır + Killi tın (P03,P07,P11 ort.)
      (true, true) => (300.0, 2.5, 1, 288.5, 0.0), // Mısır + Kumlu tın (P04,P08,P12 ort.)
    };

    // --- 5. Alternatif sistem ---
    final alt = p.systemType == SystemType.drip
        ? {
            'suggested_system_type': 'Yeraltı damla sulama',
            'pros': [
              'Buharlaşma kaybı neredeyse sıfır',
              'Gübreleme (fertigasyon) ile uyumlu',
              'Yüzeyde yabani ot gelişimi azalır',
            ],
            'cons': [
              'Kurulum maliyeti yüksek',
              'Tıkanıklık yer altında geç fark edilir',
            ],
            'estimated_payback_period_months': 30,
            'estimated_yield_increase_percentage': 8.0,
          }
        : {
            'suggested_system_type': 'Damla sulama',
            'pros': [
              '%40\'a varan su tasarrufu',
              'Gübreyi suyla birlikte verme imkanı',
              'Daha az işçilik, daha eşit sulama',
            ],
            'cons': [
              'İlk kurulum maliyeti yüksek',
              'Filtre ve hat bakımı gerektirir',
            ],
            'estimated_payback_period_months': 18,
            'estimated_yield_increase_percentage': 15.0,
          };

    final sysMode = (sensorFaultDetected && p.sensorCount <= 1)
        ? 'SAFE_MODE'
        : (isOffline ? 'OFFLINE' : 'ONLINE');

    return {
      'decision_id': 'ml-${now.millisecondsSinceEpoch}',
      'created_at': now.toIso8601String(),
      'decision': {
        'action': action,
        'amount_mm': effAmountMm,
        'duration_minutes': effMinutes,
        'start_time': decisionStartTime,
        'reason': reason,
        'confidence': confidence,
      },
      'execution_plan': executionPlanJson,
      'adaptive_learning_status': adaptiveLearningJson,
      'system_mode': sysMode,
      'water_balance': ?waterBalanceJson,
      'warnings': warnings,
      'anomalies': anomaliesJson,
      'comparison': {
        'period_days': 90,
        'baseline': {
          'total_water_mm': base90Water,
          'deep_percolation_loss_mm': base90Drain,
          'stress_days': base90Stress,
        },
        'ml': {
          'total_water_mm': ml90Water,
          'deep_percolation_loss_mm': ml90Drain,
          'stress_days': 0,
        },
      },
      'alternative_system_recommendation': alt,
    };
  }

  static Map<String, dynamic> _buildExecutionPlanJson({
    required ParcelProfile parcel,
    required String action,
    required double amountMm,
    required double volumeM3,
    required int durationMinutes,
    required String? startTime,
    required String reason,
  }) {
    final durLabel = _fmtDuration(durationMinutes);
    final hasMultiParcel =
        parcel.parcelCount != null && parcel.parcelCount! > 1;
    final perParcelMin = hasMultiParcel
        ? math.max(1, (durationMinutes / parcel.parcelCount!).round())
        : durationMinutes;

    final String smsPreview;
    final List<String> directives;
    if (action == 'IRRIGATE') {
      smsPreview = 'Bugün saat $startTime civarında vanayı açın, '
          '$durLabel (yaklaşık ${_fmt(volumeM3)} ton su) çalıştırıp kapatın.';
      directives = [
        'Saat $startTime civarında vanayı veya pompayı açın.',
        if (hasMultiParcel)
          'Toplam $durLabel (${parcel.parcelCount} parsel için parsel başına '
              'yaklaşık ${_fmtDuration(perParcelMin)}, toplam ${_fmt(volumeM3)} ton su) '
              'çalıştırıp kapatın.'
        else
          '$durLabel boyunca (yaklaşık ${_fmt(volumeM3)} ton su) çalıştırıp vanayı kapatın.',
        'Vanadaki sayaç geçen suyu otomatik ölçer; sonraki süre toprağın tepkisine göre kendiliğinden ayarlanır.',
      ];
    } else if (action == 'WAIT') {
      smsPreview = 'Bugün sulama yapmayın. $reason';
      directives = [
        'Bugün vana veya pompayı açmayın.',
        reason,
        'Yarın sabah ${startTime ?? "06:00"} civarında uygulama yeni durumu gösterecek.',
      ];
    } else {
      smsPreview = 'ACİL: Açık vana veya çalışan pompa varsa hemen kapatın.';
      directives = [
        'Şu an çalışan pompa veya açık vana varsa hemen kapatın.',
        reason,
        'Toprak tava gelene kadar yeni sulama başlatmayın.',
      ];
    }

    final Map<String, dynamic> relayCmd;
    if (action == 'IRRIGATE') {
      relayCmd = {
        'gate_state': 'ALLOW',
        'max_allowed_minutes': durationMinutes,
        'status_note':
            'Mevcut zamanlayıcınız devreye girdiğinde röle kutusu suya izin verir '
                've $durLabel dolduğunda fazla su kaçmaması için otomatik kapatır.',
      };
    } else if (action == 'WAIT') {
      relayCmd = {
        'gate_state': 'BLOCK',
        'max_allowed_minutes': 0,
        'status_note':
            'Zamanlayıcınız sulama istese bile kutu vana/pompa elektriğini '
                'kapalı tutar, boşa su ve elektrik harcanmaz.',
      };
    } else {
      relayCmd = {
        'gate_state': 'BLOCK',
        'max_allowed_minutes': 0,
        'status_note':
            'Toprak doyduğu için kutu pompa/vana elektriğini anında kesti.',
      };
    }

    final String swType = switch (action) {
      'IRRIGATE' => 'SCHEDULE_RUN',
      'WAIT' => 'HOLD_PROGRAM',
      _ => 'EMERGENCY_STOP',
    };
    final String payload = switch (action) {
      'IRRIGATE' =>
        'Saat $startTime · Süre: $durLabel · Yaklaşık ${_fmt(volumeM3)} ton su',
      'WAIT' =>
        'Bugünkü otomatik sulama bekletildi · Kontrol: ${startTime ?? "06:00"}',
      _ => 'Acil durdurma iletildi (toprak doygun)',
    };
    final softwareCmd = {
      'command_type': swType,
      'scheduled_start': startTime,
      'duration_minutes': durationMinutes,
      'target_amount_mm': amountMm,
      'payload_preview': payload,
    };

    final summaryTitle = switch (parcel.integrationMode) {
      IntegrationMode.advisory => action == 'IRRIGATE'
          ? 'Saat $startTime · $durLabel sula'
          : (action == 'WAIT'
              ? 'Bugün sulama yapmayın'
              : 'Sulamayı hemen durdurun'),
      IntegrationMode.relay => action == 'IRRIGATE'
          ? 'Kutu Suya İzin Veriyor ($durLabel)'
          : 'Kutu Suyu Kapalı Tutuyor',
      IntegrationMode.software => action == 'IRRIGATE'
          ? 'Otomasyona Gönderildi: $startTime ($durLabel)'
          : (action == 'WAIT'
              ? 'Otomasyon Bugün Bekletildi'
              : 'Otomasyon Durduruldu'),
    };

    return {
      'integration_mode': parcel.integrationMode.apiValue,
      'summary_title': summaryTitle,
      'sms_preview': smsPreview,
      'advisory_directives': directives,
      'relay_command': relayCmd,
      'software_command': softwareCmd,
    };
  }

  static Map<String, dynamic> _buildAdaptiveLearningJson({
    required ParcelProfile parcel,
    required FieldLearningState learning,
  }) {
    final cycles = learning.completedCycles;
    final cal = learning.retentionCalibrationFactor;
    final stage = cycles >= 7
        ? 'FIELD_SPECIALIZED'
        : (cycles >= 3 ? 'CALIBRATING' : 'INITIAL_GENERAL_MODEL');
    final progress = ((cycles / 7.0) * 100).round().clamp(0, 100);

    final String insight;
    if (cycles == 0) {
      insight =
          'Tarlanızın ürün ve toprak bilgisine göre başlangıç ayarları hazır. '
          'Vana sayacı ve toprak sensörleri okundukça süreler otomatik kalibre edilir.';
    } else if (cal < 0.99) {
      insight =
          'Son $cycles vana ve toprak ölçümüne göre bu tarlanın suyu hızlı süzdüğü '
          'anlaşıldı; su boşa gitmesin diye süreler otomatik kısaltıldı.';
    } else if (cal > 1.01) {
      insight =
          'Son $cycles vana ve toprak ölçümüne göre bu tarlanın daha çabuk kuruduğu '
          'anlaşıldı; bitki susuz kalmasın diye süreler otomatik artırıldı.';
    } else {
      insight =
          'Son $cycles vana ve toprak ölçümü, önerilen sürelerin tarlanıza tam uyduğunu gösteriyor.';
    }

    const nextStep =
        'Vana sayacı ve sensör verileri geldikçe kalibrasyon otomatik güncellenir.';

    return {
      'completed_cycles': cycles,
      'maturity_stage': stage,
      'calibration_progress_percent': progress,
      'retention_calibration_factor': cal,
      'learned_insight': insight,
      'next_training_step': nextStep,
    };
  }

  /// Vana su sayacı (debimetre), toprak nem sensörleri ve hava durumunu çapraz
  /// karşılaştırarak sahadaki anormal durumları çiftçi dilinde yakalar.
  static List<Map<String, dynamic>> _detectAnomaliesJson({
    required ParcelProfile parcel,
    required TelemetrySnapshot? measurements,
    required WeatherReading weather,
    required double rain24h,
    required double relAw,
    required bool sensorFaultDetected,
    required bool deepSensorLeaked,
  }) {
    final list = <Map<String, dynamic>>[];
    final m = measurements;

    double maxRootDelta = -999.0;
    double minRootDelta = 999.0;
    bool anyExtremeReading = sensorFaultDetected;

    if (m != null && m.hasSoilSensors) {
      for (final r in m.readings) {
        final after = r.moistureAfterPercent;
        if (after <= 2.5 || after >= 58.0) {
          anyExtremeReading = true;
          continue;
        }
        if (r.role == SensorRole.rootZone) {
          maxRootDelta = math.max(maxRootDelta, r.deltaPercent);
          minRootDelta = math.min(minRootDelta, r.deltaPercent);
        }
      }
    }

    // 1) Boru Patlağı veya Hat Tıkanıklığı: Vanadan bol su geçti ama toprak ıslanmadı
    if (m != null &&
        m.hasSoilSensors &&
        m.appliedWaterMm >= 12.0 &&
        m.rootZoneStorageGainMm <= 2.5 &&
        maxRootDelta > -900 &&
        maxRootDelta <= 1.0) {
      final lostTon = _round1(m.appliedWaterMm * parcel.areaM2 / 1000.0);
      list.add({
        'code': 'PIPE_LEAK_OR_CLOG',
        'severity': 'CRITICAL',
        'short_badge': 'Anomali: Boru Patlağı!',
        'title': 'Boru Patlağı veya Tıkanıklık Şüphesi',
        'description':
            'Vana sayacından yaklaşık ${_fmt(lostTon)} ton su geçtiği halde '
            'toprak nem sensörleri hiç yükselmedi.',
        'action_hint':
            'Ana boruda patlak, çıkmış ek yeri veya damlama hattında tıkanıklık olup olmadığını hemen kontrol edin.',
      });
    }

    // 2) Açık Unutulan Vana / Aşırı Taşma: Toprak doygun + derin kaçak + vanadan yüksek su geçişi
    if (m != null &&
        deepSensorLeaked &&
        relAw >= 0.88 &&
        m.appliedWaterMm >= 16.0) {
      list.add({
        'code': 'STUCK_OPEN_VALVE',
        'severity': 'CRITICAL',
        'short_badge': 'Anomali: Vana Açık!',
        'title': 'Açık Unutulan Vana / Aşırı Su Kaçağı',
        'description':
            'Toprak tamamen suya doyduğu ve kök altına kaçak başladığı halde '
            'vanadan su akışı devam ediyor.',
        'action_hint':
            'Açık kalan vanayı veya çalışan pompayı hemen kapatın; vana contasını kontrol edin.',
      });
    }

    // 3) Sensör Bozulması veya Kablo Kopukluğu
    if (anyExtremeReading) {
      list.add({
        'code': 'SENSOR_FAULT',
        'severity': 'WARNING',
        'short_badge': 'Anomali: Sensör Arızası',
        'title': 'Sensör Arızası veya Kablo Kopukluğu',
        'description': sensorFaultDetected
            ? '30 cm nem sensöründe arıza veya kablo kopukluğu algılandı.'
            : 'Toprak nem sensörlerinden birinde kopukluk veya hatalı ölçüm algılandı.',
        'action_hint':
            'Sistem sağlam sensörle güvenli karar üretmeye devam ediyor; müsait olduğunuzda sensör direğindeki kabloyu kontrol edin.',
      });
    }

    // 4) Vana Kapalı ve Yağmur Yokken Ani Toprak Islanması
    if (m != null &&
        m.hasSoilSensors &&
        m.appliedWaterMm <= 1.0 &&
        rain24h < 1.0 &&
        maxRootDelta >= 6.0) {
      list.add({
        'code': 'UNEXPECTED_WETTING',
        'severity': 'WARNING',
        'short_badge': 'Anomali: Kaçak Su!',
        'title': 'Vana Kapalıyken Beklenmeyen Islanma',
        'description':
            'Vana kapalı ve yağmur yokken toprak nemi aniden yükseldi (+%${_fmt(maxRootDelta)}).',
        'action_hint':
            'Sayaç öncesinde boru sızıntısı veya komşu tarladan su basması olup olmadığını kontrol edin.',
      });
    }

    // 5) Aşırı Sıcak / Hızlı Kuruma Şoku
    if ((weather.temperatureC >= 36.0 && weather.humidityPercent <= 28.0) ||
        (minRootDelta < 900 && minRootDelta <= -5.5)) {
      list.add({
        'code': 'EXTREME_HEAT_SHOCK',
        'severity': 'WARNING',
        'short_badge': 'Sıcak Şoku Uyarısı',
        'title': 'Aşırı Sıcak ve Hızlı Kuruma Şoku',
        'description':
            'Hava ${_fmt(weather.temperatureC)}°C ve tarla normalden çok hızlı nem kaybediyor.',
        'action_hint':
            'Buharlaşma kaybını önlemek için sulamayı sabah çok erken veya akşam serinliğinde yapın.',
      });
    }

    return list;
  }
}

/// Geriye dönük uyumluluk için [TrainedMlIrrigationService] takma adı.
class MockIrrigationService extends TrainedMlIrrigationService {
  static Map<String, dynamic> buildJson(IrrigationRequest r, DateTime now) =>
      TrainedMlIrrigationService.buildJson(r, now);

  static double estimateCropEtMm(WeatherReading w, Crop crop) =>
      TrainedMlIrrigationService.estimateCropEtMm(w, crop);
}
