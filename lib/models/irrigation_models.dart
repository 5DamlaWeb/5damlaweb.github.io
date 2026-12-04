/// shared-schemas/irrigation-request.json ve irrigation-response.json ile uyumlu modeller.
library;

import 'parcel_profile.dart';
import 'telemetry_snapshot.dart';

// ---------------------------------------------------------------- İstek

class IrrigationRequest {
  const IrrigationRequest({
    required this.farmerId,
    required this.parcel,
    this.measurements,
  });

  final String farmerId;
  final ParcelProfile parcel;

  /// Debimetre, toprak nemi sensörleri (veya manuel gözlem) ve hava verisi.
  /// TODO(GERCEK-VERI): Şimdilik rastgele üretilen [TelemetrySnapshot] gönderilir.
  final TelemetrySnapshot? measurements;

  SystemType get systemType => parcel.systemType;

  bool get isSandy => const {
        SoilTexture.sand,
        SoilTexture.loamySand,
        SoilTexture.sandyLoam,
      }.contains(parcel.soilTexture);

  bool get isClay => const {
        SoilTexture.clay,
        SoilTexture.clayLoam,
      }.contains(parcel.soilTexture);

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() {
    final p = parcel;
    return {
      'farmer_id': farmerId,
      'field_id': p.id,
      'crop_type': p.crop.apiValue,
      'planting_date': _date(p.plantingDate),
      'region': p.region.apiValue,
      if (p.parcelCount != null) 'parcel_count': p.parcelCount,
      'soil_type': p.soilTexture.apiValue,
      'soil_details': {
        'gravel_content': p.gravel.apiValue,
        if (p.organicMatterPercent != null)
          'organic_matter_percent': p.organicMatterPercent,
        if (p.salinityEc != null) 'salinity_ec_ds_m': p.salinityEc,
        'root_depth_cm': p.rootDepthCm,
      },
      'existing_system': {
        'system_type': p.systemType.apiValue,
        'integration_mode': p.integrationMode.apiValue,
        'coverage_area_m2': p.areaM2,
        'water_flow_rate_l_per_h': p.flowM3PerHour * 1000,
      },
      'sensors': {
        'count': p.sensorCount,
        'depths_cm': p.sensorDepthsCm,
      },
      if (measurements != null) 'measurements': measurements!.toJson(),
      'field_learning': p.learningState.toApiJson(),
    };
  }
}

// ---------------------------------------------------------------- Yanıt

enum DecisionAction {
  irrigate('IRRIGATE', 'Sula'),
  wait('WAIT', 'Bekle'),
  stop('STOP', 'Durdur');

  const DecisionAction(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static DecisionAction fromApi(String v) =>
      values.firstWhere((e) => e.apiValue == v);
}

enum Confidence {
  high('HIGH', 'Yüksek'),
  medium('MEDIUM', 'Orta'),
  low('LOW', 'Düşük');

  const Confidence(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static Confidence fromApi(String v) =>
      values.firstWhere((e) => e.apiValue == v);
}

enum SystemMode {
  online('ONLINE', 'Çevrimiçi'),
  offline('OFFLINE', 'Çevrimdışı'),
  safeMode('SAFE_MODE', 'Güvenlik modu');

  const SystemMode(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static SystemMode fromApi(String v) =>
      values.firstWhere((e) => e.apiValue == v);
}

class IrrigationDecision {
  const IrrigationDecision({
    required this.action,
    required this.amountMm,
    required this.durationMinutes,
    this.startTime,
    required this.reason,
    required this.confidence,
  });

  final DecisionAction action;
  final double amountMm;
  final int durationMinutes;

  /// IRRIGATE: başlangıç saati. WAIT: yeniden değerlendirme saati. STOP: null.
  final String? startTime;
  final String reason;
  final Confidence confidence;

  factory IrrigationDecision.fromJson(Map<String, dynamic> json) =>
      IrrigationDecision(
        action: DecisionAction.fromApi(json['action'] as String),
        amountMm: (json['amount_mm'] as num).toDouble(),
        durationMinutes: (json['duration_minutes'] as num).toInt(),
        startTime: json['start_time'] as String?,
        reason: json['reason'] as String,
        confidence: Confidence.fromApi(json['confidence'] as String),
      );
}

// ------------------------------------------------ Entegrasyon Çıktısı (3 Mod)

enum RelayGateState {
  allow('ALLOW', 'İZİN VER (Hat Açık)'),
  block('BLOCK', 'KES / ENGELLE (Hat Kapalı)');

