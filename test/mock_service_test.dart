import 'dart:math' as math;

import 'package:akilli_sulama/models/irrigation_models.dart';
import 'package:akilli_sulama/models/parcel_profile.dart';
import 'package:akilli_sulama/models/telemetry_snapshot.dart';
import 'package:akilli_sulama/services/irrigation_service.dart';
import 'package:akilli_sulama/services/scenario_presets.dart';
import 'package:akilli_sulama/services/season_simulator.dart';
import 'package:akilli_sulama/services/sensor_data_source.dart';
import 'package:akilli_sulama/services/trained_lgbm_models.dart';
import 'package:flutter_test/flutter_test.dart';

ParcelProfile _parcel({
  DateTime? planting,
  SoilTexture soil = SoilTexture.clayLoam,
  int sensors = 2,
  List<int> depths = const [15, 30],
  double? organic = 2,
  double? ec,
  double rootDepth = 60,
  GravelLevel gravel = GravelLevel.none,
  SystemType system = SystemType.drip,
  IntegrationMode mode = IntegrationMode.advisory,
  FieldLearningState learning = const FieldLearningState(),
}) =>
    ParcelProfile(
      crop: Crop.tomato,
      plantingDate: planting ?? DateTime(2026, 6, 1),
      region: Region.aegean,
      areaDekar: 10,
      soilTexture: soil,
      gravel: gravel,
      organicMatterPercent: organic,
      salinityEc: ec,
      rootDepthCm: rootDepth,
      systemType: system,
      integrationMode: mode,
      flowM3PerHour: 20,
      sensorCount: sensors,
      sensorDepthsCm: depths,
      learningState: learning,
    );

Map<String, dynamic> _build(ParcelProfile p, {TelemetrySnapshot? m}) =>
    TrainedMlIrrigationService.buildJson(
      IrrigationRequest(farmerId: 't', parcel: p, measurements: m),
      DateTime(2026, 7, 1),
    );

