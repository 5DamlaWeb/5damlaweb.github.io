import 'package:flutter/material.dart';

import '../models/irrigation_models.dart';
import '../models/parcel_profile.dart';
import '../models/user_account.dart';
import '../widgets/common.dart';

class HistoryTab extends StatelessWidget {
  const HistoryTab({
    super.key,
    required this.profile,
    required this.user,
    required this.latestResponse,
    required this.onEditParcel,
    required this.onDeleteParcel,
    required this.onChangeMode,
    required this.onBackToHub,
    required this.onSwitchField,
    required this.onOpenAccount,
    required this.onLogout,
  });

  final ParcelProfile profile;
  final UserAccount user;
  final IrrigationResponse? latestResponse;
  final VoidCallback onEditParcel;
  final Future<void> Function() onDeleteParcel;
  final ValueChanged<IntegrationMode> onChangeMode;
  final VoidCallback onBackToHub;
  final VoidCallback onSwitchField;
  final VoidCallback onOpenAccount;
  final Future<void> Function() onLogout;

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  static String _fmtDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')} '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Future<void> _handleDelete(BuildContext context) async {
    final ok = await confirmDeleteParcelDialog(
      context,
      parcelName: profile.name,
    );
    if (ok) await onDeleteParcel();
  }

  Future<void> _handleLogout(BuildContext context) async {
    final ok = await confirmLogoutDialog(context);
    if (ok) await onLogout();
  }

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final learning = p.learningState;
    final cycles = learning.completedCycles;
    final progress = ((cycles / 7.0) * 100).round().clamp(0, 100);
    final resp = latestResponse;
    final warnings = resp?.warnings ?? const <String>[];
    final logs = learning.recentLogs.reversed.toList();

    final d = p.plantingDate;
    final plantingStr =
        '${d.day.toString().padLeft(2, '0')}.'
        '${d.month.toString().padLeft(2, '0')}.${d.year}';

    final learningTitle = cycles == 0
        ? 'Tarlanıza Başlangıç Ayarı Hazır'
        : (cycles < 7
              ? 'Tarlanızın Huyunu Öğreniyor ($cycles sulama)'
              : 'Tarlanıza Tam Uyum Sağlandı ($cycles sulama)');

    final learningText =
        resp?.adaptiveLearning?.learnedInsight ??
        'Vana sayacı ve toprak ölçümleri geldikçe sistem bu tarlanın ne kadar su tuttuğunu otomatik öğrenir.';

