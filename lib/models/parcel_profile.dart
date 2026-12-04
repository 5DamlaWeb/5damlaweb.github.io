/// Parsel kurulum formunda bir kez girilen bilgiler ve tarlaya özel öğrenme geçmişi.
/// `apiValue` alanları shared-schemas/irrigation-request.json içindeki enum değerleridir.
library;

enum Crop {
  tomato('TOMATO', 'Domates', 60),
  pepper('PEPPER', 'Biber', 50),
  corn('CORN', 'Mısır', 90),
  cotton('COTTON', 'Pamuk', 90),
  wheat('WHEAT', 'Buğday', 100);

  const Crop(this.apiValue, this.label, this.defaultRootDepthCm);
  final String apiValue;
  final String label;

  /// Ürün seçilince kök derinliği alanına otomatik yazılır (kullanıcı değiştirebilir).
  final int defaultRootDepthCm;
}

enum Region {
  mediterranean('MEDITERRANEAN', 'Akdeniz'),
  aegean('AEGEAN', 'Ege'),
  marmara('MARMARA', 'Marmara'),
  centralAnatolia('CENTRAL_ANATOLIA', 'İç Anadolu'),
  blackSea('BLACK_SEA', 'Karadeniz'),
  easternAnatolia('EASTERN_ANATOLIA', 'Doğu Anadolu'),
  southeasternAnatolia('SOUTHEASTERN_ANATOLIA', 'Güneydoğu Anadolu');

