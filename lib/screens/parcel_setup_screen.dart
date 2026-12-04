import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/parcel_profile.dart';
import '../widgets/common.dart';

const _saveBarHeight = 86.0;

enum _AreaMode { total, perParcel }

class ParcelSetupScreen extends StatefulWidget {
  const ParcelSetupScreen({super.key, this.initial, required this.onSave});

  /// Düzenleme modunda mevcut tarla bilgisi.
  final ParcelProfile? initial;

  /// Kaydetme işini ve sonrasında yönlendirmeyi çağıran taraf yapar.
  final Future<void> Function(ParcelProfile profile) onSave;

  @override
  State<ParcelSetupScreen> createState() => _ParcelSetupScreenState();
}

class _ParcelSetupScreenState extends State<ParcelSetupScreen> {
  static const _stepTitles = [
    'Tarla & Ürün',
    'Toprak',
    'Sistem',
    'Sensör',
  ];

  static const _stepSubtitles = [
    'Tarlanın adı, ekili ürün, ekim tarihi ve büyüklüğü',
    'Toprak tipi, çakıl oranı, kök derinliği ve isteğe bağlı analiz değerleri',
    'Mevcut sulama hattınız, bağlantı tipi ve saatlik su debisi',
    'Varsa toprak nem sensörleri ve son kurulum özeti',
  ];

  final _stepFormKeys = List.generate(4, (_) => GlobalKey<FormState>());
  final _scrollCtrl = ScrollController();

  final _nameCtrl = TextEditingController();
  final _dateCtrl = TextEditingController();
  final _areaCtrl = TextEditingController();
  final _countCtrl = TextEditingController();
  final _perCtrl = TextEditingController();
  final _organicCtrl = TextEditingController();
  final _ecCtrl = TextEditingController();
  final _rootCtrl = TextEditingController();
  final _flowCtrl = TextEditingController();
  final _depth1Ctrl = TextEditingController();
  final _depth2Ctrl = TextEditingController();

  int _step = 0;
  int _maxReachedStep = 0;

  Crop? _crop;
  DateTime? _planting;
  Region? _region;
  SoilTexture? _soil;
  GravelLevel? _gravel;
  SystemType? _system;
  IntegrationMode? _integrationMode;
  int? _sensorCount;
  _AreaMode _areaMode = _AreaMode.total;

  bool _saving = false;

