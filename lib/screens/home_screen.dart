import 'package:flutter/material.dart';

import '../models/irrigation_models.dart';
import '../models/parcel_profile.dart';
import '../models/telemetry_snapshot.dart';
import '../models/user_account.dart';
import '../services/irrigation_service.dart';
import '../services/scenario_presets.dart';
import '../services/sensor_data_source.dart';
import '../widgets/common.dart';
import 'history_tab.dart';
import 'savings_tab.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.user,
    required this.profile,
    required this.allParcels,
    required this.service,
    required this.sensorSource,
    required this.onSelectParcel,
    required this.onAddParcel,
    required this.onEdit,
    required this.onDeleteParcel,
    required this.onBackToHub,
    required this.onLogout,
    this.onUpdateProfile,
  });

  final UserAccount user;
  final ParcelProfile profile;
  final List<ParcelProfile> allParcels;
  final IrrigationService service;
  final SensorDataSource sensorSource;
  final ValueChanged<ParcelProfile> onSelectParcel;
  final VoidCallback onAddParcel;
  final VoidCallback onEdit;
  final Future<void> Function() onDeleteParcel;
  final VoidCallback onBackToHub;
  final Future<void> Function() onLogout;
  final Future<void> Function(ParcelProfile)? onUpdateProfile;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tabIndex = 0;
  TelemetrySnapshot? _snapshot;
  TelemetrySnapshot? _rawSnapshot;
  IrrigationResponse? _quickResponse;
  ManualObservation _manualObs = const ManualObservation();
  bool _loadingSensors = false;
  bool _showingRandomOverride = false;

  /// Senaryo gereği internet açma/kapama anahtarı (null: ilk veriye göre belirlenir).
  bool? _internetOn;
  bool _bluetoothLinked = false;
  RemoteControlState _remoteState = RemoteControlState.auto;
  int _remoteManualMinutes = 0;
  final List<String> _remoteLog = [];

  TelemetrySnapshot _withInternet(TelemetrySnapshot raw) {
    final on = _internetOn ?? true;
    final w = raw.weather;
    return raw.copyWith(
      weather: w.copyWith(
        isOfflineCached: !on,
        weatherAgeDays: on ? 0 : (w.weatherAgeDays > 0 ? w.weatherAgeDays : 2),
      ),
    );
  }

  void _setInternet(bool on) {
    setState(() {
      _internetOn = on;
      if (on) _bluetoothLinked = false;
      final raw = _rawSnapshot;
      if (raw != null) {
        final eff = _withInternet(raw);
        _snapshot = eff;
        _recomputeDecision(eff, widget.profile);
      }
    });
  }

  void _linkBluetooth() {
    setState(() {
      _bluetoothLinked = true;
      _addRemoteLog('Kutuya Bluetooth ile bağlanıldı');
    });
  }

  static String _hhmm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  void _addRemoteLog(String text) {
    _remoteLog.insert(0, '${_hhmm(DateTime.now())} · $text');
    if (_remoteLog.length > 4) _remoteLog.removeLast();
  }

  void _sendRemoteCommand(RemoteControlState state, {int minutes = 0}) {
    final viaBt = !(_internetOn ?? true);
    final channel = viaBt ? 'Bluetooth' : 'İnternet';
    setState(() {
      _remoteState = state;
      _remoteManualMinutes = minutes;
      switch (state) {
        case RemoteControlState.emergencyClosed:
          _addRemoteLog('Acil Kapat gönderildi ($channel)');
        case RemoteControlState.manualRun:
          _addRemoteLog('Elle Başlat $minutes dk gönderildi ($channel)');
        case RemoteControlState.auto:
          _addRemoteLog('Otomatik moda dönüldü ($channel)');
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _refreshSensors();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile != widget.profile) {
      if (oldWidget.profile.id != widget.profile.id ||
          oldWidget.profile.sensorCount != widget.profile.sensorCount ||
          oldWidget.profile.sensorDepthsCm != widget.profile.sensorDepthsCm ||
          oldWidget.profile.rootDepthCm != widget.profile.rootDepthCm ||
          oldWidget.profile.flowM3PerHour != widget.profile.flowM3PerHour ||
          oldWidget.profile.areaDekar != widget.profile.areaDekar) {
        _refreshSensors();
      } else if (_snapshot != null) {
        _recomputeDecision(_snapshot!, widget.profile);
      }
    }
  }

  void _recomputeDecision(TelemetrySnapshot snap, ParcelProfile profile) {
    final json = TrainedMlIrrigationService.buildJson(
      IrrigationRequest(
        farmerId: widget.user.id,
        parcel: profile,
        measurements: snap,
      ),
      DateTime.now(),
    );
    _quickResponse = IrrigationResponse.fromJson(json);
  }

  Future<void> _refreshSensors({bool forceRandom = false}) async {
    setState(() {
      _loadingSensors = true;
      _showingRandomOverride =
          forceRandom && widget.profile.scenarioPreset != null;
    });
    try {
      final snap = await widget.sensorSource.fetchLatest(
        widget.profile,
        manualObservation: _manualObs,
        forceRandomRefresh: forceRandom,
      );
      if (!mounted) return;
      await _applySnapshotAndAutoCalibrate(snap);
    } finally {
      if (mounted) setState(() => _loadingSensors = false);
    }
  }

  Future<void> _updateManualFeel(SoilFeel feel) async {
    final next = _manualObs.copyWith(soilFeel: feel);
    setState(() => _manualObs = next);
    final snap = await widget.sensorSource.fetchLatest(
      widget.profile,
      manualObservation: next,
    );
    if (!mounted) return;
    setState(() {
      _rawSnapshot = snap;
      _internetOn ??= !snap.weather.isOfflineCached;
      final eff = _withInternet(snap);
      _snapshot = eff;
      _recomputeDecision(eff, widget.profile);
    });
  }

  /// Vanadaki debimetre (`appliedWaterMm`) ve toprak sensörü değişimlerinden
  /// çiftçiye hiçbir şey sormadan sulama sonucunu otomatik çıkarır ve kaydeder.
  Future<void> _applySnapshotAndAutoCalibrate(
    TelemetrySnapshot incoming,
  ) async {
    _rawSnapshot = incoming;
    _internetOn ??= !incoming.weather.isOfflineCached;
    final snap = _withInternet(incoming);
    var activeProfile = widget.profile;
    final lastLoggedAt = activeProfile.learningState.recentLogs.isEmpty
        ? null
        : activeProfile.learningState.recentLogs.last.date;
    final isNewValveReading =
        snap.appliedWaterMm > 0 &&
        (lastLoggedAt == null ||
            snap.recordedAt.difference(lastLoggedAt).inSeconds.abs() >= 1);

    if (isNewValveReading) {
      final soil = TrainedMlIrrigationService.soilPhysicsFor(
        activeProfile.soilTexture,
        activeProfile.gravel,
      );
      final (_, pFrac) = TrainedMlIrrigationService.cropParametersFor(
        activeProfile.crop,
      );
      final stressLimitPct =
          soil.wpPercent + (1.0 - pFrac) * (soil.fcPercent - soil.wpPercent);
      final etcMm = TrainedMlIrrigationService.estimateCropEtMm(
        snap.weather,
        activeProfile.crop,
      );
      final leachingMm =
          snap.appliedWaterMm - (snap.rootZoneStorageGainMm + etcMm);
      final deepLeaked =
          (snap.deepControlReading?.deltaPercent ?? 0.0) >=
          TrainedMlIrrigationService.deepSensorDeltaThresholdPercent;

      final IrrigationOutcome autoOutcome;
      if (deepLeaked || leachingMm >= 4.0) {
        autoOutcome = IrrigationOutcome.overIrrigatedLeached;
      } else if (snap.hasSoilSensors &&
          snap.averageRootMoisturePercent < stressLimitPct) {
        autoOutcome = IrrigationOutcome.underIrrigated;
      } else {
        autoOutcome = IrrigationOutcome.optimal;
      }

      final appliedTon = snap.appliedWaterMm * activeProfile.areaM2 / 1000.0;
      final appliedMin = activeProfile.flowM3PerHour > 0
          ? (appliedTon / activeProfile.flowM3PerHour * 60.0).round().clamp(
              1,
              100000,
            )
          : 30;

      final preJson = TrainedMlIrrigationService.buildJson(
        IrrigationRequest(
          farmerId: widget.user.id,
          parcel: activeProfile,
          measurements: snap,
        ),
        DateTime.now(),
      );
      final preResp = IrrigationResponse.fromJson(preJson);
      final recMin = preResp.decision.durationMinutes > 0
          ? preResp.decision.durationMinutes
          : appliedMin;

      final nextLearning = activeProfile.learningState.recordCycle(
        recommendedDurationMin: recMin,
        appliedDurationMin: appliedMin,
        appliedWaterMm: snap.appliedWaterMm,
        outcome: autoOutcome,
        recordedAt: snap.recordedAt,
      );
      activeProfile = activeProfile.copyWith(learningState: nextLearning);
      setState(() {
        _snapshot = snap;
        _recomputeDecision(snap, activeProfile);
      });
      await widget.onUpdateProfile?.call(activeProfile);
      return;
    }

    setState(() {
      _snapshot = snap;
      _recomputeDecision(snap, activeProfile);
    });
  }

  Future<void> _changeIntegrationMode(IntegrationMode mode) async {
    if (mode == widget.profile.integrationMode) return;
    final updated = widget.profile.copyWith(integrationMode: mode);
    if (_snapshot != null) {
      setState(() => _recomputeDecision(_snapshot!, updated));
    }
    await widget.onUpdateProfile?.call(updated);
  }

  Future<void> _updateHourlyPumpCost(double? tl) async {
    final updated = tl == null
        ? widget.profile.copyWith(clearHourlyPumpCost: true)
        : widget.profile.copyWith(hourlyPumpCostTl: tl);
    await widget.onUpdateProfile?.call(updated);
  }

  void _openAccountSheet() {
    showAccountMenuSheet(
      context,
      fullName: widget.user.fullName,
      initials: widget.user.initials,
      identifier: widget.user.identifier,
      parcelCount: widget.allParcels.length,
      onOpenFieldsHub: widget.onBackToHub,
      onLogout: widget.onLogout,
    );
  }

  void _openFieldSwitcherSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.black12,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Tarla Değiştir',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppPalette.darkText,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Görüntülemek istediğiniz tarlayı seçin veya yeni tarla ekleyin.',
                style: TextStyle(fontSize: 12.5, color: AppPalette.mutedText),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final item in widget.allParcels)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 6,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        selected: item.id == widget.profile.id,
                        selectedTileColor: AppPalette.softGreenBg,
                        leading: Icon(
                          item.id == widget.profile.id
                              ? Icons.check_circle_rounded
                              : Icons.eco_outlined,
                          color: AppPalette.primaryGreen,
                        ),
                        title: Text(
                          item.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${item.crop.label} · ${item.areaDekar == item.areaDekar.roundToDouble() ? item.areaDekar.toInt() : item.areaDekar} dekar · ${item.systemType.label}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        onTap: () {
                          Navigator.of(sheetCtx).pop();
                          widget.onSelectParcel(item);
                        },
                      ),
                  ],
                ),
              ),
              const Divider(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        widget.onBackToHub();
                      },
                      icon: const Icon(Icons.grid_view_rounded, size: 18),
                      label: const Text('Tüm Tarlalarım'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        widget.onAddParcel();
                      },
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Yeni Tarla'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final isDesktop = MediaQuery.sizeOf(context).width >= 960;

    final tabStack = IndexedStack(
      index: _tabIndex,
      children: [
        _FarmerTodayTab(
          profile: p,
          snapshot: _snapshot,
          response: _quickResponse,
          selectedFeel: _manualObs.soilFeel,
          loadingSensors: _loadingSensors,
          showingRandomOverride: _showingRandomOverride,
          internetOn: _internetOn ?? true,
          bluetoothLinked: _bluetoothLinked,
          remoteState: _remoteState,
          remoteManualMinutes: _remoteManualMinutes,
          remoteLog: List.unmodifiable(_remoteLog),
          onToggleInternet: _setInternet,
          onLinkBluetooth: _linkBluetooth,
          onRemoteCommand: _sendRemoteCommand,
          onRefresh: () => _refreshSensors(forceRandom: true),
          onRestoreScenario: () => _refreshSensors(forceRandom: false),
          onSelectFeel: _updateManualFeel,
          onBackToHub: widget.onBackToHub,
          onSwitchField: _openFieldSwitcherSheet,
          onOpenAccount: _openAccountSheet,
        ),
        SavingsTab(
          profile: p,
          alternative: _quickResponse?.alternative,
          onUpdateHourlyPumpCost: _updateHourlyPumpCost,
          onBackToHub: widget.onBackToHub,
          onSwitchField: _openFieldSwitcherSheet,
          onOpenAccount: _openAccountSheet,
        ),
        HistoryTab(
          profile: p,
          user: widget.user,
          latestResponse: _quickResponse,
          onEditParcel: widget.onEdit,
          onDeleteParcel: widget.onDeleteParcel,
          onChangeMode: _changeIntegrationMode,
          onBackToHub: widget.onBackToHub,
          onSwitchField: _openFieldSwitcherSheet,
          onOpenAccount: _openAccountSheet,
          onLogout: widget.onLogout,
        ),
      ],
    );

    if (isDesktop) {
      return Scaffold(
        backgroundColor: AppPalette.background,
        body: Row(
          children: [
            _DesktopWebSidebar(
              user: widget.user,
              activeParcel: p,
              allParcels: widget.allParcels,
              selectedTabIndex: _tabIndex,
              onSelectTab: (idx) => setState(() => _tabIndex = idx),
              onSelectParcel: widget.onSelectParcel,
              onAddParcel: widget.onAddParcel,
              onBackToHub: widget.onBackToHub,
              onOpenAccount: _openAccountSheet,
            ),
            Expanded(child: tabStack),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppPalette.background,
      body: SafeArea(child: tabStack),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppPalette.cardBorder)),
        ),
        child: NavigationBar(
          selectedIndex: _tabIndex,
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          indicatorColor: AppPalette.softGreenBg,
          height: 66,
          onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.water_drop_outlined),
              selectedIcon: Icon(
                Icons.water_drop,
                color: AppPalette.primaryGreen,
              ),
              label: 'Bugün',
            ),
            NavigationDestination(
              icon: Icon(Icons.bar_chart_rounded),
              selectedIcon: Icon(
                Icons.bar_chart_rounded,
                color: AppPalette.primaryGreen,
              ),
              label: 'Tasarruf',
            ),
            NavigationDestination(
              icon: Icon(Icons.landscape_outlined),
              selectedIcon: Icon(
                Icons.landscape_rounded,
                color: AppPalette.primaryGreen,
              ),
              label: 'Tarlam',
            ),
          ],
        ),
      ),
    );
  }
}

