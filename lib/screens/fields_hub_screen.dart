import 'package:flutter/material.dart';

import '../models/irrigation_models.dart';
import '../models/parcel_profile.dart';
import '../models/user_account.dart';
import '../services/irrigation_service.dart';
import '../services/scenario_presets.dart';
import '../widgets/common.dart';

/// Kullanıcının tüm tarlalarını banka uygulamasındaki "Hesaplarım" ekranı gibi
/// tek bakışta görüp yönetebildiği ana ekran.
class FieldsHubScreen extends StatelessWidget {
  const FieldsHubScreen({
    super.key,
    required this.user,
    required this.parcels,
    required this.onSelectParcel,
    required this.onAddParcel,
    required this.onAddSampleParcel,
    this.onLoadScenarioPack,
    required this.onEditParcel,
    required this.onDeleteParcel,
    required this.onLogout,
  });

  final UserAccount user;
  final List<ParcelProfile> parcels;
  final ValueChanged<ParcelProfile> onSelectParcel;
  final VoidCallback onAddParcel;
  final VoidCallback onAddSampleParcel;
  final VoidCallback? onLoadScenarioPack;
  final ValueChanged<ParcelProfile> onEditParcel;
  final Future<void> Function(ParcelProfile) onDeleteParcel;
  final Future<void> Function() onLogout;

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  static String _fmtDurationShort(int mins) {
    if (mins <= 0) return '0 dk';
    if (mins < 60) return '$mins dk';
    final h = mins ~/ 60;
    final m = mins % 60;
    return m == 0 ? '$h saat' : '$h sa $m dk';
  }

  IrrigationResponse _previewDecision(ParcelProfile parcel) {
    final presetSnap = ScenarioPresets.snapshotForScenario(parcel);
    final json = TrainedMlIrrigationService.buildJson(
      IrrigationRequest(
        farmerId: user.id,
        parcel: parcel,
        measurements: presetSnap,
      ),
      DateTime.now(),
    );
    return IrrigationResponse.fromJson(json);
  }