  bool get _editing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final p = widget.initial;
    if (p == null) return;
    _maxReachedStep = 3;
    _nameCtrl.text = p.name;
    _crop = p.crop;
    _planting = p.plantingDate;
    _dateCtrl.text = _formatDate(p.plantingDate);
    _region = p.region;
    if (p.parcelCount != null && p.perParcelDekar != null) {
      _areaMode = _AreaMode.perParcel;
      _countCtrl.text = p.parcelCount.toString();
      _perCtrl.text = _fmt(p.perParcelDekar!);
    } else {
      _areaCtrl.text = _fmt(p.areaDekar);
    }
    _soil = p.soilTexture;
    _gravel = p.gravel;
    _organicCtrl.text = p.organicMatterPercent == null
        ? ''
        : _fmt(p.organicMatterPercent!);
    _ecCtrl.text = p.salinityEc == null ? '' : _fmt(p.salinityEc!);
    _rootCtrl.text = _fmt(p.rootDepthCm);
    _system = p.systemType;
    _integrationMode = p.systemType == SystemType.floodSurface
        ? IntegrationMode.advisory
        : p.integrationMode;
    _flowCtrl.text = _fmt(p.flowM3PerHour);
    _sensorCount = p.sensorCount;
    if (p.sensorDepthsCm.isNotEmpty) {
      final sorted = [...p.sensorDepthsCm]..sort();
      _depth1Ctrl.text = sorted.first.toString();
      if (sorted.length >= 2) {
        _depth2Ctrl.text = sorted.last.toString();
      }
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    for (final c in [
      _nameCtrl,
      _dateCtrl,
      _areaCtrl,
      _countCtrl,
      _perCtrl,
      _organicCtrl,
      _ecCtrl,
      _rootCtrl,
      _flowCtrl,
      _depth1Ctrl,
      _depth2Ctrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  static String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.'
      '${d.month.toString().padLeft(2, '0')}.${d.year}';

  static double? _num(String? s) =>
      double.tryParse((s ?? '').trim().replaceAll(',', '.'));

  double? get _totalDekar {
    if (_areaMode == _AreaMode.total) return _num(_areaCtrl.text);
    final count = int.tryParse(_countCtrl.text.trim());
    final per = _num(_perCtrl.text);
    if (count == null || per == null) return null;
    return count * per;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _planting ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 1, 12, 31),
    );
    if (picked == null) return;
    setState(() {
      _planting = picked;
      _dateCtrl.text = _formatDate(picked);
    });
  }

  void _onCropChanged(Crop? crop) {
    setState(() {
      _crop = crop;
      if (crop != null) {
        _rootCtrl.text = crop.defaultRootDepthCm.toString();
        if (_nameCtrl.text.trim().isEmpty) {
          _nameCtrl.text = '${crop.label} Tarlası';
        }
      }
    });
  }

  /// İki kutuya girilen pozitif derinlikleri otomatik [üst, derin] sırasına koyar.
  List<int>? get _sortedSensorDepths {
    final d1 = int.tryParse(_depth1Ctrl.text.trim());
    final d2 = int.tryParse(_depth2Ctrl.text.trim());
    if (d1 == null || d2 == null) return null;
    if (d1 < 1 || d1 > 250 || d2 < 1 || d2 > 250 || d1 == d2) return null;
    return d1 < d2 ? [d1, d2] : [d2, d1];
  }

  String? _depthFieldValidator(String? v, TextEditingController other) {
    final n = int.tryParse((v ?? '').trim());
    if (n == null || n < 1 || n > 250) {
      return '1–250 cm girin';
    }
    final otherVal = int.tryParse(other.text.trim());
    if (otherVal != null && otherVal == n) {
      return 'Farklı değer girin';
    }
    return null;
  }

  String? _positive(String? v) {
    final n = _num(v);
    return (n == null || n <= 0) ? '0’dan büyük geçerli bir değer girin' : null;
  }

  String? _positiveInt(String? v) {
    final n = int.tryParse((v ?? '').trim());
    return (n == null || n < 1 || n > 999) ? 'Geçerli bir sayı girin' : null;
  }

  String? _optionalRange(String? v, double min, double max) {
    if ((v ?? '').trim().isEmpty) return null;
    final n = _num(v);
    if (n == null || n < min || n > max) {
      return '$min ile $max arasında bir değer girin';
    }
    return null;
  }

  bool get _hasNoInstalledSystem => _system == SystemType.floodSurface;

  bool _isStepDataComplete(int s) => switch (s) {
    0 =>
      _nameCtrl.text.trim().isNotEmpty &&
          _crop != null &&
          _planting != null &&
          _region != null &&
          (_totalDekar ?? 0) > 0,
    1 =>
      _soil != null &&
          _gravel != null &&
          (_num(_rootCtrl.text) ?? 0) >= 10 &&
          (_num(_rootCtrl.text) ?? 0) <= 300 &&
          _optionalRange(_organicCtrl.text, 0, 100) == null &&
          _optionalRange(_ecCtrl.text, 0, 100) == null,
    2 =>
      _system != null &&
          (_hasNoInstalledSystem || _integrationMode != null) &&
          (_num(_flowCtrl.text) ?? 0) > 0,
    3 =>
      _sensorCount != null &&
          (_sensorCount == 0 || _sortedSensorDepths != null),
    _ => false,
  };

  bool _validateCurrentStep() {
    return _stepFormKeys[_step].currentState?.validate() ?? true;
  }

  void _scrollToTop() {
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    }
  }

  void _goToStep(int target) {
    FocusScope.of(context).unfocus();
    if (target == _step) return;
    if (target > _step && !_editing) {
      if (!_validateCurrentStep()) return;
    }
    setState(() {
      _step = target;
      if (target > _maxReachedStep) _maxReachedStep = target;
    });
    _scrollToTop();
  }

  void _nextStep() {
    FocusScope.of(context).unfocus();
    if (!_validateCurrentStep()) return;
    if (_step < 3) {
      setState(() {
        _step++;
        if (_step > _maxReachedStep) _maxReachedStep = _step;
      });
      _scrollToTop();
    } else {
      _submit();
    }
  }