    return Column(
      children: [
        ForestHeaderBar(
          title: p.name,
          subtitle:
              'Tarla Bilgileri & Geçmiş · ${_fmt(p.areaDekar)} dekar ${p.crop.label}',
          badgeText: cycles == 0 ? 'Hazır' : '$cycles Kayıt',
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

              final learningCard = Container(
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
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppPalette.softGreenBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.spa_outlined,
                            color: AppPalette.primaryGreen,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            learningTitle,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppPalette.darkText,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: cycles == 0 ? 0.08 : progress / 100.0,
                        minHeight: 8,
                        backgroundColor: const Color(0xFFEDF2EE),
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppPalette.primaryGreen,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      learningText,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppPalette.darkText,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              );

              final warningsCard = _ScrollableFeedCard(
                title: 'Uyarılar',
                badgeLabel: warnings.isEmpty
                    ? 'Temiz'
                    : '${warnings.length} Uyarı',
                badgeColor: warnings.isEmpty
                    ? AppPalette.primaryGreen
                    : AppPalette.amber,
                emptyIcon: Icons.check_circle_outline,
                emptyColor: AppPalette.primaryGreen,
                emptyTitle: 'Her şey yolunda',
                emptySubtitle:
                    'Şu an bu tarlada herhangi bir arıza veya acil uyarı yok.',
                itemCount: warnings.length,
                itemBuilder: (i) => _CompactFeedRow(
                  accentColor: AppPalette.amber,
                  icon: Icons.warning_amber_rounded,
                  title: 'Tarla Bilgilendirmesi',
                  subtitle: warnings[i],
                  trailingText: 'Bilgi',
                ),
              );

              final logsCard = _ScrollableFeedCard(
                title: 'Son Sulamalar',
                badgeLabel: logs.isEmpty ? 'Kayıt yok' : '${logs.length} Kayıt',
                badgeColor: logs.isEmpty
                    ? AppPalette.mutedText
                    : AppPalette.primaryGreen,
                emptyIcon: Icons.water_drop_outlined,
                emptyColor: AppPalette.mutedText,
                emptyTitle: 'Henüz sulama kaydı yok',
                emptySubtitle:
                    'Vanadan su geçtikçe vana sayacı ölçümleri burada otomatik listelenir.',
                itemCount: logs.length,
                itemBuilder: (i) {
                  final log = logs[i];
                  final isOpt = log.outcome == IrrigationOutcome.optimal;
                  final ton = log.appliedWaterMm * p.areaM2 / 1000.0;
                  return _CompactFeedRow(
                    accentColor: isOpt
                        ? AppPalette.primaryGreen
                        : AppPalette.amber,
                    icon: isOpt
                        ? Icons.task_alt_rounded
                        : Icons.water_drop_outlined,
                    title:
                        'Vana Ölçümü · ${_fmt(ton)} ton (~${log.appliedDurationMin} dk)',
                    subtitle: 'Durum: ${log.outcome.label}',
                    trailingText: _fmtDate(log.date),
                  );
                },
              );

              final parcelInfoCard = Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppPalette.cardBorder),
                ),
                child: Column(
                  children: [
                    _ParcelRow('Tarla adı', p.name),
                    _ParcelRow(
                      'Ekili ürün',
                      '${p.crop.label} (Ekim: $plantingStr)',
                    ),
                    _ParcelRow(
                      'Tarla alanı',
                      p.parcelCount != null
                          ? '${p.parcelCount} parsel × ${_fmt(p.perParcelDekar!)} = ${_fmt(p.areaDekar)} dekar'
                          : '${_fmt(p.areaDekar)} dekar (${p.region.label})',
                    ),
                    _ParcelRow(
                      'Toprak',
                      '${p.soilTexture.label} · Kök ${_fmt(p.rootDepthCm)} cm',
                    ),
                    _ParcelRow(
                      'Sistem & Debi',
                      '${p.systemType.label} · ${_fmt(p.flowM3PerHour)} m³/saat',
                    ),
                    _ParcelRow('Çalışma şekli', p.integrationMode.shortLabel),
                    _ParcelRow(
                      'Toprak ölçümü',
                      p.sensorCount == 0
                          ? 'Elle gözlem (sensörsüz)'
                          : '${p.sensorCount} çift (${p.sensorDepthsCm.join(" / ")} cm)',
                    ),
                  ],
                ),
              );

              final settingsCard = Material(
                color: Colors.white,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: AppPalette.cardBorder),
                ),
                child: Theme(
                  data: Theme.of(
                    context,
                  ).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    initiallyExpanded: isWide,
                    tilePadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 2,
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                    leading: const Icon(
                      Icons.tune_rounded,
                      size: 20,
                      color: AppPalette.primaryGreen,
                    ),
                    title: const Text(
                      'Tarla & Bağlantı Ayarları',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppPalette.darkText,
                      ),
                    ),
                    subtitle: const Text(
                      'Bağlantı tipi, kurulum bilgileri veya tarlayı silme',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppPalette.mutedText,
                      ),
                    ),
                    children: [
                      const Divider(height: 16),
                      if (p.systemType != SystemType.floodSurface) ...[
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Bağlantı Tipi:',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppPalette.mutedText,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<IntegrationMode>(
                            showSelectedIcon: false,
                            segments: [
                              for (final m in IntegrationMode.values)
                                ButtonSegment<IntegrationMode>(
                                  value: m,
                                  label: Text(
                                    m.shortLabel,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                            ],
                            selected: {p.integrationMode},
                            onSelectionChanged: (s) => onChangeMode(s.first),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: OutlinedButton.icon(
                          onPressed: onEditParcel,
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text(
                            'Tarla Bilgilerini Düzenle',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Ürün, alan, toprak, debi veya sensör ayarlarını adım adım değiştirebilirsiniz.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppPalette.mutedText,
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: OutlinedButton.icon(
                          onPressed: () => _handleDelete(context),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppPalette.red,
                            side: BorderSide(
                              color: AppPalette.red.withValues(alpha: 0.45),
                            ),
                          ),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                          ),
                          label: const Text(
                            'Bu Tarlayı Sil',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Silmeden önce sizden onay istenir.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppPalette.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              );

              final accountCard = Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppPalette.cardBorder),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 19,
                          backgroundColor: AppPalette.softGreenBg,
                          child: Text(
                            user.initials,
                            style: const TextStyle(
                              color: AppPalette.forestDark,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user.fullName,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppPalette.darkText,
                                ),
                              ),
                              Text(
                                user.identifier,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppPalette.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: onBackToHub,
                            icon: const Icon(Icons.grid_view_rounded, size: 17),
                            label: const Text('Tarlalarım'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _handleLogout(context),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppPalette.red,
                              side: BorderSide(
                                color: AppPalette.red.withValues(alpha: 0.4),
                              ),
                            ),
                            icon: const Icon(Icons.logout_rounded, size: 17),
                            label: const Text('Çıkış Yap'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );

              if (!isWide) {
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                  children: [
                    learningCard,
                    const SizedBox(height: 18),
                    warningsCard,
                    const SizedBox(height: 14),
                    logsCard,
                    const SizedBox(height: 18),
                    const SectionHeader(title: 'Tarla Bilgilerim'),
                    parcelInfoCard,
                    const SizedBox(height: 16),
                    settingsCard,
                    const SizedBox(height: 16),
                    accountCard,
                  ],
                );
              }

              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1240),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 6,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              learningCard,
                              const SizedBox(height: 16),
                              warningsCard,
                              const SizedBox(height: 16),
                              logsCard,
                            ],
                          ),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          flex: 5,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const SectionHeader(title: 'Tarla Bilgilerim'),
                              parcelInfoCard,
                              const SizedBox(height: 16),
                              settingsCard,
                              const SizedBox(height: 16),
                              accountCard,
                            ],
                          ),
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