void main() {
  test('Online (18 girdi) ve Offline (19 girdi, yagis tahminsiz) LightGBM modelleri calisir',
      () {
    expect(lgbmOnlineFeatureOrder.length, 18);
    expect(lgbmOfflineFeatureOrder.length, 19);
    expect(lgbmOfflineFeatureOrder.contains('yagis_tahmini_24s_mm'), isFalse);

    final rawOn = predictLgbmOnlineRaw(List<double>.filled(18, 25.0));
    final rawOff = predictLgbmOfflineRaw(List<double>.filled(19, 25.0));
    expect(rawOn.isFinite, isTrue);
    expect(rawOff.isFinite, isTrue);

    // Kural 5 fiziksel güvenlik katmanı: < 3.0 mm sıfırlanır ve FC aşımı kırpılır.
    expect(
      TrainedMlIrrigationService.applyPhysicalSafetyLayer(
        2.4,
        nem15: 25.0,
        nem30Repaired: 27.0,
        fcPercent: 36.0,
        wpPercent: 20.0,
        rootDepthCm: 60.0,
      ),
      0.0,
    );
    expect(
      TrainedMlIrrigationService.applyPhysicalSafetyLayer(
        30.0,
        nem15: 33.5,
        nem30Repaired: 35.5,
        fcPercent: 36.0,
        wpPercent: 20.0,
        rootDepthCm: 60.0,
      ),
      0.0,
    );

    // Offline hava önbelleğiyle (yagis_tahmini olmadan) sistem OFFLINE modda Sula kararı verir.
    final offlineSnap = TelemetrySnapshot(
      recordedAt: DateTime(2026, 7, 1, 6),
      isSimulated: true,
      appliedWaterMm: 18,
      rootZoneStorageGainMm: 12,
      readings: const [
        SoilMoistureReading(
          depthCm: 15,
          moistureBeforePercent: 28.0,
          moistureAfterPercent: 26.5,
          role: SensorRole.rootZone,
        ),
        SoilMoistureReading(
          depthCm: 30,
          moistureBeforePercent: 30.0,
          moistureAfterPercent: 28.5,
          role: SensorRole.rootZone,
        ),
      ],
      weather: const WeatherReading(
        temperatureC: 29.0,
        humidityPercent: 48.0,
        windSpeedKmh: 10.0,
        rainfallForecast24hMm: 0.0,
        isOfflineCached: true,
        weatherAgeDays: 2,
      ),
    );
    final offResp =
        IrrigationResponse.fromJson(_build(_parcel(), m: offlineSnap));
    expect(offResp.systemMode, SystemMode.offline);
    expect(offResp.decision.action, DecisionAction.irrigate);
  });

  test('Ekim tarihi gelmediyse karar Bekle', () {
    final r = IrrigationResponse.fromJson(
        _build(_parcel(planting: DateTime(2026, 8, 1))));
    expect(r.decision.action, DecisionAction.wait);
    expect(r.decision.amountMm, 0);
    expect(r.decision.durationMinutes, 0);
    expect(r.decision.reason, contains('Ekim tarihi'));
  });

  test('Eğitilmiş MLP modeli nem düştüğünde Sula kararı ve doğru süre üretir',
      () {
    // Killi tın (FC=36%, WP=20%) üzerinde domates için nem %27.4'e düştüğünde
    // (P01 parselindeki gerçek sulama tetikleme bölgesi) MLP Sula kararı verir.
    final drySnap = TelemetrySnapshot(
      recordedAt: DateTime(2026, 7, 1, 6),
      isSimulated: true,
      appliedWaterMm: 20,
      rootZoneStorageGainMm: 14,
      readings: const [
        SoilMoistureReading(
          depthCm: 15,
          moistureBeforePercent: 26.5,
          moistureAfterPercent: 27.2,
          role: SensorRole.rootZone,
        ),
        SoilMoistureReading(
          depthCm: 30,
          moistureBeforePercent: 28.5,
          moistureAfterPercent: 29.2,
          role: SensorRole.rootZone,
        ),
      ],
      weather: const WeatherReading(
        temperatureC: 30.0,
        humidityPercent: 48.0,
        windSpeedKmh: 10.0,
        rainfallForecast24hMm: 0.0,
      ),
    );

    final r = IrrigationResponse.fromJson(_build(_parcel(), m: drySnap));
    expect(r.decision.action, DecisionAction.irrigate);
    expect(r.decision.amountMm, greaterThanOrEqualTo(3.0));
    expect(r.decision.amountMm, lessThanOrEqualTo(35.0));
    final expectedVolumeM3 =
        ((r.decision.amountMm * 10000 / 1000.0) * 10).round() / 10.0;
    final expectedMin = (expectedVolumeM3 / 20.0 * 60).round();
    expect(r.decision.durationMinutes, expectedMin);
    expect(r.decision.startTime, '06:00');
    expect(r.decision.reason, contains('Toprağın nemi azaldı'));
    expect(r.decision.reason.contains('MLP'), isFalse);
  });

  test('30 cm sensör arızası (0 veya 60) otomatik tespit edilir ve filtrelenir',
      () {
    final faultySnap = TelemetrySnapshot(
      recordedAt: DateTime(2026, 7, 1, 6),
      isSimulated: true,
      appliedWaterMm: 18,
      rootZoneStorageGainMm: 13,
      readings: const [
        SoilMoistureReading(
          depthCm: 15,
          moistureBeforePercent: 26.0,
          moistureAfterPercent: 27.0,
          role: SensorRole.rootZone,
        ),
        SoilMoistureReading(
          depthCm: 30,
          moistureBeforePercent: 29.0,
          moistureAfterPercent: 60.0, // Arızalı 60% okuması!
          role: SensorRole.rootZone,
        ),
      ],
      weather: const WeatherReading(
        temperatureC: 31.0,
        humidityPercent: 45.0,
        windSpeedKmh: 10.0,
        rainfallForecast24hMm: 0.0,
      ),
    );

    final r = IrrigationResponse.fromJson(_build(_parcel(), m: faultySnap));
    // 60% sahte okumaya kanıp Bekle demez; 15 cm sensörle Sula kararını korur!
    expect(r.decision.action, DecisionAction.irrigate);
    expect(r.warnings.any((w) => w.contains('30 cm nem sensöründe arıza')),
        isTrue);
  });

  test('Tek karar merkezi üç bağlantı seçeneğine uygun çıktı üretir', () {
    final adv = IrrigationResponse.fromJson(
        _build(_parcel(mode: IntegrationMode.advisory)));
    final rel = IrrigationResponse.fromJson(
        _build(_parcel(mode: IntegrationMode.relay)));
    final sw = IrrigationResponse.fromJson(
        _build(_parcel(mode: IntegrationMode.software)));

    expect(adv.decision.action, DecisionAction.irrigate);
    expect(rel.decision.durationMinutes, adv.decision.durationMinutes);
    expect(sw.decision.amountMm, adv.decision.amountMm);

    expect(adv.executionPlan!.integrationMode, IntegrationMode.advisory);
    expect(adv.executionPlan!.smsPreview, contains('06:00'));
    expect(adv.executionPlan!.advisoryDirectives, isNotEmpty);

    expect(rel.executionPlan!.integrationMode, IntegrationMode.relay);
    expect(rel.executionPlan!.relayCommand!.gateState, RelayGateState.allow);
    expect(rel.executionPlan!.relayCommand!.maxAllowedMinutes,
        adv.decision.durationMinutes);

    expect(sw.executionPlan!.integrationMode, IntegrationMode.software);
    expect(sw.executionPlan!.softwareCommand!.commandType,
        SoftwareCommandType.scheduleRun);
    expect(sw.executionPlan!.softwareCommand!.payloadPreview,
        contains('06:00'));
  });

  test('Sensörsüz (0 sensör) tarlada manuel gözlemle karar üretilir',
      () async {
    final source = RandomSensorDataSource(random: math.Random(11));
    final p = _parcel(sensors: 0, depths: const [], organic: null);

    const dryWeather = WeatherReading(
      temperatureC: 30,
      humidityPercent: 40,
      windSpeedKmh: 9,
      rainfallForecast24hMm: 0,
    );
    final drySnap = TelemetrySnapshot(
      recordedAt: DateTime(2026, 7, 1),
      isSimulated: true,
      appliedWaterMm: 12,
      readings: const [],
      rootZoneStorageGainMm: 8,
      weather: dryWeather,
      manualObservation: const ManualObservation(soilFeel: SoilFeel.dry),
    );
    final rDry = IrrigationResponse.fromJson(_build(p, m: drySnap));
    expect(rDry.decision.action, DecisionAction.irrigate);
    expect(
        rDry.warnings.any((w) => w.contains('sensörü bağlı değil')), isTrue);

    final wetSnap = await source.fetchLatest(
      p,
      manualObservation: const ManualObservation(soilFeel: SoilFeel.wet),
    );
    expect(wetSnap.hasSoilSensors, isFalse);
    final rWet = IrrigationResponse.fromJson(_build(p, m: wetSnap));
    expect(rWet.decision.action, DecisionAction.stop);
  });

  test('Tarlaya özel öğrenme MLP baz dozunu tarla tepkisine göre kalibre eder',
      () {
    final baseResp = IrrigationResponse.fromJson(_build(_parcel()));
    var learning = const FieldLearningState();
    for (var i = 0; i < 3; i++) {
      learning = learning.recordCycle(
        recommendedDurationMin: baseResp.decision.durationMinutes,
        appliedDurationMin: baseResp.decision.durationMinutes,
        appliedWaterMm: baseResp.decision.amountMm,
        outcome: IrrigationOutcome.overIrrigatedLeached,
        recordedAt: DateTime(2026, 7, i + 1),
      );
    }

    expect(learning.completedCycles, 3);
    expect(learning.retentionCalibrationFactor, closeTo(0.85, 0.001));

    final calibrated = IrrigationResponse.fromJson(
      _build(_parcel(
          learning: learning, organic: null, sensors: 1, depths: [30])),
    );
    expect(
        calibrated.decision.amountMm, lessThan(baseResp.decision.amountMm));
    expect(calibrated.adaptiveLearning!.maturityStage,
        LearningMaturityStage.calibrating);
    expect(calibrated.decision.confidence, Confidence.medium);
  });

  test('Su dengesi: Kaçan = verilen - (toprakta kalan artış + tüketilen)', () {
    final p = _parcel(rootDepth: 30, depths: [15, 60]);
    const weather = WeatherReading(
      temperatureC: 28,
      humidityPercent: 45,
      windSpeedKmh: 10,
      rainfallForecast24hMm: 0,
    );
    final expectedEtc = TrainedMlIrrigationService.estimateCropEtMm(
      weather,
      p.crop,
      daySincePlanting: 31,
    );
    final snap = TelemetrySnapshot(
      recordedAt: DateTime(2026, 7, 1, 6),
      isSimulated: true,
      appliedWaterMm: 24.0,
      rootZoneStorageGainMm: 12.0,
      readings: const [
        SoilMoistureReading(
          depthCm: 15,
          moistureBeforePercent: 26,
          moistureAfterPercent: 28,
          role: SensorRole.rootZone,
        ),
        SoilMoistureReading(
          depthCm: 60,
          moistureBeforePercent: 36,
          moistureAfterPercent: 39.5,
          role: SensorRole.deepControl,
        ),
      ],
      weather: weather,
    );

    final r = IrrigationResponse.fromJson(_build(p, m: snap));
    final wb = r.waterBalance!;
    final expectedLeaching =
        ((24.0 - (12.0 + expectedEtc)) * 10).round() / 10;

    expect(wb.isSimulated, isTrue);
    expect(wb.appliedWaterMm, 24.0);
    expect(wb.soilStorageGainMm, 12.0);
    expect(wb.cropEvapotranspirationMm, expectedEtc);
    expect(wb.leachingLossMm, expectedLeaching);

    expect(wb.deepSensorCheck.hasDeepSensor, isTrue);
    expect(wb.deepSensorCheck.sensorDepthCm, 60);
    expect(wb.deepSensorCheck.leachingDetected, isTrue);
    expect(r.warnings.any((w) => w.contains('Derin sensörde')), isTrue);
  });

  test('Yarın yağış bekleniyorsa ve nem yeterliyse karar Bekle', () {
    final p = _parcel();
    final snap = TelemetrySnapshot(
      recordedAt: DateTime(2026, 7, 1),
      isSimulated: true,
      appliedWaterMm: 10,
      rootZoneStorageGainMm: 7,
      readings: const [
        SoilMoistureReading(
          depthCm: 15,
          moistureBeforePercent: 29.0,
          moistureAfterPercent: 30.5,
          role: SensorRole.rootZone,
        ),
        SoilMoistureReading(
          depthCm: 30,
          moistureBeforePercent: 31.0,
          moistureAfterPercent: 32.5,
          role: SensorRole.rootZone,
        ),
      ],
      weather: const WeatherReading(
        temperatureC: 24,
        humidityPercent: 72,
        windSpeedKmh: 8,
        rainfallForecast24hMm: 14,
      ),
    );
    final r = IrrigationResponse.fromJson(_build(p, m: snap));
    expect(r.decision.action, DecisionAction.wait);
    expect(r.decision.reason, contains('yağış'));
  });

  test('ML, 90 günlük sezon simülasyonunda temel çizgiden az su ve 0 stres üretir',
      () {
    final c = IrrigationResponse.fromJson(_build(_parcel())).comparison;
    expect(c.ml.totalWaterMm, lessThan(c.baseline.totalWaterMm));
    expect(c.ml.deepPercolationLossMm,
        lessThan(c.baseline.deepPercolationLossMm));
    expect(c.ml.stressDays, 0);
  });

  test('SeasonSimulator kumlu dahil tüm topraklarda eski usulden az su ve kaçak üretir',
      () {
    for (final soil in SoilTexture.values) {
      for (final gravel in [GravelLevel.none, GravelLevel.high]) {
        for (final scenario in ClimateScenario.values) {
          final sim = SeasonSimulator.simulate(
            _parcel(soil: soil, gravel: gravel),
            scenario: scenario,
          );
          expect(
            sim.mlWaterM3,
            lessThan(sim.baselineWaterM3),
            reason: 'Toprak=$soil, Çakıl=$gravel, Senaryo=$scenario',
          );
          expect(
            sim.mlDrainageM3,
            lessThan(sim.baselineDrainageM3),
            reason: 'Kaçak kontrolü: Toprak=$soil, Çakıl=$gravel',
          );
        }
      }
    }
  });

  test('Kumlu toprakta nem yüksekken Bekle der ve grafikte Sula sadece düşük nemde görünür',
      () {
    final sandParcel = _parcel(soil: SoilTexture.sand); // FC=%14, WP=%6, sınır=%10.8
    final highMoistureSnap = TelemetrySnapshot(
      recordedAt: DateTime(2026, 7, 1, 6),
      isSimulated: true,
      appliedWaterMm: 10,
      rootZoneStorageGainMm: 8,
      readings: const [
        SoilMoistureReading(
          depthCm: 15,
          moistureBeforePercent: 11.4,
          moistureAfterPercent: 11.1,
          role: SensorRole.rootZone,
        ),
        SoilMoistureReading(
          depthCm: 30,
          moistureBeforePercent: 13.4,
          moistureAfterPercent: 13.1,
          role: SensorRole.rootZone,
        ),
      ],
      weather: const WeatherReading(
        temperatureC: 29,
        humidityPercent: 50,
        windSpeedKmh: 9,
        rainfallForecast24hMm: 0,
      ),
    );

    final waitResp =
        IrrigationResponse.fromJson(_build(sandParcel, m: highMoistureSnap));
    expect(waitResp.decision.action, DecisionAction.wait);
    expect(waitResp.decision.amountMm, 0.0);

    final sim = SeasonSimulator.simulate(sandParcel);
    final window14 = sim.days.sublist(28, 42);
    final irrigatedDays = window14.where((d) => d.mlIrrigationMm > 0).toList();

    // 14 günde her gün mikro sulama yapmaz; anlamlı aralıklarla sular.
    expect(irrigatedDays.length, lessThanOrEqualTo(5));

    // Grafikte hiçbir "Sula" noktası üst sınır (%14 Tam tav) civarında olamaz;
    // yalnızca susuzluk sınırına (%10.8) yaklaşılan alt bölgede tetiklenir.
    for (var i = 0; i < sim.days.length; i++) {
      final pt = sim.days[i];
      if (pt.mlIrrigationMm > 0) {
        expect(
          pt.mlMoisturePct,
          lessThan(sim.fcPercent - 1.2),
          reason: '${pt.day}. günde nem yüksekken (${pt.mlMoisturePct}%) Sula denmemeli',
        );
        if (i + 1 < sim.days.length) {
          expect(
            sim.days[i + 1].mlMoisturePct,
            greaterThan(pt.mlMoisturePct),
            reason: '${pt.day}. gün sulandıktan sonra ertesi sabah nem yükselmeli',
          );
        }
      }
    }
  });

  test('7 hazır senaryo tarlası beklenen hava, çevrimdışı ve anomali kararlarını üretir',
      () {
    final now = DateTime(2026, 7, 15, 7);
    final scenarios = ScenarioPresets.buildStarterScenarioParcels(now: now);
    expect(scenarios.length, 7);

    IrrigationResponse evalScenario(String presetId) {
      final p = scenarios.firstWhere((e) => e.scenarioPreset == presetId);
      final snap = ScenarioPresets.snapshotForScenario(p, recordedAt: now);
      expect(snap, isNotNull);
      return IrrigationResponse.fromJson(
        TrainedMlIrrigationService.buildJson(
          IrrigationRequest(farmerId: 'demo', parcel: p, measurements: snap),
          now,
        ),
      );
    }

    // 1. Normal Sulama
    final rNormal = evalScenario(ScenarioPresets.normalIrrigate);
    expect(rNormal.decision.action, DecisionAction.irrigate);
    expect(rNormal.anomalies, isEmpty);

    // 2. Yağmurlu Hava
    final rRain = evalScenario(ScenarioPresets.rainWait);
    expect(rRain.decision.action, DecisionAction.wait);
    expect(rRain.anomalies, isEmpty);

    // 3. Boru Patlağı Anomalisi
    final rBurst = evalScenario(ScenarioPresets.pipeBurst);
    expect(
      rBurst.anomalies.any((a) => a.code == 'PIPE_LEAK_OR_CLOG' && a.isCritical),
      isTrue,
    );

    // 4. Açık Kalan Vana Anomalisi
    final rStuck = evalScenario(ScenarioPresets.stuckValve);
    expect(rStuck.decision.action, DecisionAction.stop);
    expect(
      rStuck.anomalies.any((a) => a.code == 'STUCK_OPEN_VALVE' && a.isCritical),
      isTrue,
    );

    // 5. Sensör Kopması Anomalisi
    final rFault = evalScenario(ScenarioPresets.sensorFault);
    expect(rFault.anomalies.any((a) => a.code == 'SENSOR_FAULT'), isTrue);

    // 6. İnternet Yok + Sıcak Şoku
    final rOffHeat = evalScenario(ScenarioPresets.offlineHeatwave);
    expect(rOffHeat.systemMode, SystemMode.offline);
    expect(rOffHeat.anomalies.any((a) => a.code == 'EXTREME_HEAT_SHOCK'), isTrue);

    // 7. Kaçak Su Girişi Anomalisi
    final rWet = evalScenario(ScenarioPresets.unexpectedWetting);
    expect(rWet.anomalies.any((a) => a.code == 'UNEXPECTED_WETTING'), isTrue);
  });
}