  void _prevStep() {
    FocusScope.of(context).unfocus();
    if (_step > 0) {
      setState(() => _step--);
      _scrollToTop();
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_validateCurrentStep()) return;

    // Tüm adımların eksiksiz olduğunu kontrol et; eksik adım varsa ona git.
    for (var i = 0; i < 4; i++) {
      if (!_isStepDataComplete(i)) {
        setState(() {
          _step = i;
        });
        _scrollToTop();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _stepFormKeys[i].currentState?.validate();
        });
        return;
      }
    }

    final perParcel = _areaMode == _AreaMode.perParcel;
    final now = DateTime.now();
    final effectiveMode = _hasNoInstalledSystem
        ? IntegrationMode.advisory
        : _integrationMode!;
    final profile = ParcelProfile(
      id: widget.initial?.id ?? 'field-${now.microsecondsSinceEpoch}',
      name: _nameCtrl.text.trim(),
      crop: _crop!,
      plantingDate: _planting!,
      region: _region!,
      areaDekar: _totalDekar!,
      parcelCount: perParcel ? int.parse(_countCtrl.text.trim()) : null,
      perParcelDekar: perParcel ? _num(_perCtrl.text) : null,
      soilTexture: _soil!,
      gravel: _gravel!,
      organicMatterPercent: _organicCtrl.text.trim().isEmpty
          ? null
          : _num(_organicCtrl.text),
      salinityEc: _ecCtrl.text.trim().isEmpty ? null : _num(_ecCtrl.text),
      rootDepthCm: _num(_rootCtrl.text)!,
      systemType: _system!,
      integrationMode: effectiveMode,
      flowM3PerHour: _num(_flowCtrl.text)!,
      sensorCount: _sensorCount!,
      sensorDepthsCm: _sensorCount == 0
          ? const []
          : (_sortedSensorDepths ?? const []),
      learningState:
          widget.initial?.learningState ?? const FieldLearningState(),
      hourlyPumpCostTl: widget.initial?.hourlyPumpCostTl,
    );

    setState(() => _saving = true);
    try {
      await widget.onSave(profile);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // --- UI Yardımcıları ---

  static const _gap = SizedBox(height: 16);

  Widget _dropdown<T>({
    required String label,
    required T? value,
    required List<T> items,
    required String Function(T) text,
    required ValueChanged<T?> onChanged,
    required String errorText,
  }) {
    return FormField<T>(
      key: ValueKey('dd_${label}_${value ?? 'none'}'),
      initialValue: value,
      validator: (v) => v == null ? errorText : null,
      builder: (state) => DropdownMenu<T>(
        expandedInsets: EdgeInsets.zero,
        initialSelection: value,
        label: Text(label),
        requestFocusOnTap: false,
        enableSearch: false,
        enableFilter: false,
        menuHeight: 280,
        errorText: state.errorText,
        dropdownMenuEntries: [
          for (final i in items) DropdownMenuEntry<T>(value: i, label: text(i)),
        ],
        onSelected: (v) {
          state.didChange(v);
          onChanged(v);
        },
      ),
    );
  }

  Widget _numberField({
    required TextEditingController controller,
    required String label,
    String? suffix,
    String? helper,
    bool integerOnly = false,
    ValueChanged<String>? onChanged,
    required String? Function(String?) validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: integerOnly
          ? TextInputType.number
          : const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
          integerOnly ? RegExp(r'[0-9]') : RegExp(r'[0-9.,]'),
        ),
      ],
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        helperText: helper,
        helperMaxLines: 3,
      ),
      onChanged: onChanged,
      validator: validator,
    );
  }

  Widget _stepIndicatorBar() {
    return Container(
      color: AppPalette.forestDark,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: InkWell(
                    onTap: (_editing || i <= _maxReachedStep)
                        ? () => _goToStep(i)
                        : null,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 7,
                        horizontal: 4,
                      ),
                      decoration: BoxDecoration(
                        color: i == _step
                            ? Colors.white
                            : (i < _step || (_editing && _isStepDataComplete(i))
                                  ? Colors.white.withValues(alpha: 0.18)
                                  : Colors.white.withValues(alpha: 0.08)),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        children: [
                          Text(
                            '${i + 1}. ${_stepTitles[i]}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: i == _step
                                  ? AppPalette.forestDark
                                  : Colors.white.withValues(
                                      alpha: (i <= _maxReachedStep || _editing)
                                          ? 0.95
                                          : 0.50,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (_step + 1) / 4.0,
              minHeight: 4,
              backgroundColor: Colors.white.withValues(alpha: 0.16),
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFFA7F3D0),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepCardHeader(int idx) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            StatusPill(
              label: 'ADIM ${idx + 1} / 4',
              color: AppPalette.primaryGreen,
            ),
            if (_editing) ...[
              const SizedBox(width: 8),
              const Text(
                'Üstten istediğiniz adıma geçebilirsiniz',
                style: TextStyle(fontSize: 11, color: AppPalette.mutedText),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Text(
          _stepTitles[idx],
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w900,
            color: AppPalette.darkText,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _stepSubtitles[idx],
          style: const TextStyle(
            fontSize: 13,
            color: AppPalette.mutedText,
            height: 1.35,
          ),
        ),
      ],
    );
  }

  Widget _areaSection() {
    final total = _totalDekar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Tarla Büyüklüğü Giriş Şekli',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: AppPalette.mutedText,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<_AreaMode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: _AreaMode.total, label: Text('Toplam alan')),
              ButtonSegment(
                value: _AreaMode.perParcel,
                label: Text('Parsel × dekar'),
              ),
            ],
            selected: {_areaMode},
            onSelectionChanged: (s) => setState(() => _areaMode = s.first),
          ),
        ),
        _gap,
        if (_areaMode == _AreaMode.total)
          _numberField(
            controller: _areaCtrl,
            label: 'Toplam alan',
            suffix: 'dekar',
            helper: '1 dekar = 1.000 m² (1 dönüm).',
            validator: _positive,
          )
        else ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _numberField(
                  controller: _countCtrl,
                  label: 'Parsel sayısı',
                  integerOnly: true,
                  helper: 'Toplam parça sayısı',
                  onChanged: (_) => setState(() {}),
                  validator: _positiveInt,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _numberField(
                  controller: _perCtrl,
                  label: 'Her parselin alanı',
                  suffix: 'dekar',
                  helper: '1 parça (dekar)',
                  onChanged: (_) => setState(() {}),
                  validator: _positive,
                ),
              ),
            ],
          ),
          if (total != null && total > 0)
            Padding(
              padding: const EdgeInsets.only(top: 10, left: 4),
              child: Text(
                'Toplam alan: ${_fmt(total)} dekar',
                style: const TextStyle(
                  color: AppPalette.primaryGreen,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildStep0() {
    return Form(
      key: _stepFormKeys[0],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _stepCardHeader(0),
          const SizedBox(height: 18),
          TextFormField(
            controller: _nameCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Tarla adı',
              hintText: 'Örn. Dere Kenarı Domates',
              helperText: 'Tarlalarınızı ayırmak için kısa bir isim yazın.',
              helperMaxLines: 3,
            ),
            validator: (v) => (v == null || v.trim().isEmpty)
                ? 'Tarlaya kısa bir ad yazın'
                : null,
          ),
          _gap,
          _dropdown<Crop>(
            label: 'Ürün',
            value: _crop,
            items: Crop.values,
            text: (c) => c.label,
            onChanged: _onCropChanged,
            errorText: 'Ürün seçin',
          ),
          _gap,
          TextFormField(
            controller: _dateCtrl,
            readOnly: true,
            onTap: _pickDate,
            decoration: const InputDecoration(
              labelText: 'Ekim tarihi',
              suffixIcon: Icon(Icons.calendar_today_outlined),
              helperText: 'Ürünü ektiğiniz tarih; büyüme dönemini belirler.',
              helperMaxLines: 3,
            ),
            validator: (_) =>
                _planting == null ? 'Ekim tarihini seçin' : null,
          ),
          _gap,
          _dropdown<Region>(
            label: 'Bölge',
            value: _region,
            items: Region.values,
            text: (r) => r.label,
            onChanged: (v) => setState(() => _region = v),
            errorText: 'Bölge seçin',
          ),
          _gap,
          _areaSection(),
        ],
      ),
    );
  }

  Widget _buildStep1() {
    return Form(
      key: _stepFormKeys[1],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _stepCardHeader(1),
          const SizedBox(height: 18),
          _dropdown<SoilTexture>(
            label: 'Toprak bünye sınıfı',
            value: _soil,
            items: SoilTexture.values,
            text: (s) => s.label,
            onChanged: (v) => setState(() => _soil = v),
            errorText: 'Bünye sınıfını seçin',
          ),
          _gap,
          _dropdown<GravelLevel>(
            label: 'Çakıl oranı',
            value: _gravel,
            items: GravelLevel.values,
            text: (g) => g.label,
            onChanged: (v) => setState(() => _gravel = v),
            errorText: 'Çakıl oranını seçin',
          ),
          _gap,
          _numberField(
            controller: _rootCtrl,
            label: 'Kök derinliği',
            suffix: 'cm',
            helper: 'Ürüne göre otomatik gelir, değiştirebilirsiniz.',
            validator: (v) {
              final n = _num(v);
              return (n == null || n < 10 || n > 300)
                  ? '10 ile 300 cm arasında geçerli bir değer girin'
                  : null;
            },
          ),
          _gap,
          _numberField(
            controller: _organicCtrl,
            label: 'Organik madde (isteğe bağlı)',
            suffix: '%',
            helper: 'Analiz raporunda varsa girin; yoksa boş bırakın.',
            validator: (v) => _optionalRange(v, 0, 100),
          ),
          _gap,
          _numberField(
            controller: _ecCtrl,
            label: 'Tuzluluk, EC (isteğe bağlı)',
            suffix: 'dS/m',
            helper: 'Analiz raporunda varsa girin; yoksa boş bırakın.',
            validator: (v) => _optionalRange(v, 0, 100),
          ),
        ],
      ),
    );
  }

  Widget _buildStep2() {
    final noSystem = _hasNoInstalledSystem;
    return Form(
      key: _stepFormKeys[2],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _stepCardHeader(2),
          const SizedBox(height: 18),
          _dropdown<SystemType>(
            label: 'Mevcut sulama sistemi',
            value: _system,
            items: SystemType.formOptions,
            text: (s) => s.label,
            onChanged: (v) => setState(() {
              _system = v;
              if (v == SystemType.floodSurface) {
                _integrationMode = IntegrationMode.advisory;
              }
            }),
            errorText: 'Sistem tipini seçin',
          ),
          _gap,
          if (noSystem)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppPalette.softGreenBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppPalette.primaryGreen.withValues(alpha: 0.2),
                ),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.notifications_active_outlined,
                    size: 18,
                    color: AppPalette.primaryGreen,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Kurulu bir sistem olmadığı için sulama kararları telefonunuza bildirim olarak gelir.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppPalette.darkText,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            _dropdown<IntegrationMode>(
              label: 'Bağlantı biçimi',
              value: _integrationMode,
              items: IntegrationMode.values,
              text: (m) => m.label,
              onChanged: (v) => setState(() => _integrationMode = v),
              errorText: 'Bağlantı biçimini seçin',
            ),
            if (_integrationMode != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppPalette.softGreenBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppPalette.primaryGreen.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.hub_outlined,
                      size: 18,
                      color: AppPalette.primaryGreen,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _integrationMode!.description,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppPalette.darkText,
                          height: 1.38,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
          _gap,
          _numberField(
            controller: _flowCtrl,
            label: noSystem ? 'Yaklaşık su debisi' : 'Sistem debisi',
            suffix: 'm³/saat',
            helper: noSystem
                ? 'Pompa veya kanaldan 1 saatte gelen su (ton/saat).'
                : 'Pompanın 1 saatte verdiği su miktarı (ton/saat).',
            validator: _positive,
          ),
        ],
      ),
    );
  }

  Widget _buildStep3() {
    final total = _totalDekar;
    final sortedDepths = _sortedSensorDepths;

    return Form(
      key: _stepFormKeys[3],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _stepCardHeader(3),
          const SizedBox(height: 18),
          _dropdown<int>(
            label: 'Toprak nemi sensör çifti sayısı',
            value: _sensorCount,
            items: const [0, 1, 2, 3],
            text: (n) => n == 0 ? '0 (Sensör yok - elle gözlem)' : '$n çift',
            onChanged: (v) => setState(() {
              _sensorCount = v;
              if (v == 0) {
                _depth1Ctrl.clear();
                _depth2Ctrl.clear();
              }
            }),
            errorText: 'Sensör çifti sayısını seçin',
          ),
          _gap,
          if (_sensorCount == 0)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppPalette.softGreenBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppPalette.primaryGreen.withValues(alpha: 0.2),
                ),
              ),
              child: const Text(
                'Sensör takılı değilse ana ekranda "Toprağın tavı bugün nasıl?" seçimi açılır.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppPalette.darkText,
                  height: 1.4,
                ),
              ),
            )
          else if (_sensorCount != null) ...[
            const Text(
              'Sensör gömme derinlikleri (cm)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppPalette.darkText,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Küçük sayı üst sensör, büyük sayı derin sensör olarak otomatik ayrılır.',
              style: TextStyle(fontSize: 12, color: AppPalette.mutedText),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _numberField(
                    controller: _depth1Ctrl,
                    label: '1. Derinlik',
                    suffix: 'cm',
                    integerOnly: true,
                    onChanged: (_) => setState(() {}),
                    validator: (v) => _depthFieldValidator(v, _depth2Ctrl),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _numberField(
                    controller: _depth2Ctrl,
                    label: '2. Derinlik',
                    suffix: 'cm',
                    integerOnly: true,
                    onChanged: (_) => setState(() {}),
                    validator: (v) => _depthFieldValidator(v, _depth1Ctrl),
                  ),
                ),
              ],
            ),
            if (sortedDepths != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: AppPalette.softGreenBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.vertical_align_center_rounded,
                      size: 16,
                      color: AppPalette.primaryGreen,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Üst sensör: ${sortedDepths[0]} cm  ·  Derin sensör: ${sortedDepths[1]} cm',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppPalette.forestDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
          const SizedBox(height: 22),
          // Kurulum Özeti Kartı
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppPalette.background,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppPalette.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'KISA KURULUM ÖZETİ',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: AppPalette.mutedText,
                  ),
                ),
                const SizedBox(height: 8),
                _SummaryLine(
                  'Tarla',
                  _nameCtrl.text.trim().isEmpty ? '—' : _nameCtrl.text.trim(),
                ),
                _SummaryLine(
                  'Ürün & Alan',
                  '${_crop?.label ?? "—"} · ${total != null && total > 0 ? "${_fmt(total)} dekar" : "—"}',
                ),
                _SummaryLine(
                  'Toprak',
                  '${_soil?.label ?? "—"} · Kök ${_rootCtrl.text.isEmpty ? "—" : "${_rootCtrl.text} cm"}',
                ),
                _SummaryLine(
                  'Sistem',
                  '${_system?.label ?? "—"} (${_integrationMode?.shortLabel ?? "—"}) · ${_flowCtrl.text.isEmpty ? "—" : "${_flowCtrl.text} m³/saat"}',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final keyboard = math.max(0.0, mq.viewInsets.bottom - mq.padding.bottom);
    final isLast = _step == 3;

    return Scaffold(
      backgroundColor: AppPalette.background,
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Text(
          _editing ? 'Tarla Bilgileri' : 'Tarla Kurulumu',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (_editing)
            TextButton(
              onPressed: _saving ? null : _submit,
              child: const Text(
                'Kaydet',
                style: TextStyle(
                  color: Color(0xFFA7F3D0),
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          _stepIndicatorBar(),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: math.max(_saveBarHeight, keyboard),
                    ),
                    child: SingleChildScrollView(
                      controller: _scrollCtrl,
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
                      child: Center(
                        heightFactor: 1.0,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 760),
                          child: Container(
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: AppPalette.cardBorder),
                            ),
                            child: switch (_step) {
                              0 => _buildStep0(),
                              1 => _buildStep1(),
                              2 => _buildStep2(),
                              _ => _buildStep3(),
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(
                        top: BorderSide(color: AppPalette.cardBorder),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: SafeArea(
                      top: false,
                      child: Center(
                        heightFactor: 1.0,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 760),
                          child: Row(
                            children: [
                              if (_step > 0) ...[
                                SizedBox(
                                  height: 50,
                                  child: OutlinedButton.icon(
                                    onPressed: _saving ? null : _prevStep,
                                    style: OutlinedButton.styleFrom(
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.arrow_back_rounded,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Geri',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                              ],
                              Expanded(
                                child: SizedBox(
                                  height: 50,
                                  child: FilledButton(
                                    onPressed: _saving ? null : _nextStep,
                                    style: FilledButton.styleFrom(
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                    child: _saving
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.5,
                                              color: Colors.white,
                                            ),
                                          )
                                        : Text(
                                            isLast
                                                ? (_editing
                                                      ? 'Değişiklikleri Kaydet'
                                                      : 'Kurulumu Tamamla')
                                                : 'Kaydet ve İlerle',
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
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

class _SummaryLine extends StatelessWidget {
  const _SummaryLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppPalette.mutedText,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12.5,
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