class _DesktopWebSidebar extends StatelessWidget {
  const _DesktopWebSidebar({
    required this.user,
    required this.activeParcel,
    required this.allParcels,
    required this.selectedTabIndex,
    required this.onSelectTab,
    required this.onSelectParcel,
    required this.onAddParcel,
    required this.onBackToHub,
    required this.onOpenAccount,
  });

  final UserAccount user;
  final ParcelProfile activeParcel;
  final List<ParcelProfile> allParcels;
  final int selectedTabIndex;
  final ValueChanged<int> onSelectTab;
  final ValueChanged<ParcelProfile> onSelectParcel;
  final VoidCallback onAddParcel;
  final VoidCallback onBackToHub;
  final VoidCallback onOpenAccount;

  @override
  Widget build(BuildContext context) {
    const navItems = [
      (Icons.water_drop_rounded, 'Bugün'),
      (Icons.bar_chart_rounded, 'Tasarruf'),
      (Icons.landscape_rounded, 'Tarlam'),
    ];

    return Container(
      width: 268,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: AppPalette.cardBorder)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            color: AppPalette.forestDark,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.water_drop_rounded,
                      color: Color(0xFFA7F3D0),
                      size: 22,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '5Damla Web',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 36,
                  child: OutlinedButton.icon(
                    onPressed: onBackToHub,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.28),
                      ),
                    ),
                    icon: const Icon(Icons.grid_view_rounded, size: 16),
                    label: const Text(
                      'Tüm Tarlalarım',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < navItems.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Material(
                      color: selectedTabIndex == i
                          ? AppPalette.softGreenBg
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(11),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(11),
                        onTap: () => onSelectTab(i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                navItems[i].$1,
                                size: 19,
                                color: selectedTabIndex == i
                                    ? AppPalette.primaryGreen
                                    : AppPalette.mutedText,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                navItems[i].$2,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: selectedTabIndex == i
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: selectedTabIndex == i
                                      ? AppPalette.forestDark
                                      : AppPalette.darkText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'HIZLI TARLA GEÇİŞİ',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: AppPalette.mutedText,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: onAddParcel,
                  tooltip: 'Yeni Tarla Ekle',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.add_circle_outline_rounded,
                    size: 18,
                    color: AppPalette.primaryGreen,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              itemCount: allParcels.length,
              itemBuilder: (ctx, idx) {
                final item = allParcels[idx];
                final isSelected = item.id == activeParcel.id;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Material(
                    color: isSelected
                        ? AppPalette.primaryGreen.withValues(alpha: 0.10)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => onSelectParcel(item),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isSelected
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.eco_outlined,
                              size: 16,
                              color: isSelected
                                  ? AppPalette.primaryGreen
                                  : AppPalette.mutedText,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: isSelected
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: AppPalette.darkText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const Divider(height: 1),
          InkWell(
            onTap: onOpenAccount,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: AppPalette.softGreenBg,
                    child: Text(
                      user.initials,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: AppPalette.forestDark,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      user.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppPalette.darkText,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.more_horiz_rounded,
                    size: 18,
                    color: AppPalette.mutedText,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FarmerTodayTab extends StatelessWidget {
  const _FarmerTodayTab({
    required this.profile,
    required this.snapshot,
    required this.response,
    required this.selectedFeel,
    required this.loadingSensors,
    required this.showingRandomOverride,
    required this.internetOn,
    required this.bluetoothLinked,
    required this.remoteState,
    required this.remoteManualMinutes,
    required this.remoteLog,
    required this.onToggleInternet,
    required this.onLinkBluetooth,
    required this.onRemoteCommand,
    required this.onRefresh,
    required this.onRestoreScenario,
    required this.onSelectFeel,
    required this.onBackToHub,
    required this.onSwitchField,
    required this.onOpenAccount,
  });

  final ParcelProfile profile;
  final TelemetrySnapshot? snapshot;
  final IrrigationResponse? response;
  final SoilFeel selectedFeel;
  final bool loadingSensors;
  final bool showingRandomOverride;
  final bool internetOn;
  final bool bluetoothLinked;
  final RemoteControlState remoteState;
  final int remoteManualMinutes;
  final List<String> remoteLog;
  final ValueChanged<bool> onToggleInternet;
  final VoidCallback onLinkBluetooth;
  final void Function(RemoteControlState state, {int minutes}) onRemoteCommand;
  final VoidCallback onRefresh;
  final VoidCallback onRestoreScenario;
  final ValueChanged<SoilFeel> onSelectFeel;
  final VoidCallback onBackToHub;
  final VoidCallback onSwitchField;
  final VoidCallback onOpenAccount;

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  static String _fmtDurationLong(int mins) {
    if (mins <= 0) return '0 Dakika';
    if (mins < 60) return '$mins Dakika';
    final h = mins ~/ 60;
    final m = mins % 60;
    return m == 0 ? '$h Saat' : '$h Saat $m Dakika';
  }

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final snap = snapshot;
    final resp = response;
    final soil = TrainedMlIrrigationService.soilPhysicsFor(
      p.soilTexture,
      p.gravel,
    );
    final (_, pFrac) = TrainedMlIrrigationService.cropParametersFor(p.crop);
    final stressLimitPct =
        soil.wpPercent + (1.0 - pFrac) * (soil.fcPercent - soil.wpPercent);
    final idealBandPct = (soil.fcPercent - stressLimitPct).clamp(1.0, 100.0);

    final avgMoisture = snap?.averageRootMoisturePercent ?? 0.0;
    final moistureFill = soil.fcPercent > soil.wpPercent
        ? ((avgMoisture - soil.wpPercent) / (soil.fcPercent - soil.wpPercent))
              .clamp(0.0, 1.0)
        : 0.5;
    final (soilStatusWord, moistureColor) = p.sensorCount == 0
        ? switch (selectedFeel) {
            SoilFeel.dry => ('Kuru (Sula)', AppPalette.red),
            SoilFeel.slightlyMoist => ('Az Nemli', AppPalette.amber),
            SoilFeel.moist => ('Tavında', AppPalette.primaryGreen),
            SoilFeel.wet => ('Çok Islak', AppPalette.blue),
          }
        : (avgMoisture < stressLimitPct
              ? ('Sulanmalı', AppPalette.red)
              : (avgMoisture < stressLimitPct + idealBandPct * 0.38
                    ? ('Azalıyor', AppPalette.amber)
                    : ('Tavında', AppPalette.primaryGreen)));

    return Column(
      children: [
        ForestHeaderBar(
          title: p.name,
          subtitle:
              '${p.crop.label} · ${_fmt(p.areaDekar)} dekar · ${p.systemType.label}',
          badgeText: p.integrationMode.shortLabel,
          onTitleTap: onSwitchField,
          showTitleDropdownIcon: true,
          leadingAction: IconButton(
            onPressed: onBackToHub,
            tooltip: 'Tüm Tarlalarım',
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: Colors.white,
              size: 21,
            ),
          ),
          trailingAction: IconButton(
            onPressed: onOpenAccount,
            tooltip: 'Hesap',
            icon: const Icon(
              Icons.account_circle_outlined,
              color: Colors.white,
              size: 22,
            ),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 860;

              final scenarioWidget = p.scenarioPreset == null
                  ? null
                  : _ScenarioInfoBanner(
                      presetSubtitle:
                          ScenarioPresets.subtitleForPreset(p.scenarioPreset) ??
                          'Hazır örnek senaryo',
                      showingRandomOverride: showingRandomOverride,
                      onRestoreScenario: onRestoreScenario,
                    );

              final connectionCard = _ConnectionToggleCard(
                internetOn: internetOn,
                onChanged: onToggleInternet,
              );

              final anomalyWidget = (resp != null && resp.anomalies.isNotEmpty)
                  ? _AnomalyAlertsCard(anomalies: resp.anomalies)
                  : null;

              final heroCard = _HeroDecisionCard(
                profile: p,
                response: resp,
                fmtDuration: _fmtDurationLong,
              );

              final remoteWidget = p.integrationMode != IntegrationMode.advisory
                  ? _RemoteControlCard(
                      mode: p.integrationMode,
                      internetOn: internetOn,
                      bluetoothLinked: bluetoothLinked,
                      state: remoteState,
                      manualMinutes: remoteManualMinutes,
                      log: remoteLog,
                      hasCriticalAnomaly:
                          resp?.anomalies.any((a) => a.isCritical) ?? false,
                      onLinkBluetooth: onLinkBluetooth,
                      onCommand: onRemoteCommand,
                    )
                  : const _AdvisoryRemoteNote();

              final quickButtonsRow = Row(
                children: [
                  Expanded(
                    child: QuickActionTile(
                      icon: Icons.refresh_rounded,
                      title: 'Durumu Yenile',
                      caption: 'Güncel nem ve hava verisini okur',
                      onTap: loadingSensors ? null : onRefresh,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: QuickActionTile(
                      icon: Icons.swap_horiz_rounded,
                      title: 'Tarla Değiştir',
                      caption: 'Diğer tarlalarınıza hızlıca geçin',
                      onTap: onSwitchField,
                      accentColor: AppPalette.blue,
                    ),
                  ),
                ],
              );

              final kpiRow = Row(
                children: [
                  Expanded(
                    child: KpiStatCard(
                      label: 'Toprak Durumu',
                      value: soilStatusWord,
                      subtitle: p.sensorCount == 0
                          ? 'Gözlem: ${selectedFeel.label}'
                          : (snap == null
                                ? '—'
                                : 'Ortalama nem %${_fmt(avgMoisture)}'),
                      valueColor: moistureColor,
                      subtitleColor: AppPalette.mutedText,
                      progress: p.sensorCount == 0 ? null : moistureFill,
                      progressColor: moistureColor,
                      icon: Icons.grass_rounded,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: KpiStatCard(
                      label: 'Hava Durumu',
                      value: snap == null
                          ? '—'
                          : '${_fmt(snap.weather.temperatureC)}°C',
                      subtitle: snap == null
                          ? '—'
                          : (snap.weather.isOfflineCached
                                ? 'İnternet yok (${snap.weather.weatherAgeDays} gün önceki kayıt)'
                                : (snap.weather.rainfallForecast24hMm >= 2
                                      ? 'Yağmur bekleniyor (${_fmt(snap.weather.rainfallForecast24hMm)} mm)'
                                      : 'Yağmur yok')),
                      valueColor: AppPalette.darkText,
                      subtitleColor:
                          snap != null &&
                              snap.weather.rainfallForecast24hMm >= 2
                          ? AppPalette.blue
                          : AppPalette.mutedText,
                      icon: Icons.wb_sunny_outlined,
                    ),
                  ),
                ],
              );

              final sensorOrFeelCard = p.sensorCount == 0
                  ? _SimpleSoilFeelCard(
                      selected: selectedFeel,
                      onSelect: onSelectFeel,
                    )
                  : _FarmerSensorBarsCard(
                      snapshot: snap,
                      loading: loadingSensors,
                      fcPercent: soil.fcPercent,
                      wpPercent: soil.wpPercent,
                      stressLimitPct: stressLimitPct,
                    );

              final valveCard = snap == null
                  ? null
                  : _AutomaticValveSummaryCard(
                      profile: p,
                      snapshot: snap,
                      waterBalance: resp?.waterBalance,
                      fmtDuration: _fmtDurationLong,
                    );

              if (!isWide) {
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                  children: [
                    if (scenarioWidget != null) ...[
                      scenarioWidget,
                      const SizedBox(height: 12),
                    ],
                    connectionCard,
                    const SizedBox(height: 12),
                    if (anomalyWidget != null) ...[
                      anomalyWidget,
                      const SizedBox(height: 12),
                    ],
                    heroCard,
                    const SizedBox(height: 12),
                    remoteWidget,
                    const SizedBox(height: 12),
                    quickButtonsRow,
                    const SizedBox(height: 14),
                    kpiRow,
                    const SizedBox(height: 16),
                    sensorOrFeelCard,
                    if (valveCard != null) ...[
                      const SizedBox(height: 18),
                      valveCard,
                    ],
                  ],
                );
              }

              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1240),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (scenarioWidget != null) ...[
                          scenarioWidget,
                          const SizedBox(height: 12),
                        ],
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 6, child: connectionCard),
                            const SizedBox(width: 18),
                            Expanded(flex: 5, child: quickButtonsRow),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 6,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (anomalyWidget != null) ...[
                                    anomalyWidget,
                                    const SizedBox(height: 14),
                                  ],
                                  heroCard,
                                  const SizedBox(height: 14),
                                  remoteWidget,
                                ],
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  kpiRow,
                                  const SizedBox(height: 16),
                                  sensorOrFeelCard,
                                  if (valveCard != null) ...[
                                    const SizedBox(height: 16),
                                    valveCard,
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

enum RemoteControlState { auto, emergencyClosed, manualRun }

class _ConnectionToggleCard extends StatelessWidget {
  const _ConnectionToggleCard({
    required this.internetOn,
    required this.onChanged,
  });

  final bool internetOn;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final color = internetOn ? AppPalette.primaryGreen : AppPalette.amber;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(
            internetOn ? Icons.wifi_rounded : Icons.wifi_off_rounded,
            color: color,
            size: 24,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'İnternet Bağlantısı: ${internetOn ? 'Açık' : 'Kapalı'}',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.darkText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  internetOn
                      ? 'Yarınki yağmur tahmini kullanılır; uzaktan komut gönderilebilir.'
                      : 'Telefondaki son hava kaydı ve sensör trendi kullanılır; komut için Bluetooth gerekir.',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppPalette.mutedText,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          Switch(value: internetOn, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _AdvisoryRemoteNote extends StatelessWidget {
  const _AdvisoryRemoteNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppPalette.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppPalette.cardBorder),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: AppPalette.mutedText),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Elle sulama modunda vanayı siz açıp kapatırsınız; uzaktan komut düğmeleri yalnızca Röle Kutusu veya Otomasyon modunda görünür.',
              style: TextStyle(
                fontSize: 12,
                color: AppPalette.mutedText,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RemoteControlCard extends StatelessWidget {
  const _RemoteControlCard({
    required this.mode,
    required this.internetOn,
    required this.bluetoothLinked,
    required this.state,
    required this.manualMinutes,
    required this.log,
    required this.hasCriticalAnomaly,
    required this.onLinkBluetooth,
    required this.onCommand,
  });

  final IntegrationMode mode;
  final bool internetOn;
  final bool bluetoothLinked;
  final RemoteControlState state;
  final int manualMinutes;
  final List<String> log;
  final bool hasCriticalAnomaly;
  final VoidCallback onLinkBluetooth;
  final void Function(RemoteControlState state, {int minutes}) onCommand;

  @override
  Widget build(BuildContext context) {
    final canSend = internetOn || bluetoothLinked;
    final target = mode == IntegrationMode.relay
        ? 'Röle kutusuna'
        : 'Otomasyon sistemine';

    final (statusText, statusColor) = switch (state) {
      RemoteControlState.auto => (
        'Otomatik mod: yapay zekanın kararı uygulanıyor',
        AppPalette.primaryGreen,
      ),
      RemoteControlState.emergencyClosed => (
        'Vana/pompa uzaktan KAPATILDI; siz açana kadar su verilmez',
        AppPalette.red,
      ),
      RemoteControlState.manualRun => (
        'Elle başlatıldı: $manualMinutes dk su verilecek, sonra otomatiğe dönülür',
        AppPalette.blue,
      ),
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasCriticalAnomaly
              ? AppPalette.red.withValues(alpha: 0.6)
              : AppPalette.cardBorder,
          width: hasCriticalAnomaly ? 1.6 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Uzaktan Müdahale',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.darkText,
                  ),
                ),
              ),
              StatusPill(
                label: internetOn
                    ? 'İnternet ile'
                    : (bluetoothLinked ? 'Bluetooth ile' : 'Bağlantı yok'),
                color: canSend ? AppPalette.primaryGreen : AppPalette.amber,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '$target komut gönderin; yapay zeka kararı gerektiğinde sizin komutunuz önceliklidir.',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppPalette.mutedText,
              height: 1.3,
            ),
          ),
          if (hasCriticalAnomaly) ...[
            const SizedBox(height: 8),
            const Text(
              'Acil anomali var: Acil Kapat düğmesi önerilir.',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: AppPalette.red,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              statusText,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: statusColor,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (!canSend) ...[
            const Text(
              'İnternet yok: uzaktan komut gönderilemez. Kutunun yanına yaklaşıp Bluetooth ile bağlanın.',
              style: TextStyle(
                fontSize: 12.5,
                color: AppPalette.amber,
                fontWeight: FontWeight.w700,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onLinkBluetooth,
                icon: const Icon(Icons.bluetooth_rounded, size: 18),
                label: const Text('Kutuya Bluetooth ile Bağlan'),
              ),
            ),
          ] else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => onCommand(RemoteControlState.emergencyClosed),
                  style: FilledButton.styleFrom(backgroundColor: AppPalette.red),
                  icon: const Icon(Icons.stop_circle_outlined, size: 18),
                  label: const Text('Acil Kapat'),
                ),
                OutlinedButton(
                  onPressed: () =>
                      onCommand(RemoteControlState.manualRun, minutes: 15),
                  child: const Text('Elle Başlat 15 dk'),
                ),
                OutlinedButton(
                  onPressed: () =>
                      onCommand(RemoteControlState.manualRun, minutes: 30),
                  child: const Text('Elle Başlat 30 dk'),
                ),
                OutlinedButton(
                  onPressed: () => onCommand(RemoteControlState.auto),
                  child: const Text('Otomatiğe Dön'),
                ),
              ],
            ),
          if (log.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text(
              'Son komutlar',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: AppPalette.mutedText,
              ),
            ),
            const SizedBox(height: 4),
            for (final line in log)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  line,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppPalette.darkText,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ScenarioInfoBanner extends StatelessWidget {
  const _ScenarioInfoBanner({
    required this.presetSubtitle,
    required this.showingRandomOverride,
    required this.onRestoreScenario,
  });

  final String presetSubtitle;
  final bool showingRandomOverride;
  final VoidCallback onRestoreScenario;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppPalette.softBlueBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppPalette.blue.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.auto_awesome_rounded,
            size: 18,
            color: AppPalette.blue,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              showingRandomOverride
                  ? 'Rastgele yenilenmiş veri gösteriliyor.'
                  : '$presetSubtitle · Yeni rastgele veri için "Durumu Yenile"ye dokunun.',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppPalette.darkText,
                height: 1.3,
              ),
            ),
          ),
          if (showingRandomOverride) ...[
            const SizedBox(width: 6),
            TextButton(
              onPressed: onRestoreScenario,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              child: const Text(
                'Senaryoya Dön',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AnomalyAlertsCard extends StatelessWidget {
  const _AnomalyAlertsCard({required this.anomalies});

  final List<AnomalyAlert> anomalies;

  @override
  Widget build(BuildContext context) {
    final hasCritical = anomalies.any((a) => a.isCritical);
    final accent = hasCritical ? AppPalette.red : AppPalette.amber;
    final bg = hasCritical ? AppPalette.softRedBg : AppPalette.softAmberBg;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.65), width: 1.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasCritical
                    ? Icons.report_gmailerrorred_rounded
                    : Icons.warning_amber_rounded,
                color: accent,
                size: 23,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hasCritical
                      ? 'ACİL ANORMAL DURUM UYARISI!'
                      : 'DİKKAT: ANORMAL DURUM TESPİT EDİLDİ',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.3,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          for (var i = 0; i < anomalies.length; i++) ...[
            if (i > 0)
              Divider(height: 18, color: accent.withValues(alpha: 0.25))
            else
              const SizedBox(height: 8),
            Text(
              anomalies[i].title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: AppPalette.darkText,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              anomalies[i].description,
              style: const TextStyle(
                fontSize: 13.5,
                color: AppPalette.darkText,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              'Ne yapmalı: ${anomalies[i].actionHint}',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: accent,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HeroDecisionCard extends StatelessWidget {
  const _HeroDecisionCard({
    required this.profile,
    required this.response,
    required this.fmtDuration,
  });

  final ParcelProfile profile;
  final IrrigationResponse? response;
  final String Function(int) fmtDuration;

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final resp = response;
    if (resp == null) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppPalette.cardBorder),
        ),
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    }

    final d = resp.decision;
    final ep = resp.executionPlan;
    final irrigate = d.action == DecisionAction.irrigate;
    final stop = d.action == DecisionAction.stop;

    final accent = irrigate
        ? AppPalette.primaryGreen
        : (stop ? AppPalette.red : AppPalette.amber);
    final icon = irrigate
        ? Icons.water_drop_rounded
        : (stop ? Icons.pan_tool_rounded : Icons.wb_cloudy_outlined);

    final mainHeadline = irrigate
        ? 'Bugün Sula · ${fmtDuration(d.durationMinutes)}'
        : (stop ? 'Sulamayı Hemen Kapatın' : 'Bugün Sulama Yok');

    final volumeTon = profile.flowM3PerHour * (d.durationMinutes / 60.0);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.6),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: accent, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stop ? 'ACİL UYARI' : 'BUGÜNKÜ SULAMA KARARI',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        color: AppPalette.mutedText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      mainHeadline,
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                        color: accent,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (irrigate) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _MiniInfoBox(
                    icon: Icons.schedule_rounded,
                    label: 'Başlama Saati',
                    value: 'Saat ${d.startTime ?? "06:00"}',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MiniInfoBox(
                    icon: Icons.opacity_rounded,
                    label: 'Verilecek Su',
                    value: 'Yaklaşık ${_fmt(volumeTon)} ton',
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Text(
            d.reason,
            style: const TextStyle(
              fontSize: 14,
              color: AppPalette.darkText,
              height: 1.4,
            ),
          ),
          if (ep != null) ...[
            const SizedBox(height: 14),
            _ModeActionBox(
              mode: profile.integrationMode,
              plan: ep,
              irrigate: irrigate,
              accent: accent,
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniInfoBox extends StatelessWidget {
  const _MiniInfoBox({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppPalette.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppPalette.primaryGreen),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppPalette.mutedText,
                  ),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.darkText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeActionBox extends StatelessWidget {
  const _ModeActionBox({
    required this.mode,
    required this.plan,
    required this.irrigate,
    required this.accent,
  });

  final IntegrationMode mode;
  final ExecutionPlan plan;
  final bool irrigate;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.22)),
      ),
      child: switch (mode) {
        IntegrationMode.advisory => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ne Yapmalısınız?',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppPalette.darkText,
              ),
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < plan.advisoryDirectives.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${i + 1}. ',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: accent,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        plan.advisoryDirectives[i],
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: AppPalette.darkText,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        IntegrationMode.relay => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  plan.relayCommand?.gateState == RelayGateState.allow
                      ? Icons.check_circle_rounded
                      : Icons.block_rounded,
                  size: 18,
                  color: accent,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    plan.relayCommand?.gateState == RelayGateState.allow
                        ? 'Röle Kutusu: SUYA İZİN VERİYOR'
                        : 'Röle Kutusu: SUYU KAPALI TUTUYOR',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              plan.relayCommand?.statusNote ?? '',
              style: const TextStyle(
                fontSize: 13,
                color: AppPalette.darkText,
                height: 1.35,
              ),
            ),
          ],
        ),
        IntegrationMode.software => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.cloud_done_rounded, size: 18, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    irrigate
                        ? 'Otomasyon Sistemi: PROGRAM GÖNDERİLDİ'
                        : 'Otomasyon Sistemi: SULAMA BEKLETİLDİ',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              plan.softwareCommand?.payloadPreview ?? '',
              style: const TextStyle(
                fontSize: 13,
                color: AppPalette.darkText,
                height: 1.35,
              ),
            ),
          ],
        ),
      },
    );
  }
}

class _SimpleSoilFeelCard extends StatelessWidget {
  const _SimpleSoilFeelCard({required this.selected, required this.onSelect});

  final SoilFeel selected;
  final ValueChanged<SoilFeel> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppPalette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Bugün Toprağın Tavı Nasıl?',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppPalette.darkText,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Toprağı elinizle kontrol edip seçin, yukarıdaki sulama kararı anında güncellensin:',
            style: TextStyle(fontSize: 12.5, color: AppPalette.mutedText),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final feel in SoilFeel.values)
                ChoiceChip(
                  label: Text(
                    feel.label,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  selected: selected == feel,
                  onSelected: (sel) {
                    if (sel) onSelect(feel);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FarmerSensorBarsCard extends StatelessWidget {
  const _FarmerSensorBarsCard({
    required this.snapshot,
    required this.loading,
    required this.fcPercent,
    required this.wpPercent,
    required this.stressLimitPct,
  });

  final TelemetrySnapshot? snapshot;
  final bool loading;
  final double fcPercent;
  final double wpPercent;
  final double stressLimitPct;

  static String _layerName(int depthCm, SensorRole role) {
    if (role == SensorRole.deepControl || depthCm >= 55) {
      return 'Derin ($depthCm cm)';
    }
    if (depthCm <= 20) return 'Üst ($depthCm cm)';
    return 'Kök ($depthCm cm)';
  }

  @override
  Widget build(BuildContext context) {
    final s = snapshot;
    if (s == null || loading) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppPalette.cardBorder),
        ),
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }

    final span = (fcPercent - wpPercent).clamp(1.0, 100.0);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppPalette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Sensör Ölçümleri',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppPalette.darkText,
            ),
          ),
          const SizedBox(height: 8),
          for (final r in s.readings)
            () {
              final val = r.moistureAfterPercent;
              final isFault = val <= 2.5 || val >= 58.0;
              final ratio = ((val - wpPercent) / span).clamp(0.05, 1.0);
              final (label, color) = isFault
                  ? ('Kontrol edin', AppPalette.red)
                  : r.role == SensorRole.deepControl
                  ? (
                      r.deltaPercent >= 1.5 ? 'Su kaçıyor!' : 'Normal',
                      r.deltaPercent >= 1.5
                          ? AppPalette.amber
                          : AppPalette.blue,
                    )
                  : (
                      val < stressLimitPct
                          ? 'Kuru'
                          : (val < stressLimitPct + 2.5 ? 'Azaldı' : 'İyi'),
                      val < stressLimitPct
                          ? AppPalette.red
                          : (val < stressLimitPct + 2.5
                                ? AppPalette.amber
                                : AppPalette.primaryGreen),
                    );

              return MoistureBarRow(
                label: _layerName(r.depthCm, r.role),
                percent: val,
                fillRatio: isFault ? 1.0 : ratio,
                statusLabel: label,
                statusColor: color,
              );
            }(),
        ],
      ),
    );
  }
}

class _AutomaticValveSummaryCard extends StatelessWidget {
  const _AutomaticValveSummaryCard({
    required this.profile,
    required this.snapshot,
    required this.waterBalance,
    required this.fmtDuration,
  });

  final ParcelProfile profile;
  final TelemetrySnapshot snapshot;
  final WaterBalance? waterBalance;
  final String Function(int) fmtDuration;

  static String _fmt(double v) => v >= 10 || v == v.roundToDouble()
      ? v.round().toString()
      : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final appliedTon = snapshot.appliedWaterMm * profile.areaM2 / 1000.0;
    final openMinutes = profile.flowM3PerHour > 0
        ? (appliedTon / profile.flowM3PerHour * 60.0).round()
        : 0;

    final deepLeaked = waterBalance?.deepSensorCheck.leachingDetected == true;
    final leachingMm = waterBalance?.leachingLossMm ?? 0.0;
    final hasLeak = deepLeaked || leachingMm >= 4.0;

    final statusTitle = hasLeak ? 'Derine sızma var' : 'Kökte tutuldu';
    final statusSub = hasLeak
        ? 'Sonraki süre otomatik kısaltıldı'
        : 'Su israf olmadan köke ulaştı';
    final statusColor = hasLeak ? AppPalette.amber : AppPalette.primaryGreen;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppPalette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Son Sulama · Vana Sayacı',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppPalette.darkText,
                  ),
                ),
              ),
              StatusPill(
                label: 'Otomatik Ölçüm',
                color: AppPalette.primaryGreen,
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Vanadaki sensör çıkan su miktarını otomatik okur; elle süre girmenize gerek yoktur.',
            style: TextStyle(
              fontSize: 12.5,
              color: AppPalette.mutedText,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppPalette.background,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Vanadan Çıkan Su',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppPalette.mutedText,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${_fmt(appliedTon)} ton',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: AppPalette.darkText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        openMinutes > 0
                            ? 'Yaklaşık ${fmtDuration(openMinutes)}'
                            : 'Vana kapalı',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppPalette.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppPalette.background,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Toprak Tepkisi',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppPalette.mutedText,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        statusTitle,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: statusColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        statusSub,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppPalette.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