/// Sayfayı uzatmadan en fazla ~4 öğeyi aynı anda gösteren ve fazlasında kendi
/// içinde kaydırılan (scrollable frame) akış kartı.
class _ScrollableFeedCard extends StatefulWidget {
  const _ScrollableFeedCard({
    required this.title,
    required this.badgeLabel,
    required this.badgeColor,
    required this.emptyIcon,
    required this.emptyColor,
    required this.emptyTitle,
    required this.emptySubtitle,
    required this.itemCount,
    required this.itemBuilder,
  });

  final String title;
  final String badgeLabel;
  final Color badgeColor;
  final IconData emptyIcon;
  final Color emptyColor;
  final String emptyTitle;
  final String emptySubtitle;
  final int itemCount;
  final Widget Function(int index) itemBuilder;

  @override
  State<_ScrollableFeedCard> createState() => _ScrollableFeedCardState();
}

class _ScrollableFeedCardState extends State<_ScrollableFeedCard> {
  final _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppPalette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppPalette.darkText,
                    ),
                  ),
                ),
                StatusPill(label: widget.badgeLabel, color: widget.badgeColor),
              ],
            ),
          ),
          const Divider(height: 1, color: AppPalette.cardBorder),
          if (widget.itemCount == 0)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: widget.emptyColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      widget.emptyIcon,
                      size: 18,
                      color: widget.emptyColor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.emptyTitle,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppPalette.darkText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.emptySubtitle,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppPalette.mutedText,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else
            ConstrainedBox(
              // Yaklaşık 4 kayıt sığar; fazlası kutu içinde kaydırılır.
              constraints: const BoxConstraints(maxHeight: 288),
              child: Scrollbar(
                controller: _scrollCtrl,
                thumbVisibility: widget.itemCount > 4,
                child: ListView.separated(
                  controller: _scrollCtrl,
                  primary: false,
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: widget.itemCount,
                  separatorBuilder: (_, _) => const Divider(
                    height: 1,
                    indent: 58,
                    endIndent: 14,
                    color: AppPalette.cardBorder,
                  ),
                  itemBuilder: (_, i) => widget.itemBuilder(i),
                ),
              ),
            ),
          if (widget.itemCount > 4)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Text(
                'Daha eski kayıtlar için yukarı-aşağı kaydırın (${widget.itemCount} kayıt)',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppPalette.mutedText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CompactFeedRow extends StatelessWidget {
  const _CompactFeedRow({
    required this.accentColor,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailingText,
  });

  final Color accentColor;
  final IconData icon;
  final String title;
  final String subtitle;
  final String trailingText;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: accentColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppPalette.darkText,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      trailingText,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppPalette.mutedText,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppPalette.mutedText,
                    height: 1.3,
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

class _ParcelRow extends StatelessWidget {
  const _ParcelRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: AppPalette.mutedText),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppPalette.darkText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
