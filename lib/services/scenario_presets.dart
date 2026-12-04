import '../models/parcel_profile.dart';
import '../models/telemetry_snapshot.dart';

/// Uygulama ilk yüklendiğinde veya "Senaryo Tarlalarını Yükle" seçildiğinde
/// çiftçinin / test eden kişinin sürekli "Durumu Yenile"ye basmadan tüm olası
/// hava durumu, çevrimdışı çalışma ve anomali durumlarını tek dokunuşla
/// görebileceği sabit başlangıç senaryoları.
class ScenarioPresets {
  static const String normalIrrigate = 'normal_irrigate';
  static const String rainWait = 'rain_wait';
  static const String pipeBurst = 'pipe_burst';
  static const String stuckValve = 'stuck_valve';
  static const String sensorFault = 'sensor_fault';
  static const String offlineHeatwave = 'offline_heatwave';
  static const String unexpectedWetting = 'unexpected_wetting';

  static String? subtitleForPreset(String? preset) => switch (preset) {
        normalIrrigate => 'Hazır Senaryo: Toprak nemi azaldı, normal sulama günü',
        rainWait => 'Hazır Senaryo: Kuvvetli yağmur beklentisiyle su tasarrufu',
        pipeBurst => 'Hazır Senaryo: Vanadan su geçti ama toprak ıslanmadı',
        stuckValve => 'Hazır Senaryo: Toprak doygun olduğu halde vana açık kaldı',
        sensorFault => 'Hazır Senaryo: 30 cm sensör kablosu koptu (%0 okuma)',
        offlineHeatwave =>
          'Hazır Senaryo: Köyde internet yok + 38°C kavurucu sıcak şoku',
        unexpectedWetting =>
          'Hazır Senaryo: Vana kapalı ve yağmur yokken ani ıslanma',
        _ => null,
      };

  static List<ParcelProfile> buildStarterScenarioParcels({DateTime? now}) {
    final ref = now ?? DateTime.now();
    final planted38 = ref.subtract(const Duration(days: 38));
    final planted45 = ref.subtract(const Duration(days: 45));

    return [
      // 1. Normal Sulama Senaryosu
      ParcelProfile(
        id: 'scenario-normal-irrigate',
        name: 'Senaryo 1 · Normal Sulama',
        crop: Crop.tomato,
        plantingDate: planted38,
        region: Region.aegean,
        areaDekar: 15,
        soilTexture: SoilTexture.clayLoam,
        gravel: GravelLevel.none,
        organicMatterPercent: 2.3,
        rootDepthCm: 60,
        systemType: SystemType.drip,
        integrationMode: IntegrationMode.advisory,
        flowM3PerHour: 18,
        sensorCount: 2,
        sensorDepthsCm: const [15, 30],
        scenarioPreset: normalIrrigate,
      ),

      // 2. Yağmurlu Hava Beklentisi (Tasarruf İçin Bekle)
      ParcelProfile(
        id: 'scenario-rain-wait',
        name: 'Senaryo 2 · Yağmurlu Hava',
        crop: Crop.corn,
        plantingDate: planted45,
        region: Region.marmara,
        areaDekar: 20,
        soilTexture: SoilTexture.loam,
        gravel: GravelLevel.none,
        organicMatterPercent: 2.5,
        rootDepthCm: 90,
        systemType: SystemType.sprinkler,
        integrationMode: IntegrationMode.relay,
        flowM3PerHour: 24,
        sensorCount: 2,
        sensorDepthsCm: const [15, 45],
        scenarioPreset: rainWait,
      ),

      // 3. Kritik Anomali: Boru Patlağı / Tıkanıklık
      ParcelProfile(
        id: 'scenario-pipe-burst',
        name: 'Senaryo 3 · Boru Patlağı Anomalisi',
        crop: Crop.cotton,
        plantingDate: planted45,
        region: Region.southeasternAnatolia,
        areaDekar: 15,
        soilTexture: SoilTexture.clayLoam,
        gravel: GravelLevel.low,
        rootDepthCm: 90,
        systemType: SystemType.drip,
        integrationMode: IntegrationMode.relay,
        flowM3PerHour: 20,
        sensorCount: 2,
        sensorDepthsCm: const [15, 30],
        scenarioPreset: pipeBurst,
      ),

      // 4. Kritik Anomali: Açık Unutulan Vana / Taşma (ACİL DURDUR)
      ParcelProfile(
        id: 'scenario-stuck-valve',
        name: 'Senaryo 4 · Açık Kalan Vana',
        crop: Crop.tomato,
        plantingDate: planted38,
        region: Region.mediterranean,
        areaDekar: 12,
        soilTexture: SoilTexture.clayLoam,
        gravel: GravelLevel.none,
        rootDepthCm: 50,
        systemType: SystemType.drip,
        integrationMode: IntegrationMode.relay,
        flowM3PerHour: 16,
        sensorCount: 2,
        sensorDepthsCm: const [20, 65],
        scenarioPreset: stuckValve,
      ),

      // 5. Uyarı Anomalisi: 30 cm Sensör Kablo Kopması (%0 Okuma + Otomatik Onarım)
      ParcelProfile(
        id: 'scenario-sensor-fault',
        name: 'Senaryo 5 · Sensör Kopması',
        crop: Crop.pepper,
        plantingDate: planted38,
        region: Region.aegean,
        areaDekar: 10,
        soilTexture: SoilTexture.sandyLoam,
        gravel: GravelLevel.none,
        rootDepthCm: 50,
        systemType: SystemType.drip,
        integrationMode: IntegrationMode.advisory,
        flowM3PerHour: 14,
        sensorCount: 2,
        sensorDepthsCm: const [15, 30],
        scenarioPreset: sensorFault,
      ),

      // 6. Çevrimdışı (İnternet Yok) + Aşırı Sıcak Şoku
      ParcelProfile(
        id: 'scenario-offline-heatwave',
        name: 'Senaryo 6 · İnternet Yok & Sıcak Şoku',
        crop: Crop.wheat,
        plantingDate: planted45,
        region: Region.centralAnatolia,
        areaDekar: 25,
        soilTexture: SoilTexture.loam,
        gravel: GravelLevel.none,
        rootDepthCm: 100,
        systemType: SystemType.sprinkler,
        integrationMode: IntegrationMode.software,
        flowM3PerHour: 30,
        sensorCount: 2,
        sensorDepthsCm: const [15, 30],
        scenarioPreset: offlineHeatwave,
      ),

      // 7. Uyarı Anomalisi: Vana Kapalıyken Habersiz Su Girişi / Kaçak
      ParcelProfile(
        id: 'scenario-unexpected-wetting',
        name: 'Senaryo 7 · Kaçak Su Girişi',
        crop: Crop.corn,
        plantingDate: planted38,
        region: Region.mediterranean,
        areaDekar: 16,
        soilTexture: SoilTexture.loam,
        gravel: GravelLevel.none,
        rootDepthCm: 90,
        systemType: SystemType.floodSurface,
        integrationMode: IntegrationMode.advisory,
        flowM3PerHour: 28,
        sensorCount: 2,
        sensorDepthsCm: const [15, 30],
        scenarioPreset: unexpectedWetting,
      ),
    ];
  }