  const Region(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

enum SoilTexture {
  sand('SAND', 'Kumlu'),
  loamySand('LOAMY_SAND', 'Tınlı kum'),
  sandyLoam('SANDY_LOAM', 'Kumlu tın'),
  loam('LOAM', 'Tın'),
  siltLoam('SILT_LOAM', 'Siltli tın'),
  clayLoam('CLAY_LOAM', 'Killi tın'),
  clay('CLAY', 'Killi');

  const SoilTexture(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

enum GravelLevel {
  none('NONE', 'Yok'),
  low('LOW', 'Az'),
  medium('MEDIUM', 'Orta'),
  high('HIGH', 'Çok');

  const GravelLevel(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

enum SystemType {
  drip('DRIP', 'Damla'),
  sprinkler('SPRINKLER', 'Yağmurlama'),
  floodSurface('FLOOD_SURFACE', 'Sistem yok (Salma)'),
  // Şemada var ama formda sunulmuyor.
  centerPivot('CENTER_PIVOT', 'Merkezi pivot'),
  other('OTHER', 'Diğer');

  const SystemType(this.apiValue, this.label);
  final String apiValue;
  final String label;

  /// Parsel formunda gösterilen seçenekler.
  static const formOptions = [drip, sprinkler, floodSurface];
}

/// Tek karar merkezinin çiftçinin mevcut altyapısına bağlanma seçeneği.
enum IntegrationMode {
  advisory(
    'ADVISORY',
    'Elle sulama (telefona bildirim)',
    'Elle Sulama',
    'Mevcut vananıza dokunulmaz. Telefonunuza ne zaman ve kaç dakika sulayacağınız açıkça yazılır; vanayı siz açıp kapatırsınız.',
  ),
  relay(
    'RELAY',
    'Röle kutusu (otomatik izin / engel)',
    'Röle Kutusu',
    'Mevcut zamanlayıcınız çalışmaya devam eder. Elektrik hattındaki kutumuz toprağın durumuna göre suya izin verir veya boşa akmasını keser.',
  ),
  software(
    'SOFTWARE',
    'Otomasyon bağlantısı (hazır sistem)',
    'Otomasyon',
    'Tarlanızdaki mevcut otomasyon sistemine sulama saati ve süresi doğrudan iletilir.',
  );

  const IntegrationMode(
    this.apiValue,
    this.label,
    this.shortLabel,
    this.description,
  );

  final String apiValue;
  final String label;
  final String shortLabel;
  final String description;

  static IntegrationMode fromApi(String v) =>
      values.firstWhere((e) => e.apiValue == v, orElse: () => advisory);
}

/// Vana sayacı (debimetre) ve toprak sensörlerinden otomatik belirlenen sulama sonucu.
enum IrrigationOutcome {
  optimal('OPTIMAL', 'Su kökte tutuldu (ideal)'),
  underIrrigated('UNDER_IRRIGATED', 'Az geldi (kuru kaldı)'),
  overIrrigatedLeached(
    'OVER_IRRIGATED_LEACHED',
    'Fazla geldi (derine sızdı)',
  );

  const IrrigationOutcome(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static IrrigationOutcome fromApi(String v) =>
      values.firstWhere((e) => e.apiValue == v, orElse: () => optimal);
}

/// O günkü öneri, uygulanan sulama ve çıkan sonucun eğitim kaydı.
class DailyTrainingLog {
  const DailyTrainingLog({
    required this.date,
    required this.recommendedDurationMin,
    required this.appliedDurationMin,
    required this.appliedWaterMm,
    required this.outcome,
  });

  final DateTime date;
  final int recommendedDurationMin;
  final int appliedDurationMin;
  final double appliedWaterMm;
  final IrrigationOutcome outcome;

  Map<String, dynamic> toJson() => {
        'date': date.toIso8601String(),
        'recommendedDurationMin': recommendedDurationMin,
        'appliedDurationMin': appliedDurationMin,
        'appliedWaterMm': appliedWaterMm,
        'outcome': outcome.name,
      };

  Map<String, dynamic> toApiJson() => {
        'date': date.toIso8601String(),
        'recommended_duration_min': recommendedDurationMin,
        'applied_duration_min': appliedDurationMin,
        'applied_water_mm': appliedWaterMm,
        'observed_outcome': outcome.apiValue,
      };

  factory DailyTrainingLog.fromJson(Map<String, dynamic> j) => DailyTrainingLog(
        date: DateTime.parse(j['date'] as String),
        recommendedDurationMin: (j['recommendedDurationMin'] as num).toInt(),
        appliedDurationMin: (j['appliedDurationMin'] as num).toInt(),
        appliedWaterMm: (j['appliedWaterMm'] as num).toDouble(),
        outcome: IrrigationOutcome.values.byName(j['outcome'] as String),
      );
}

/// Tarlaya özel kendi kendini eğitme (adaptif kalibrasyon) durumu.
class FieldLearningState {
  const FieldLearningState({
    this.completedCycles = 0,
    this.retentionCalibrationFactor = 1.0,
    this.recentLogs = const [],
  });

  final int completedCycles;

  /// 1.0 = başlangıç genel modeli. <1.0 tarla suyu hızlı sızdırıyor (doz azaltılır),
  /// >1.0 tarlanın su kaybı/ihtiyacı başlangıç modelinden yüksek (doz artırılır).
  final double retentionCalibrationFactor;
  final List<DailyTrainingLog> recentLogs;

  /// Günlük uygulama verisiyle tarlaya özel kalibrasyon katsayısını günceller.
  FieldLearningState recordCycle({
    required int recommendedDurationMin,
    required int appliedDurationMin,
    required double appliedWaterMm,
    required IrrigationOutcome outcome,
    DateTime? recordedAt,
  }) {
    final ratio = recommendedDurationMin > 0
        ? appliedDurationMin / recommendedDurationMin
        : 1.0;

    final double delta = switch (outcome) {
      // Önerilen veya daha az su verilmesine rağmen sızma olduysa tarla suyu
      // beklenenden hızlı kaçırıyor demektir; daha güçlü düzeltme yapılır.
      IrrigationOutcome.overIrrigatedLeached => ratio > 1.15 ? -0.02 : -0.05,
      // Önerilen tam süre uygulanmasına rağmen kuru kaldıysa doz artırılır.
      IrrigationOutcome.underIrrigated => ratio < 0.85 ? 0.01 : 0.05,
      // Tam kararında sonuç alındıysa mevcut öğrenilen katsayı korunur.
      IrrigationOutcome.optimal => 0.0,
    };

    final nextFactor =
        (((retentionCalibrationFactor + delta).clamp(0.75, 1.30)) * 100)
                .round() /
            100;

    final log = DailyTrainingLog(
      date: recordedAt ?? DateTime.now(),
      recommendedDurationMin: recommendedDurationMin,
      appliedDurationMin: appliedDurationMin,
      appliedWaterMm: appliedWaterMm,
      outcome: outcome,
    );

    final updatedLogs = [...recentLogs, log];
    final trimmed = updatedLogs.length > 14
        ? updatedLogs.sublist(updatedLogs.length - 14)
        : updatedLogs;

    return FieldLearningState(
      completedCycles: completedCycles + 1,
      retentionCalibrationFactor: nextFactor,
      recentLogs: trimmed,
    );
  }

  Map<String, dynamic> toJson() => {
        'completedCycles': completedCycles,
        'retentionCalibrationFactor': retentionCalibrationFactor,
        'recentLogs': [for (final l in recentLogs) l.toJson()],
      };

  Map<String, dynamic> toApiJson() => {
        'completed_cycles': completedCycles,
        'retention_calibration_factor': retentionCalibrationFactor,
        'recent_logs': [for (final l in recentLogs) l.toApiJson()],
      };

  factory FieldLearningState.fromJson(Map<String, dynamic> j) =>
      FieldLearningState(
        completedCycles: (j['completedCycles'] as num?)?.toInt() ?? 0,
        retentionCalibrationFactor:
            (j['retentionCalibrationFactor'] as num?)?.toDouble() ?? 1.0,
        recentLogs: [
          for (final item in (j['recentLogs'] as List? ?? const []))
            DailyTrainingLog.fromJson(item as Map<String, dynamic>),
        ],
      );
}

const sensorDepthOptionsCm = [15, 30, 45, 60];

class ParcelProfile {
  const ParcelProfile({
    this.id = 'parcel-1',
    this.name = 'Ana Tarla',
    required this.crop,
    required this.plantingDate,
    required this.region,
    required this.areaDekar,
    this.parcelCount,
    this.perParcelDekar,
    required this.soilTexture,
    required this.gravel,
    this.organicMatterPercent,
    this.salinityEc,
    required this.rootDepthCm,
    required this.systemType,
    this.integrationMode = IntegrationMode.advisory,
    required this.flowM3PerHour,
    required this.sensorCount,
    required this.sensorDepthsCm,
    this.learningState = const FieldLearningState(),
    this.hourlyPumpCostTl,
    this.scenarioPreset,
  });

  /// Tarlanın benzersiz kimliği (`shared-schemas` içindeki `field_id`).
  final String id;

  /// Kullanıcının tarlalarını ayırt etmek için verdiği ad (örn. "Dere Kenarı").
  final String name;

  final Crop crop;
  final DateTime plantingDate;
  final Region region;

  /// Toplam alan (dekar). "Parsel sayısı × dekar" girildiyse çarpımdır.
  final double areaDekar;

  /// Yalnızca kullanıcı "parsel sayısı × her parselin alanı" yöntemini seçtiyse dolu.
  final int? parcelCount;
  final double? perParcelDekar;

  final SoilTexture soilTexture;
  final GravelLevel gravel;
  final double? organicMatterPercent;
  final double? salinityEc; // dS/m
  final double rootDepthCm;

  final SystemType systemType;
  final IntegrationMode integrationMode;
  final double flowM3PerHour;

  /// 0 ise sensörsüz (manuel gözlem + hava + toprak modeli); 1-3 ise sensör paketi var.
  final int sensorCount;
  final List<int> sensorDepthsCm;

  final FieldLearningState learningState;

  /// İsteğe bağlı: 1 saatlik pompa elektrik/mazot gideri (TL). Tasarruf ekranında
  /// tahmini TL kazancı göstermek için kullanılır.
  final double? hourlyPumpCostTl;

  /// Hazır örnek senaryo kimliği (örn. `pipe_burst`, `rain_wait`). Null ise normal tarla.
  final String? scenarioPreset;

  double get areaM2 => areaDekar * 1000; // 1 dekar = 1000 m²

  /// Demo / deneme amaçlı hazır örnek tarla oluşturur (istendiğinde silinebilir).
  factory ParcelProfile.sampleDemo({int index = 1}) {
    final now = DateTime.now();
    return ParcelProfile(
      id: 'sample-${now.microsecondsSinceEpoch}',
      name: index <= 1 ? 'Örnek Domates Tarlası' : 'Örnek Tarla $index',
      crop: Crop.tomato,
      plantingDate: now.subtract(const Duration(days: 35)),
      region: Region.aegean,
      areaDekar: 15,
      soilTexture: SoilTexture.clayLoam,
      gravel: GravelLevel.low,
      organicMatterPercent: 2.2,
      rootDepthCm: 60,
      systemType: SystemType.drip,
      integrationMode: IntegrationMode.advisory,
      flowM3PerHour: 18,
      sensorCount: 2,
      sensorDepthsCm: const [15, 30],
    );
  }

  ParcelProfile copyWith({
    String? id,
    String? name,
    IntegrationMode? integrationMode,
    FieldLearningState? learningState,
    double? hourlyPumpCostTl,
    bool clearHourlyPumpCost = false,
    String? scenarioPreset,
  }) =>
      ParcelProfile(
        id: id ?? this.id,
        name: name ?? this.name,
        crop: crop,
        plantingDate: plantingDate,
        region: region,
        areaDekar: areaDekar,
        parcelCount: parcelCount,
        perParcelDekar: perParcelDekar,
        soilTexture: soilTexture,
        gravel: gravel,
        organicMatterPercent: organicMatterPercent,
        salinityEc: salinityEc,
        rootDepthCm: rootDepthCm,
        systemType: systemType,
        integrationMode: integrationMode ?? this.integrationMode,
        flowM3PerHour: flowM3PerHour,
        sensorCount: sensorCount,
        sensorDepthsCm: sensorDepthsCm,
        learningState: learningState ?? this.learningState,
        hourlyPumpCostTl: clearHourlyPumpCost
            ? null
            : (hourlyPumpCostTl ?? this.hourlyPumpCostTl),
        scenarioPreset: scenarioPreset ?? this.scenarioPreset,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'crop': crop.name,
        'plantingDate': plantingDate.toIso8601String(),
        'region': region.name,
        'areaDekar': areaDekar,
        'parcelCount': parcelCount,
        'perParcelDekar': perParcelDekar,
        'soilTexture': soilTexture.name,
        'gravel': gravel.name,
        'organicMatterPercent': organicMatterPercent,
        'salinityEc': salinityEc,
        'rootDepthCm': rootDepthCm,
        'systemType': systemType.name,
        'integrationMode': integrationMode.name,
        'flowM3PerHour': flowM3PerHour,
        'sensorCount': sensorCount,
        'sensorDepthsCm': sensorDepthsCm,
        'learningState': learningState.toJson(),
        'hourlyPumpCostTl': hourlyPumpCostTl,
        'scenarioPreset': scenarioPreset,
      };

  factory ParcelProfile.fromJson(Map<String, dynamic> j) {
    final crop = Crop.values.byName(j['crop'] as String);
    final rawName = (j['name'] as String?)?.trim();
    return ParcelProfile(
      id: (j['id'] as String?) ?? 'parcel-1',
      name: (rawName != null && rawName.isNotEmpty)
          ? rawName
          : '${crop.label} Tarlası',
      crop: crop,
      plantingDate: DateTime.parse(j['plantingDate'] as String),
      region: Region.values.byName(j['region'] as String),
      areaDekar: (j['areaDekar'] as num).toDouble(),
      parcelCount: (j['parcelCount'] as num?)?.toInt(),
      perParcelDekar: (j['perParcelDekar'] as num?)?.toDouble(),
      soilTexture: SoilTexture.values.byName(j['soilTexture'] as String),
      gravel: GravelLevel.values.byName(j['gravel'] as String),
      organicMatterPercent: (j['organicMatterPercent'] as num?)?.toDouble(),
      salinityEc: (j['salinityEc'] as num?)?.toDouble(),
      rootDepthCm: (j['rootDepthCm'] as num).toDouble(),
      systemType: SystemType.values.byName(j['systemType'] as String),
      integrationMode: j['integrationMode'] != null
          ? IntegrationMode.values.byName(j['integrationMode'] as String)
          : IntegrationMode.advisory,
      flowM3PerHour: (j['flowM3PerHour'] as num).toDouble(),
      sensorCount: (j['sensorCount'] as num).toInt(),
      sensorDepthsCm: List<int>.from(j['sensorDepthsCm'] as List),
      learningState: j['learningState'] != null
          ? FieldLearningState.fromJson(
              j['learningState'] as Map<String, dynamic>,
            )
          : const FieldLearningState(),
      hourlyPumpCostTl: (j['hourlyPumpCostTl'] as num?)?.toDouble(),
      scenarioPreset: j['scenarioPreset'] as String?,
    );
  }
}