  Future<void> _confirmAndDelete(
    BuildContext context,
    ParcelProfile parcel,
  ) async {
    final ok = await confirmDeleteParcelDialog(
      context,
      parcelName: parcel.name,
    );
    if (ok) {
      await onDeleteParcel(parcel);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalDekar = parcels.fold<double>(0, (sum, p) => sum + p.areaDekar);
    final previews = {
      for (final p in parcels) p.id: _previewDecision(p),
    };
    final irrigateTodayCount = previews.values
        .where((r) => r.decision.action == DecisionAction.irrigate)
        .length;
    final anomalyCount = previews.values
        .where((r) => r.anomalies.isNotEmpty)
        .length;

    return Scaffold(
      backgroundColor: AppPalette.background,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppPalette.forestDark, Color(0xFF144827)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1320),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 14, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.water_drop_rounded,
                              color: Color(0xFFA7F3D0),
                              size: 24,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Merhaba, ${user.firstName}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '5Damla · Tarlalarım Web Paneli',
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.78),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            InkWell(
                              onTap: () => showAccountMenuSheet(
                                context,
                                fullName: user.fullName,
                                initials: user.initials,
                                identifier: user.identifier,
                                parcelCount: parcels.length,
                                onLogout: onLogout,
                              ),
                              borderRadius: BorderRadius.circular(24),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.18),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    CircleAvatar(
                                      radius: 13,
                                      backgroundColor: const Color(0xFFA7F3D0),
                                      child: Text(
                                        user.initials,
                                        style: const TextStyle(
                                          color: AppPalette.forestDark,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const Text(
                                      'Hesap',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (parcels.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                            child: Row(
                              children: [
                                _HubStat(
                                  label: 'Kayıtlı Tarla',
                                  value: '${parcels.length} Adet',
                                ),
                                _HubDivider(),
                                _HubStat(
                                  label: 'Toplam Alan',
                                  value: '${_fmt(totalDekar)} dekar',
                                ),
                                _HubDivider(),
                                _HubStat(
                                  label: anomalyCount > 0
                                      ? 'Anomali Uyarısı'
                                      : 'Sulama Planı',
                                  value: anomalyCount > 0
                                      ? '$anomalyCount Tarla!'
                                      : (irrigateTodayCount > 0
                                            ? '$irrigateTodayCount Tarla'
                                            : 'Hepsi İyi'),
                                  highlight:
                                      anomalyCount > 0 || irrigateTodayCount > 0,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 880;
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isWide ? 1320 : 680,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (parcels.isEmpty)
                            Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 520),
                                child: _EmptyFieldsCard(
                                  onAddParcel: onAddParcel,
                                  onAddSampleParcel: onAddSampleParcel,
                                  onLoadScenarioPack: onLoadScenarioPack,
                                ),
                              ),
                            )
                          else ...[
                            SectionHeader(
                              title: 'Kayıtlı Tarlalarınız',
                              trailing: const Text(
                                'Açmak için karta tıklayın',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppPalette.mutedText,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            LayoutBuilder(
                              builder: (ctx, box) {
                                final cols = box.maxWidth >= 1140
                                    ? 3
                                    : (box.maxWidth >= 720 ? 2 : 1);
                                const gap = 14.0;
                                final cardW = cols == 1
                                    ? box.maxWidth
                                    : (box.maxWidth - gap * (cols - 1)) / cols;
                                return Wrap(
                                  spacing: gap,
                                  runSpacing: gap,
                                  children: [
                                    for (final parcel in parcels)
                                      SizedBox(
                                        width: cardW,
                                        child: _FieldSummaryCard(
                                          parcel: parcel,
                                          preview: previews[parcel.id]!,
                                          fmtArea: _fmt,
                                          fmtDuration: _fmtDurationShort,
                                          onOpen: () => onSelectParcel(parcel),
                                          onEdit: () => onEditParcel(parcel),
                                          onDelete: () => _confirmAndDelete(
                                            context,
                                            parcel,
                                          ),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 18),
                            Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 420),
                                child: SizedBox(
                                  width: double.infinity,
                                  height: 52,
                                  child: FilledButton.icon(
                                    onPressed: onAddParcel,
                                    style: FilledButton.styleFrom(
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.add_rounded,
                                      size: 22,
                                    ),
                                    label: const Text(
                                      'Yeni Tarla Ekle',
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Her tarlanız için ayrı ürün, toprak ve sulama ayarı kaydedebilirsiniz.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppPalette.mutedText,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if (onLoadScenarioPack != null)
                                  TextButton.icon(
                                    onPressed: onLoadScenarioPack,
                                    icon: const Icon(
                                      Icons.playlist_add_check_rounded,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Tüm Örnek Senaryoları Yükle (7)',
                                    ),
                                  ),
                                TextButton.icon(
                                  onPressed: onAddSampleParcel,
                                  icon: const Icon(
                                    Icons.science_outlined,
                                    size: 17,
                                  ),
                                  label: const Text('Tek Örnek Tarla Ekle'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _HubStat extends StatelessWidget {
  const _HubStat({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              color: highlight ? const Color(0xFFA7F3D0) : Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _HubDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      color: Colors.white.withValues(alpha: 0.16),
    );
  }
}

class _EmptyFieldsCard extends StatelessWidget {
  const _EmptyFieldsCard({
    required this.onAddParcel,
    required this.onAddSampleParcel,
    this.onLoadScenarioPack,
  });

  final VoidCallback onAddParcel;
  final VoidCallback onAddSampleParcel;
  final VoidCallback? onLoadScenarioPack;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppPalette.cardBorder),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: AppPalette.softGreenBg,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.landscape_rounded,
              color: AppPalette.primaryGreen,
              size: 38,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Henüz Kayıtlı Tarlanız Yok',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppPalette.darkText,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'İlk tarlanızı adım adım ekleyerek günlük sulama kararınızı ve 90 günlük su tasarrufunuzu hemen görebilirsiniz.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              color: AppPalette.mutedText,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton.icon(
              onPressed: onAddParcel,
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.add_circle_outline_rounded),
              label: const Text(
                'Yeni Tarla Ekle',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '4 kısa adımda kendi tarlanızın bilgilerini girersiniz.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: AppPalette.mutedText),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton.icon(
              onPressed: onAddSampleParcel,
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.play_circle_outline_rounded, size: 20),
              label: const Text(
                'Örnek Tarla ile Hemen Dene',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Hazır domates tarlasıyla tüm ekranları görün; beğenmezseniz silebilirsiniz.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: AppPalette.mutedText),
          ),
          if (onLoadScenarioPack != null) ...[
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: onLoadScenarioPack,
              icon: const Icon(Icons.playlist_add_check_rounded, size: 18),
              label: const Text(
                '7 Hazır Anomali & Hava Senaryosunu Yükle',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FieldSummaryCard extends StatelessWidget {
  const _FieldSummaryCard({
    required this.parcel,
    required this.preview,
    required this.fmtArea,
    required this.fmtDuration,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  final ParcelProfile parcel;
  final IrrigationResponse preview;
  final String Function(double) fmtArea;
  final String Function(int) fmtDuration;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final d = preview.decision;
    final isIrrigate = d.action == DecisionAction.irrigate;
    final isStop = d.action == DecisionAction.stop;

    final statusColor = isIrrigate
        ? AppPalette.primaryGreen
        : (isStop ? AppPalette.red : AppPalette.amber);
    final statusText = isIrrigate
        ? 'Sulama Önerisi · ${fmtDuration(d.durationMinutes)}'
        : (isStop ? 'Sulamayı Durdur' : 'Bugün Bekle');
    final topAnomaly = preview.anomalies.isEmpty
        ? null
        : preview.anomalies.first;
    final scenarioNote = ScenarioPresets.subtitleForPreset(
      parcel.scenarioPreset,
    );

    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: topAnomaly != null
              ? (topAnomaly.isCritical
                    ? AppPalette.red.withValues(alpha: 0.45)
                    : AppPalette.amber.withValues(alpha: 0.45))
              : AppPalette.cardBorder,
          width: topAnomaly != null ? 1.4 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppPalette.softGreenBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.eco_rounded,
                      color: AppPalette.primaryGreen,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          parcel.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppPalette.darkText,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${parcel.crop.label} · ${fmtArea(parcel.areaDekar)} dekar · ${parcel.systemType.label}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppPalette.mutedText,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (scenarioNote != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            scenarioNote,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppPalette.forestMid,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Tarla seçenekleri',
                    color: Colors.white,
                    surfaceTintColor: Colors.transparent,
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      color: AppPalette.mutedText,
                    ),
                    onSelected: (val) {
                      if (val == 'edit') {
                        onEdit();
                      } else if (val == 'delete') {
                        onDelete();
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Tarla Bilgilerini Düzenle'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: AppPalette.red,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Tarlayı Sil',
                              style: TextStyle(color: AppPalette.red),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        StatusPill(label: statusText, color: statusColor),
                        if (topAnomaly != null)
                          StatusPill(
                            label: topAnomaly.shortBadge,
                            color: topAnomaly.isCritical
                                ? AppPalette.red
                                : AppPalette.amber,
                          ),
                        if (preview.systemMode == SystemMode.offline)
                          const StatusPill(
                            label: 'Çevrimdışı',
                            color: AppPalette.blue,
                          ),
                        StatusPill(
                          label: parcel.integrationMode.shortLabel,
                          color: AppPalette.mutedText,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Aç',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppPalette.primaryGreen,
                        ),
                      ),
                      SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: AppPalette.primaryGreen,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