  const RelayGateState(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static RelayGateState fromApi(String v) =>
      values.firstWhere((e) => e.apiValue == v, orElse: () => block);
}

class RelayCommand {
  const RelayCommand({
    required this.gateState,
    this.maxAllowedMinutes,
    required this.statusNote,
  });

  final RelayGateState gateState;
  final int? maxAllowedMinutes;
  final String statusNote;

  factory RelayCommand.fromJson(Map<String, dynamic> json) => RelayCommand(
        gateState: RelayGateState.fromApi(json['gate_state'] as String),
        maxAllowedMinutes: (json['max_allowed_minutes'] as num?)?.toInt(),
        statusNote: json['status_note'] as String,
      );
}

enum SoftwareCommandType {
  scheduleRun('SCHEDULE_RUN', 'Sulama Programla'),
  holdProgram('HOLD_PROGRAM', 'Programı Beklet'),
  emergencyStop('EMERGENCY_STOP', 'Acil Durdur');

  const SoftwareCommandType(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static SoftwareCommandType fromApi(String v) =>
      values.firstWhere((e) => e.apiValue == v, orElse: () => holdProgram);
}

class SoftwareCommand {
  const SoftwareCommand({
    required this.commandType,
    this.scheduledStart,
    required this.durationMinutes,
    required this.targetAmountMm,
    required this.payloadPreview,
  });

  final SoftwareCommandType commandType;
  final String? scheduledStart;
  final int durationMinutes;
  final double targetAmountMm;
  final String payloadPreview;

  factory SoftwareCommand.fromJson(Map<String, dynamic> json) =>
      SoftwareCommand(
        commandType: SoftwareCommandType.fromApi(json['command_type'] as String),
        scheduledStart: json['scheduled_start'] as String?,
        durationMinutes: (json['duration_minutes'] as num).toInt(),
        targetAmountMm: (json['target_amount_mm'] as num).toDouble(),
        payloadPreview: json['payload_preview'] as String,
      );
}

/// Tek karar merkezinden çıkan kararın Tavsiye / Röle / Yazılım seçeneklerine dönüşümü.
class ExecutionPlan {
  const ExecutionPlan({
    required this.integrationMode,
    required this.summaryTitle,
    this.smsPreview,
    this.advisoryDirectives = const [],
    this.relayCommand,
    this.softwareCommand,
  });

  final IntegrationMode integrationMode;
  final String summaryTitle;
  final String? smsPreview;
  final List<String> advisoryDirectives;
  final RelayCommand? relayCommand;
  final SoftwareCommand? softwareCommand;

  factory ExecutionPlan.fromJson(Map<String, dynamic> json) => ExecutionPlan(
        integrationMode:
            IntegrationMode.fromApi(json['integration_mode'] as String),
        summaryTitle: json['summary_title'] as String,
        smsPreview: json['sms_preview'] as String?,
        advisoryDirectives:
            List<String>.from(json['advisory_directives'] as List? ?? const []),
        relayCommand: json['relay_command'] == null
            ? null
            : RelayCommand.fromJson(
                json['relay_command'] as Map<String, dynamic>),
        softwareCommand: json['software_command'] == null
            ? null
            : SoftwareCommand.fromJson(
                json['software_command'] as Map<String, dynamic>),
      );
}

// ------------------------------------------------ Tarlaya Özel Öğrenme Durumu

enum LearningMaturityStage {
  initialGeneral('INITIAL_GENERAL_MODEL', 'Başlangıç modeli'),
  calibrating('CALIBRATING', 'Tarlaya uyum sağlıyor'),
  fieldSpecialized('FIELD_SPECIALIZED', 'Tarlaya özel eğitildi');

  const LearningMaturityStage(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static LearningMaturityStage fromApi(String v) =>
      values.firstWhere((e) => e.apiValue == v, orElse: () => initialGeneral);
}

class AdaptiveLearningStatus {
  const AdaptiveLearningStatus({
    required this.completedCycles,
    required this.maturityStage,
    required this.calibrationProgressPercent,
    required this.retentionCalibrationFactor,
    required this.learnedInsight,
    required this.nextTrainingStep,
  });

