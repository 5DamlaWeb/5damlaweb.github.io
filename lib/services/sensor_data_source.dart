import 'dart:math' as math;

import '../models/parcel_profile.dart';
import '../models/telemetry_snapshot.dart';
import 'irrigation_service.dart';
import 'scenario_presets.dart';

/// Sensör, debimetre, manuel gözlem ve hava verisi sağlayıcı arayüzü.
///
/// TODO(GERCEK-VERI): Gerçek donanım / backend telemetri uç noktası hazır
/// olduğunda bu arayüzü uygulayan `ApiSensorDataSource` (veya MQTT/BLE istemcisi)
/// yazılıp `lib/main.dart` içinde [RandomSensorDataSource] yerine verilecek.
abstract class SensorDataSource {
  Future<TelemetrySnapshot> fetchLatest(
    ParcelProfile parcel, {
    ManualObservation? manualObservation,
    bool forceRandomRefresh = false,
  });
}

/// Henüz gerçek sensör ve hava verileri bağlı değilken, seçilen parselin toprak
/// sınıfına (tarla kapasitesi FC ve solma noktası WP) uygun FAO-56 tarzı
/// sentetik test verisi üretir (%4 olasılıkla 30 cm sensör arızası simüle eder).
class RandomSensorDataSource implements SensorDataSource {
  RandomSensorDataSource({math.Random? random})
    : _random = random ?? math.Random();

  final math.Random _random;

  static double _round1(double v) => (v * 10).round() / 10;

  double _nextBetween(double min, double max) =>
      min + _random.nextDouble() * (max - min);

  @override
  Future<TelemetrySnapshot> fetchLatest(
    ParcelProfile parcel, {
    ManualObservation? manualObservation,
    bool forceRandomRefresh = false,
  }) async {
    if (!forceRandomRefresh && parcel.scenarioPreset != null) {
      final presetSnap = ScenarioPresets.snapshotForScenario(parcel);
      if (presetSnap != null) return presetSnap;
    }

    final weather = WeatherReading(
      temperatureC: _round1(_nextBetween(20.0, 35.0)),
      humidityPercent: _round1(_nextBetween(30.0, 80.0)),
      windSpeedKmh: _round1(_nextBetween(3.0, 20.0)),
      // %28 olasılıkla yağış tahmini üret.
      rainfallForecast24hMm: _random.nextDouble() < 0.28
          ? _round1(_nextBetween(4.0, 22.0))
          : 0.0,
    );

    final soil = TrainedMlIrrigationService.soilPhysicsFor(
      parcel.soilTexture,
      parcel.gravel,
    );
    final fc = soil.fcPercent;
    final wp = soil.wpPercent;
    final span = fc - wp;

    // Sensörsüz tarla (manuel gözlem + hava verisi):
    if (parcel.sensorCount == 0) {
      final obs = manualObservation ?? const ManualObservation();
      final volumeM3 =
          parcel.flowM3PerHour * (obs.lastIrrigationDurationMinutes / 60.0);
      final appliedMm = parcel.areaM2 > 0
          ? _round1((volumeM3 * 1000.0 / parcel.areaM2).clamp(0.0, 120.0))
          : 0.0;

      final isSandy = soil.sandPercent >= 55;
      final isClay = soil.clayPercent >= 32;
      final retention = isSandy ? 0.54 : (isClay ? 0.80 : 0.68);
      final estimatedGainMm = _round1(appliedMm * retention);

      return TelemetrySnapshot(
        recordedAt: DateTime.now(),
        isSimulated: true,
        appliedWaterMm: appliedMm,
        readings: const [],
        rootZoneStorageGainMm: estimatedGainMm,
        weather: weather,
        manualObservation: obs,
      );
    }

    final appliedWaterMm = _round1(_nextBetween(10.0, 28.0));
    final retentionRatio = _nextBetween(0.45, 0.86);
    final rootStorageGainMm = _round1(appliedWaterMm * retentionRatio);

    // Kök bölgesinin güncel bağıl su durumu (%35..%92 kullanılabilir su aralığı)
    final relWater = _nextBetween(0.35, 0.92);
    final thetaRoot = wp + relWater * span;

    final readings = <SoilMoistureReading>[];
    final sortedDepths = [...parcel.sensorDepthsCm]..sort();

    for (final depth in sortedDepths) {
      final isDeep = depth > parcel.rootDepthCm;
      if (isDeep) {
        final before = _round1(
          (fc + 1.5 + _nextBetween(-1.0, 1.5)).clamp(5.0, 55.0),
        );
        final leaked = appliedWaterMm > 19.0 && _random.nextDouble() < 0.45;
        final delta = leaked ? _nextBetween(2.0, 5.5) : _nextBetween(-0.3, 0.6);
        final after = _round1((before + delta).clamp(5.0, 58.0));
        readings.add(
          SoilMoistureReading(
            depthCm: depth,
            moistureBeforePercent: before,
            moistureAfterPercent: after,
            role: SensorRole.deepControl,
          ),
        );
      } else {
        final offset = depth <= 20 ? -2.0 : 0.0;
        final afterNormal = _round1(
          (thetaRoot + offset + _nextBetween(-0.6, 0.6)).clamp(5.0, 55.0),
        );
        final beforeNormal = _round1(
          (afterNormal - _nextBetween(2.0, 6.0)).clamp(4.0, afterNormal),
        );

        // Sentetik veri setindeki gibi 30 cm sensörde düşük olasılıklı (%4) arıza
        final injectFault =
            depth == 30 &&
            parcel.sensorCount >= 2 &&
            _random.nextDouble() < 0.04;
        final after = injectFault
            ? (_random.nextBool() ? 0.0 : 60.0)
            : afterNormal;

        readings.add(
          SoilMoistureReading(
            depthCm: depth,
            moistureBeforePercent: beforeNormal,
            moistureAfterPercent: after,
            role: SensorRole.rootZone,
          ),
        );
      }
    }

    return TelemetrySnapshot(
      recordedAt: DateTime.now(),
      isSimulated: true,
      appliedWaterMm: appliedWaterMm,
      readings: readings,
      rootZoneStorageGainMm: rootStorageGainMm,
      weather: weather,
    );
  }
}
