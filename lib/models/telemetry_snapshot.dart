/// Sensörlerden, debimetreden, manuel gözlemden ve hava durumu servisinden gelen ölçümler.
///
/// TODO(GERCEK-VERI): Şu an bu model [RandomSensorDataSource] tarafından rastgele
/// dolduruluyor. Gerçek donanım / hava API'si bağlandığında aynı model gerçek
/// okumalarla doldurulacak; ekranlar ve karar akışı değişmeyecek.
library;

enum SensorRole {
  /// Kök bölgesi içindeki nem sensörü (toprakta kalan su artışını verir).
  rootZone('ROOT_ZONE', 'Kök bölgesi'),

  /// Kök derinliğinin altındaki nem sensörü (yalnızca "kaçtı mı" işareti verir).
  deepControl('DEEP_CONTROL', 'Kök altı kontrol');

  const SensorRole(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

/// Sensör bulunmayan tarlalarda çiftçinin elle yaptığı toprak nem kontrolü.
enum SoilFeel {
  dry('DRY', 'Kuru', 16.0),
  slightlyMoist('SLIGHTLY_MOIST', 'Hafif nemli', 25.0),
  moist('MOIST', 'Tavında (nemli)', 37.0),
  wet('WET', 'Islak / çamurlu', 44.0);

  const SoilFeel(this.apiValue, this.label, this.estimatedMoisturePercent);
  final String apiValue;
  final String label;
  final double estimatedMoisturePercent;
}

/// Sensörsüz (count=0) tarlalarda çiftçinin girdiği gözlem ve son sulama bilgisi.
class ManualObservation {
  const ManualObservation({
    this.soilFeel = SoilFeel.slightlyMoist,
    this.lastIrrigationDurationMinutes = 60,
    this.daysSinceLastIrrigation = 3,
  });

  final SoilFeel soilFeel;
  final int lastIrrigationDurationMinutes;
  final int daysSinceLastIrrigation;

  ManualObservation copyWith({
    SoilFeel? soilFeel,
    int? lastIrrigationDurationMinutes,
    int? daysSinceLastIrrigation,
  }) => ManualObservation(
    soilFeel: soilFeel ?? this.soilFeel,
    lastIrrigationDurationMinutes:
        lastIrrigationDurationMinutes ?? this.lastIrrigationDurationMinutes,
    daysSinceLastIrrigation:
        daysSinceLastIrrigation ?? this.daysSinceLastIrrigation,
  );

  Map<String, dynamic> toJson() => {
    'soil_feel': soilFeel.apiValue,
    'last_irrigation_duration_minutes': lastIrrigationDurationMinutes,
    'days_since_last_irrigation': daysSinceLastIrrigation,
  };
}

class SoilMoistureReading {
  const SoilMoistureReading({
    required this.depthCm,
    required this.moistureBeforePercent,
    required this.moistureAfterPercent,
    required this.role,
  });

  final int depthCm;
  final double moistureBeforePercent;
  final double moistureAfterPercent;
  final SensorRole role;

  double get deltaPercent =>
      ((moistureAfterPercent - moistureBeforePercent) * 10).round() / 10;

  Map<String, dynamic> toJson() => {
    'depth_cm': depthCm,
    'moisture_before_percent': moistureBeforePercent,
    'moisture_after_percent': moistureAfterPercent,
    'role': role.apiValue,
  };
}

class WeatherReading {
  const WeatherReading({
    required this.temperatureC,
    required this.humidityPercent,
    required this.windSpeedKmh,
    required this.rainfallForecast24hMm,
    this.isOfflineCached = false,
    this.weatherAgeDays = 0,
  });

  final double temperatureC;
  final double humidityPercent;
  final double windSpeedKmh;
  final double rainfallForecast24hMm;

  /// true ise internet kesiktir; hava verileri 1-3 gün önceki son önbellekten
  /// okunur ve LightGBM Offline (Model B) yağış tahmini olmadan çalışır.
  final bool isOfflineCached;
  final int weatherAgeDays;

  WeatherReading copyWith({
    double? temperatureC,
    double? humidityPercent,
    double? windSpeedKmh,
    double? rainfallForecast24hMm,
    bool? isOfflineCached,
    int? weatherAgeDays,
  }) =>
      WeatherReading(
        temperatureC: temperatureC ?? this.temperatureC,
        humidityPercent: humidityPercent ?? this.humidityPercent,
        windSpeedKmh: windSpeedKmh ?? this.windSpeedKmh,
        rainfallForecast24hMm:
            rainfallForecast24hMm ?? this.rainfallForecast24hMm,
        isOfflineCached: isOfflineCached ?? this.isOfflineCached,
        weatherAgeDays: weatherAgeDays ?? this.weatherAgeDays,
      );

  Map<String, dynamic> toJson() => {
    'temperature_c': temperatureC,
    'humidity_percent': humidityPercent,
    'wind_speed_kmh': windSpeedKmh,
    if (!isOfflineCached)
      'rainfall_forecast_24h_mm': rainfallForecast24hMm,
    if (isOfflineCached) 'is_offline_cached': true,
    if (weatherAgeDays > 0) 'weather_age_days': weatherAgeDays,
  };
}

class TelemetrySnapshot {
  const TelemetrySnapshot({
    required this.recordedAt,
    required this.isSimulated,
    required this.appliedWaterMm,
    required this.readings,
    required this.rootZoneStorageGainMm,
    required this.weather,
    this.manualObservation,
  });

  final DateTime recordedAt;

  /// true ise veriler rastgele üretilmiştir (henüz gerçek sensör bağlı değil).
  final bool isSimulated;

  /// Debimetreden ölçülen (veya son sulama süresinden hesaplanan) verilen su (mm).
  final double appliedWaterMm;

  /// Kurulu her sensör derinliğinden sulama öncesi/sonrası nem okumaları.
  final List<SoilMoistureReading> readings;

  /// Kök bölgesindeki nem sensörlerinden veya modelden hesaplanan toprakta kalan artış (mm).
  final double rootZoneStorageGainMm;

  /// Bitki tüketimi (ETc) ve karar hesabı için hava durumu verisi.
  final WeatherReading weather;

  /// Sensör olmayan (count=0) tarlalarda çiftçinin girdiği manuel gözlem.
  final ManualObservation? manualObservation;

  bool get hasSoilSensors => readings.isNotEmpty;

  TelemetrySnapshot copyWith({WeatherReading? weather}) => TelemetrySnapshot(
        recordedAt: recordedAt,
        isSimulated: isSimulated,
        appliedWaterMm: appliedWaterMm,
        readings: readings,
        rootZoneStorageGainMm: rootZoneStorageGainMm,
        weather: weather ?? this.weather,
        manualObservation: manualObservation,
      );

  /// Kök bölgesindeki güncel (sulama sonrası) ortalama nem (%).
  double get averageRootMoisturePercent {
    if (readings.isEmpty) {
      return manualObservation?.soilFeel.estimatedMoisturePercent ?? 0;
    }
    final rootReadings = readings
        .where((r) => r.role == SensorRole.rootZone)
        .toList();
    final list = rootReadings.isEmpty ? readings : rootReadings;
    if (list.isEmpty) return 0;
    final sum = list.fold<double>(0, (a, r) => a + r.moistureAfterPercent);
    return ((sum / list.length) * 10).round() / 10;
  }

  /// Kök derinliğinin altında konumlanmış kontrol sensörü (varsa en derini).
  SoilMoistureReading? get deepControlReading {
    final deep = readings
        .where((r) => r.role == SensorRole.deepControl)
        .toList();
    if (deep.isEmpty) return null;
    deep.sort((a, b) => b.depthCm.compareTo(a.depthCm));
    return deep.first;
  }

  Map<String, dynamic> toJson() => {
    'recorded_at': recordedAt.toIso8601String(),
    'is_simulated': isSimulated,
    'flowmeter_applied_water_mm': appliedWaterMm,
    'root_zone_storage_gain_mm': rootZoneStorageGainMm,
    'soil_moisture_readings': [for (final r in readings) r.toJson()],
    if (manualObservation != null)
      'manual_observation': manualObservation!.toJson(),
    'weather': weather.toJson(),
  };
}
