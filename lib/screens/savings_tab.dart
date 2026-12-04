import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/irrigation_models.dart';
import '../models/parcel_profile.dart';
import '../services/season_simulator.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';

enum _SavingsMetric { water, pump, leakage, stress }

class SavingsTab extends StatefulWidget {
  const SavingsTab({
    super.key,
    required this.profile,
    this.alternative,
    this.onUpdateHourlyPumpCost,
    this.onBackToHub,
    this.onSwitchField,
    this.onOpenAccount,
  });

  final ParcelProfile profile;
  final AlternativeSystemRecommendation? alternative;
  final Future<void> Function(double? tlPerHour)? onUpdateHourlyPumpCost;
  final VoidCallback? onBackToHub;
  final VoidCallback? onSwitchField;
  final VoidCallback? onOpenAccount;

  @override
  State<SavingsTab> createState() => _SavingsTabState();
}

class _SavingsTabState extends State<SavingsTab> {
  ClimateScenario _scenario = ClimateScenario.normal;
  _SavingsMetric _selectedMetric = _SavingsMetric.water;
  late final TextEditingController _costCtrl;
  bool _savingCost = false;

  @override
  void initState() {
    super.initState();
    _costCtrl = TextEditingController(
      text: widget.profile.hourlyPumpCostTl == null
          ? ''
          : _fmtNum(widget.profile.hourlyPumpCostTl!),
    );
  }