  final int completedCycles;
  final LearningMaturityStage maturityStage;
  final int calibrationProgressPercent;
  final double retentionCalibrationFactor;
  final String learnedInsight;
  final String nextTrainingStep;

  factory AdaptiveLearningStatus.fromJson(Map<String, dynamic> json) =>
      AdaptiveLearningStatus(
        completedCycles: (json['completed_cycles'] as num).toInt(),
        maturityStage:
            LearningMaturityStage.fromApi(json['maturity_stage'] as String),
        calibrationProgressPercent:
            (json['calibration_progress_percent'] as num).toInt(),
        retentionCalibrationFactor:
            (json['retention_calibration_factor'] as num).toDouble(),
        learnedInsight: json['learned_insight'] as String,
        nextTrainingStep: json['next_training_step'] as String,
      );
}

// ------------------------------------------------ Su dengesi & derin sensör

/// Kök bölgesinin altındaki sensörle "kaçtı mı" kontrolü (ek işaret).
/// Miktar ölçmez, yalnızca suyun kök bölgesinin altına geçip geçmediğini bildirir.
class DeepSensorCheck {
  const DeepSensorCheck({
    required this.hasDeepSensor,
    this.sensorDepthCm,
    this.moistureDeltaPercent,
    this.leachingDetected,
  });

  final bool hasDeepSensor;
  final int? sensorDepthCm;
  final double? moistureDeltaPercent;
  final bool? leachingDetected;

  factory DeepSensorCheck.fromJson(Map<String, dynamic> json) =>
      DeepSensorCheck(
        hasDeepSensor: json['has_deep_sensor'] as bool,
        sensorDepthCm: (json['sensor_depth_cm'] as num?)?.toInt(),
        moistureDeltaPercent:
            (json['moisture_delta_percent'] as num?)?.toDouble(),
        leachingDetected: json['leaching_detected'] as bool?,
      );
}

/// Su dengesi: Kaçan = verilen su − (toprakta kalan artış + bitkinin tükettiği)
class WaterBalance {
  const WaterBalance({
    required this.isSimulated,
    required this.appliedWaterMm,
    required this.soilStorageGainMm,
    required this.cropEvapotranspirationMm,
    required this.leachingLossMm,
    required this.deepSensorCheck,
  });

  final bool isSimulated;
  final double appliedWaterMm;
  final double soilStorageGainMm;
  final double cropEvapotranspirationMm;
  final double leachingLossMm;
  final DeepSensorCheck deepSensorCheck;

  factory WaterBalance.fromJson(Map<String, dynamic> json) => WaterBalance(
        isSimulated: (json['is_simulated'] as bool?) ?? false,
        appliedWaterMm: (json['applied_water_mm'] as num).toDouble(),
        soilStorageGainMm: (json['soil_storage_gain_mm'] as num).toDouble(),
        cropEvapotranspirationMm:
            (json['crop_evapotranspiration_mm'] as num).toDouble(),
        leachingLossMm: (json['leaching_loss_mm'] as num).toDouble(),
        deepSensorCheck: DeepSensorCheck.fromJson(
            json['deep_sensor_check'] as Map<String, dynamic>),
      );
}

class ScenarioMetrics {
  const ScenarioMetrics({
    required this.totalWaterMm,
    required this.deepPercolationLossMm,
    required this.stressDays,
  });

  final double totalWaterMm;
  final double deepPercolationLossMm;
  final int stressDays;

  factory ScenarioMetrics.fromJson(Map<String, dynamic> json) =>
      ScenarioMetrics(
        totalWaterMm: (json['total_water_mm'] as num).toDouble(),
        deepPercolationLossMm:
            (json['deep_percolation_loss_mm'] as num).toDouble(),
        stressDays: (json['stress_days'] as num).toInt(),
      );
}

class Comparison {
  const Comparison({
    this.periodDays,
    required this.baseline,
    required this.ml,
  });

  final int? periodDays;
  final ScenarioMetrics baseline;
  final ScenarioMetrics ml;

  factory Comparison.fromJson(Map<String, dynamic> json) => Comparison(
        periodDays: (json['period_days'] as num?)?.toInt(),
        baseline:
            ScenarioMetrics.fromJson(json['baseline'] as Map<String, dynamic>),
        ml: ScenarioMetrics.fromJson(json['ml'] as Map<String, dynamic>),
      );
}

class AlternativeSystemRecommendation {
  const AlternativeSystemRecommendation({
    required this.suggestedSystemType,
    required this.pros,
    required this.cons,
    this.estimatedPaybackPeriodMonths,
    this.estimatedYieldIncreasePercentage,
  });