  /// Seçili parsel bir hazır senaryo tarlasıysa o senaryonun birebir telemetri
  /// verisini döndürür (her açılışta kararlı biçimde aynı senaryoyu gösterir).
  static TelemetrySnapshot? snapshotForScenario(
    ParcelProfile parcel, {
    DateTime? recordedAt,
  }) {
    final preset = parcel.scenarioPreset;
    if (preset == null) return null;
    final ts = recordedAt ?? DateTime(2026, 7, 15, 6, 30);

    return switch (preset) {
      normalIrrigate => TelemetrySnapshot(
          recordedAt: ts,
          isSimulated: true,
          appliedWaterMm: 16.0,
          rootZoneStorageGainMm: 11.5,
          readings: const [
            SoilMoistureReading(
              depthCm: 15,
              moistureBeforePercent: 25.0,
              moistureAfterPercent: 26.8,
              role: SensorRole.rootZone,
            ),
            SoilMoistureReading(
              depthCm: 30,
              moistureBeforePercent: 27.0,
              moistureAfterPercent: 28.8,
              role: SensorRole.rootZone,
            ),
          ],
          weather: const WeatherReading(
            temperatureC: 30.0,
            humidityPercent: 46.0,
            windSpeedKmh: 9.0,
            rainfallForecast24hMm: 0.0,
          ),
        ),
      rainWait => TelemetrySnapshot(
          recordedAt: ts,
          isSimulated: true,
          appliedWaterMm: 12.0,
          rootZoneStorageGainMm: 9.0,
          readings: const [
            SoilMoistureReading(
              depthCm: 15,
              moistureBeforePercent: 21.0,
              moistureAfterPercent: 23.5,
              role: SensorRole.rootZone,
            ),
            SoilMoistureReading(
              depthCm: 45,
              moistureBeforePercent: 23.0,
              moistureAfterPercent: 25.5,
              role: SensorRole.rootZone,
            ),
          ],
          weather: const WeatherReading(
            temperatureC: 22.5,
            humidityPercent: 78.0,
            windSpeedKmh: 12.0,
            rainfallForecast24hMm: 18.5,
          ),
        ),
      pipeBurst => TelemetrySnapshot(
          recordedAt: ts,
          isSimulated: true,
          // Vana sayacından 20 mm (30 ton!) su çıktı ama toprağa sadece 0.8 mm ulaştı!
          appliedWaterMm: 20.0,
          rootZoneStorageGainMm: 0.8,
          readings: const [
            SoilMoistureReading(
              depthCm: 15,
              moistureBeforePercent: 24.6,
              moistureAfterPercent: 24.9,
              role: SensorRole.rootZone,
            ),
            SoilMoistureReading(
              depthCm: 30,
              moistureBeforePercent: 26.5,
              moistureAfterPercent: 26.8,
              role: SensorRole.rootZone,
            ),
          ],
          weather: const WeatherReading(
            temperatureC: 31.5,
            humidityPercent: 40.0,
            windSpeedKmh: 10.0,
            rainfallForecast24hMm: 0.0,
          ),
        ),
      stuckValve => TelemetrySnapshot(
          recordedAt: ts,
          isSimulated: true,
          // Toprak tamamen doygun + 65 cm derin sensörde +%4.2 kaçak + 24 mm akış!
          appliedWaterMm: 24.0,
          rootZoneStorageGainMm: 6.0,
          readings: const [
            SoilMoistureReading(
              depthCm: 20,
              moistureBeforePercent: 33.5,
              moistureAfterPercent: 35.8,
              role: SensorRole.rootZone,
            ),
            SoilMoistureReading(
              depthCm: 65,
              moistureBeforePercent: 35.0,
              moistureAfterPercent: 39.2,
              role: SensorRole.deepControl,
            ),
          ],
          weather: const WeatherReading(
            temperatureC: 27.0,
            humidityPercent: 58.0,
            windSpeedKmh: 7.0,
            rainfallForecast24hMm: 0.0,
          ),
        ),
      sensorFault => TelemetrySnapshot(
          recordedAt: ts,
          isSimulated: true,
          appliedWaterMm: 14.0,
          rootZoneStorageGainMm: 9.8,
          readings: const [
            SoilMoistureReading(
              depthCm: 15,
              moistureBeforePercent: 14.0,
              moistureAfterPercent: 15.6,
              role: SensorRole.rootZone,
            ),
            SoilMoistureReading(
              depthCm: 30,
              moistureBeforePercent: 17.2,
              moistureAfterPercent: 0.0, // Kablo kopması -> %0.0!
              role: SensorRole.rootZone,
            ),
          ],
          weather: const WeatherReading(
            temperatureC: 29.5,
            humidityPercent: 44.0,
            windSpeedKmh: 8.0,
            rainfallForecast24hMm: 0.0,
          ),
        ),
      offlineHeatwave => TelemetrySnapshot(
          recordedAt: ts,
          isSimulated: true,
          appliedWaterMm: 15.0,
          rootZoneStorageGainMm: 10.5,
          readings: const [
            SoilMoistureReading(
              depthCm: 15,
              moistureBeforePercent: 25.4,
              moistureAfterPercent: 18.8, // 1 günde -%6.6 sert kuruma!
              role: SensorRole.rootZone,
            ),
            SoilMoistureReading(
              depthCm: 30,
              moistureBeforePercent: 26.8,
              moistureAfterPercent: 20.6,
              role: SensorRole.rootZone,
            ),
          ],
          weather: const WeatherReading(
            temperatureC: 38.0,
            humidityPercent: 22.0,
            windSpeedKmh: 19.0,
            rainfallForecast24hMm: 0.0,
            isOfflineCached: true,
            weatherAgeDays: 2,
          ),
        ),
      unexpectedWetting => TelemetrySnapshot(
          recordedAt: ts,
          isSimulated: true,
          // Vana tamamen kapalı (0 mm) ve yağmur yok ama nem +%8.2 fırlamış!
          appliedWaterMm: 0.0,
          rootZoneStorageGainMm: 12.0,
          readings: const [
            SoilMoistureReading(
              depthCm: 15,
              moistureBeforePercent: 20.2,
              moistureAfterPercent: 28.4,
              role: SensorRole.rootZone,
            ),
            SoilMoistureReading(
              depthCm: 30,
              moistureBeforePercent: 22.0,
              moistureAfterPercent: 29.5,
              role: SensorRole.rootZone,
            ),
          ],
          weather: const WeatherReading(
            temperatureC: 28.0,
            humidityPercent: 48.0,
            windSpeedKmh: 7.0,
            rainfallForecast24hMm: 0.0,
          ),
        ),
      _ => null,
    };
  }
}