  @override
  void didUpdateWidget(covariant SavingsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.id != widget.profile.id) {
      _costCtrl.text = widget.profile.hourlyPumpCostTl == null
          ? ''
          : _fmtNum(widget.profile.hourlyPumpCostTl!);
    }
  }

  @override
  void dispose() {
    _costCtrl.dispose();
    super.dispose();
  }

  static String _fmtNum(double v) =>
      v >= 10 || v == v.roundToDouble()
          ? v.round().toString()
          : v.toStringAsFixed(1);

  static String _fmtTl(double v) {
    final rounded = v.round().toString();
    final buf = StringBuffer();
    for (var i = 0; i < rounded.length; i++) {
      final posFromEnd = rounded.length - i;
      if (i > 0 && posFromEnd % 3 == 0) buf.write('.');
      buf.write(rounded[i]);
    }
    return '${buf.toString()} TL';
  }

  Future<void> _saveCost() async {
    FocusScope.of(context).unfocus();
    final raw = _costCtrl.text.trim().replaceAll(',', '.');
    final parsed = raw.isEmpty ? null : double.tryParse(raw);
    if (raw.isNotEmpty && (parsed == null || parsed <= 0)) return;
    setState(() => _savingCost = true);
    try {
      await widget.onUpdateHourlyPumpCost?.call(parsed);
    } finally {
      if (mounted) setState(() => _savingCost = false);
    }
  }

  Widget _buildInteractiveDetailCard(
    SeasonSimulationResult sim,
    double? savedTl,
  ) {
    final savedM3 = sim.savedWaterM3;
    final savedPct = sim.waterSavedPercent.round().clamp(0, 99);
    final drainSavedM3 = sim.preventedDrainageM3;
    final drainPreventPct = sim.baselineDrainageM3 > 0
        ? ((drainSavedM3 / sim.baselineDrainageM3) * 100).round().clamp(0, 100)
        : 100;
    final savedHours = sim.savedPumpHours;
    final pumpSavedPct = sim.baselinePumpHours > 0
        ? ((savedHours / sim.baselinePumpHours) * 100).round().clamp(0, 100)
        : 0;
    final healthyDays = (90 - sim.mlStressDays).clamp(0, 90);
    final healthyPct = ((healthyDays / 90.0) * 100).round();

    final ({
      String title,
      double ratio,
      String centerValue,
      String centerLabel,
      Color color,
      List<(String, String, bool)> rows,
    })
    spec = switch (_selectedMetric) {
      _SavingsMetric.water => (
        title: 'Su Tasarrufu',
        ratio: (savedPct / 100.0).clamp(0.06, 1.0),
        centerValue: '%$savedPct',
        centerLabel: 'Tasarruf',
        color: AppPalette.primaryGreen,
        rows: [
          ('Eski usul', '${_fmtNum(sim.baselineWaterM3)} ton', false),
          ('Akıllı sulama', '${_fmtNum(sim.mlWaterM3)} ton', false),
          ('Kazanç', '${_fmtNum(savedM3)} ton', true),
        ],
      ),
      _SavingsMetric.pump => (
        title: 'Pompa & Enerji Kazancı',
        ratio: (pumpSavedPct / 100.0).clamp(0.06, 1.0),
        centerValue: '%$pumpSavedPct',
        centerLabel: 'Daha Az',
        color: AppPalette.blue,
        rows: [
          ('Eski usul', '${_fmtNum(sim.baselinePumpHours)} saat', false),
          ('Akıllı sulama', '${_fmtNum(sim.mlPumpHours)} saat', false),
          (
            'Kazanç',
            savedTl != null
                ? '${_fmtNum(savedHours)} saat (≈ ${_fmtTl(savedTl)})'
                : '${_fmtNum(savedHours)} saat az',
            true,
          ),
        ],
      ),
      _SavingsMetric.leakage => (
        title: 'Önlenen Su Kaçağı',
        ratio: (drainPreventPct / 100.0).clamp(0.06, 1.0),
        centerValue: '%$drainPreventPct',
        centerLabel: 'Önlendi',
        color: AppPalette.primaryGreen,
        rows: [
          ('Eski usul', '${_fmtNum(sim.baselineDrainageM3)} ton', false),
          ('Akıllı sulama', '${_fmtNum(sim.mlDrainageM3)} ton', false),
          ('Kurtarılan', '${_fmtNum(drainSavedM3)} ton', true),
        ],
      ),
      _SavingsMetric.stress => (
        title: 'Bitki Su Sağlığı',
        ratio: healthyDays / 90.0,
        centerValue: '%$healthyPct',
        centerLabel: 'Sağlıklı',
        color: sim.mlStressDays == 0 ? AppPalette.primaryGreen : AppPalette.amber,
        rows: [
          ('Eski usul susuz', '${sim.baselineStressDays} gün', false),
          ('Akıllı sulama', '${sim.mlStressDays} gün', false),
          ('Sağlıklı', '$healthyDays / 90 gün', true),
        ],
      ),
    };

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
          Text(
            spec.title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppPalette.darkText,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              DonutRingChart(
                ratio: spec.ratio,
                centerValue: spec.centerValue,
                centerLabel: spec.centerLabel,
                activeColor: spec.color,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: [
                    for (var i = 0; i < spec.rows.length; i++) ...[
                      if (i > 0) const Divider(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              spec.rows[i].$1,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: spec.rows[i].$3
                                    ? AppPalette.darkText
                                    : AppPalette.mutedText,
                                fontWeight: spec.rows[i].$3
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            spec.rows[i].$2,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: spec.rows[i].$3
                                  ? spec.color
                                  : AppPalette.darkText,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final sim = SeasonSimulator.simulate(p, scenario: _scenario);

    final savedM3 = sim.savedWaterM3;
    final savedPct = sim.waterSavedPercent.round().clamp(0, 99);
    final drainSavedM3 = sim.preventedDrainageM3;
    final savedHours = sim.savedPumpHours;
    final alt = widget.alternative;
    final hourlyCost = p.hourlyPumpCostTl;
    final savedTl = (hourlyCost != null && hourlyCost > 0)
        ? savedHours * hourlyCost
        : null;

    return Column(
      children: [
        ForestHeaderBar(
          title: p.name,
          subtitle:
              'Tasarruf & Kazanç · ${_fmtNum(p.areaDekar)} dekar ${p.crop.label}',
          badgeText: 'Yeni Masraf Yok',
          onTitleTap: widget.onSwitchField,
          showTitleDropdownIcon: widget.onSwitchField != null,
          leadingAction: widget.onBackToHub == null
              ? null
              : IconButton(
                  onPressed: widget.onBackToHub,
                  tooltip: 'Tüm Tarlalarım',
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                    size: 21,
                  ),
                ),
          trailingAction: widget.onOpenAccount == null
              ? null
              : IconButton(
                  onPressed: widget.onOpenAccount,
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
              final heroCard = Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppPalette.forestDark, Color(0xFF19582F)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            '90 GÜNLÜK TAHMİNİ KAZANCINIZ',
                            style: TextStyle(
                              color: Color(0xFFA7F3D0),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            p.systemType.label,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '%$savedPct',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.w900,
                            height: 1.0,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'su tasarrufu (${_fmtNum(savedM3)} ton)',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.90),
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _SelectableHeroChip(
                          icon: Icons.water_drop_outlined,
                          text: '${_fmtNum(savedM3)} ton su',
                          selected: _selectedMetric == _SavingsMetric.water,
                          onTap: () => setState(
                            () => _selectedMetric = _SavingsMetric.water,
                          ),
                        ),
                        _SelectableHeroChip(
                          icon: Icons.bolt_rounded,
                          text: '${_fmtNum(savedHours)} saat az pompa',
                          selected: _selectedMetric == _SavingsMetric.pump,
                          onTap: () => setState(
                            () => _selectedMetric = _SavingsMetric.pump,
                          ),
                        ),
                        _SelectableHeroChip(
                          icon: Icons.shield_outlined,
                          text: '${_fmtNum(drainSavedM3)} ton kaçak önlendi',
                          selected: _selectedMetric == _SavingsMetric.leakage,
                          onTap: () => setState(
                            () => _selectedMetric = _SavingsMetric.leakage,
                          ),
                        ),
                        _SelectableHeroChip(
                          icon: Icons.eco_outlined,
                          text: '${sim.mlStressDays} susuz gün',
                          selected: _selectedMetric == _SavingsMetric.stress,
                          onTap: () => setState(
                            () => _selectedMetric = _SavingsMetric.stress,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );

              final donutCard = AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: KeyedSubtree(
                  key: ValueKey('$_selectedMetric-$_scenario-${savedTl ?? 0}'),
                  child: _buildInteractiveDetailCard(sim, savedTl),
                ),
              );

              final costCard = widget.onUpdateHourlyPumpCost == null
                  ? null
                  : Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppPalette.cardBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Tahmini TL Tasarrufu (İsteğe Bağlı)',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: AppPalette.darkText,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _costCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                      RegExp(r'[0-9.,]'),
                                    ),
                                  ],
                                  decoration: const InputDecoration(
                                    labelText: '1 saatlik pompa gideri',
                                    suffixText: 'TL/saat',
                                    isDense: true,
                                  ),
                                  onSubmitted: (_) => _saveCost(),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                height: 44,
                                child: FilledButton(
                                  onPressed: _savingCost ? null : _saveCost,
                                  child: const Text('Hesapla'),
                                ),
                              ),
                            ],
                          ),
                          if (savedTl != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: AppPalette.softGreenBg,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                'Tahmini kazanç: ≈ ${_fmtTl(savedTl)} tasarruf',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppPalette.forestDark,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );

              final barsCard = Container(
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
                      '90 GÜNLÜK KIYASLAMA',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        color: AppPalette.mutedText,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SavingsBarChart(
                      pairs: [
                        ComparisonBarPair(
                          label: 'Toplam Su',
                          baselineValue: sim.baselineWaterM3,
                          mlValue: sim.mlWaterM3,
                          unit: 'ton',
                        ),
                        ComparisonBarPair(
                          label: 'Su Kaçağı',
                          baselineValue: sim.baselineDrainageM3,
                          mlValue: sim.mlDrainageM3,
                          unit: 'ton',
                          savingBadge: '${_fmtNum(drainSavedM3)} ton az',
                          isLossMetric: true,
                        ),
                        ComparisonBarPair(
                          label: 'Pompa Süresi',
                          baselineValue: sim.baselinePumpHours,
                          mlValue: sim.mlPumpHours,
                          unit: 'saat',
                          savingBadge: '${_fmtNum(savedHours)} saat az',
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
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ClimateScenario>(
                        showSelectedIcon: false,
                        segments: [
                          for (final s in ClimateScenario.values)
                            ButtonSegment(value: s, label: Text(s.label)),
                        ],
                        selected: {_scenario},
                        onSelectionChanged: (sel) =>
                            setState(() => _scenario = sel.first),
                      ),
                    ),
                    const SizedBox(height: 14),
                    heroCard,
                    const SizedBox(height: 14),
                    donutCard,
                    if (costCard != null) ...[
                      const SizedBox(height: 14),
                      costCard,
                    ],
                    const SizedBox(height: 16),
                    barsCard,
                    if (alt != null) ...[
                      const SizedBox(height: 16),
                      CollapsibleAlternativeNote(alt: alt),
                    ],
                    const SizedBox(height: 12),
                    const Text(
                      '90 günlük tahmini sezon simülasyonu.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppPalette.mutedText,
                      ),
                    ),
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
                        Align(
                          alignment: Alignment.centerLeft,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 520),
                            child: SizedBox(
                              width: double.infinity,
                              child: SegmentedButton<ClimateScenario>(
                                showSelectedIcon: false,
                                segments: [
                                  for (final s in ClimateScenario.values)
                                    ButtonSegment(
                                      value: s,
                                      label: Text(s.label),
                                    ),
                                ],
                                selected: {_scenario},
                                onSelectionChanged: (sel) =>
                                    setState(() => _scenario = sel.first),
                              ),
                            ),
                          ),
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
                                  heroCard,
                                  const SizedBox(height: 16),
                                  donutCard,
                                ],
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  barsCard,
                                  if (costCard != null) ...[
                                    const SizedBox(height: 16),
                                    costCard,
                                  ],
                                  if (alt != null) ...[
                                    const SizedBox(height: 16),
                                    CollapsibleAlternativeNote(alt: alt),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          '90 günlük tahmini sezon simülasyonu.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11,
                            color: AppPalette.mutedText,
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

class _SelectableHeroChip extends StatelessWidget {
  const _SelectableHeroChip({
    required this.icon,
    required this.text,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? const Color(0xFFA7F3D0)
          : Colors.white.withValues(alpha: 0.12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected
              ? const Color(0xFFA7F3D0)
              : Colors.white.withValues(alpha: 0.22),
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected
                    ? AppPalette.forestDark
                    : const Color(0xFFA7F3D0),
              ),
              const SizedBox(width: 6),
              Text(
                text,
                style: TextStyle(
                  color: selected ? AppPalette.forestDark : Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ana vurguyu bölmemek için varsayılan olarak kapalı duran küçük bilgi notu.
class CollapsibleAlternativeNote extends StatelessWidget {
  const CollapsibleAlternativeNote({super.key, required this.alt});

  final AlternativeSystemRecommendation alt;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppPalette.cardBorder),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          leading: const Icon(
            Icons.info_outline_rounded,
            size: 19,
            color: AppPalette.mutedText,
          ),
          title: const Text(
            'Ek bilgi: İleride sistem yenilemek isterseniz',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppPalette.mutedText,
            ),
          ),
          subtitle: Text(
            '${alt.suggestedSystemType} (isteğe bağlı)',
            style: const TextStyle(fontSize: 11.5, color: AppPalette.mutedText),
          ),
          children: [
            const Divider(height: 16),
            for (final pro in alt.pros)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2.5),
                child: Row(
                  children: [
                    const Icon(
                      Icons.add_circle_outline,
                      size: 15,
                      color: AppPalette.primaryGreen,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(pro, style: const TextStyle(fontSize: 12.5)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            for (final con in alt.cons)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2.5),
                child: Row(
                  children: [
                    const Icon(
                      Icons.remove_circle_outline,
                      size: 15,
                      color: AppPalette.red,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(con, style: const TextStyle(fontSize: 12.5)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