  final String suggestedSystemType;
  final List<String> pros;
  final List<String> cons;
  final int? estimatedPaybackPeriodMonths;
  final double? estimatedYieldIncreasePercentage;

  factory AlternativeSystemRecommendation.fromJson(Map<String, dynamic> json) =>
      AlternativeSystemRecommendation(
        suggestedSystemType: json['suggested_system_type'] as String,
        pros: List<String>.from(json['pros'] as List? ?? const []),
        cons: List<String>.from(json['cons'] as List? ?? const []),
        estimatedPaybackPeriodMonths:
            (json['estimated_payback_period_months'] as num?)?.toInt(),
        estimatedYieldIncreasePercentage:
            (json['estimated_yield_increase_percentage'] as num?)?.toDouble(),
      );
}

enum AnomalySeverity {
  critical('CRITICAL', 'Acil Müdahale'),
  warning('WARNING', 'Kontrol Edin');

  const AnomalySeverity(this.apiValue, this.label);
  final String apiValue;
  final String label;

  static AnomalySeverity fromApi(String v) =>
      values.firstWhere((e) => e.apiValue == v, orElse: () => warning);
}

/// Vana sayacı, toprak sensörleri ve hava verisinin çapraz kontrolüyle
/// yakalanan anormal saha durumu (boru patlağı, açık vana, kablo kopması vb.).
class AnomalyAlert {
  const AnomalyAlert({
    required this.code,
    required this.severity,
    required this.shortBadge,
    required this.title,
    required this.description,
    required this.actionHint,
  });

  final String code;
  final AnomalySeverity severity;
  final String shortBadge;
  final String title;
  final String description;
  final String actionHint;

  bool get isCritical => severity == AnomalySeverity.critical;

  factory AnomalyAlert.fromJson(Map<String, dynamic> json) => AnomalyAlert(
        code: json['code'] as String,
        severity: AnomalySeverity.fromApi(json['severity'] as String),
        shortBadge: (json['short_badge'] as String?) ?? 'Anomali',
        title: json['title'] as String,
        description: json['description'] as String,
        actionHint: json['action_hint'] as String,
      );
}

class IrrigationResponse {
  const IrrigationResponse({
    required this.decisionId,
    required this.decision,
    this.executionPlan,
    this.adaptiveLearning,
    required this.systemMode,
    this.waterBalance,
    required this.warnings,
    this.anomalies = const [],
    required this.comparison,
    this.alternative,
  });

  final String decisionId;
  final IrrigationDecision decision;
  final ExecutionPlan? executionPlan;
  final AdaptiveLearningStatus? adaptiveLearning;
  final SystemMode systemMode;
  final WaterBalance? waterBalance;
  final List<String> warnings;
  final List<AnomalyAlert> anomalies;
  final Comparison comparison;
  final AlternativeSystemRecommendation? alternative;

  factory IrrigationResponse.fromJson(Map<String, dynamic> json) {
    final ep = json['execution_plan'];
    final al = json['adaptive_learning_status'];
    final wb = json['water_balance'];
    final alt = json['alternative_system_recommendation'];
    final rawAnomalies = json['anomalies'] as List? ?? const [];
    return IrrigationResponse(
      decisionId: json['decision_id'] as String,
      decision: IrrigationDecision.fromJson(
          json['decision'] as Map<String, dynamic>),
      executionPlan: ep == null
          ? null
          : ExecutionPlan.fromJson(ep as Map<String, dynamic>),
      adaptiveLearning: al == null
          ? null
          : AdaptiveLearningStatus.fromJson(al as Map<String, dynamic>),
      systemMode: SystemMode.fromApi(json['system_mode'] as String),
      waterBalance: wb == null
          ? null
          : WaterBalance.fromJson(wb as Map<String, dynamic>),
      warnings: List<String>.from(json['warnings'] as List? ?? const []),
      anomalies: [
        for (final item in rawAnomalies)
          AnomalyAlert.fromJson(item as Map<String, dynamic>),
      ],
      comparison:
          Comparison.fromJson(json['comparison'] as Map<String, dynamic>),
      alternative: alt == null
          ? null
          : AlternativeSystemRecommendation.fromJson(
              alt as Map<String, dynamic>),
    );
  }
}
