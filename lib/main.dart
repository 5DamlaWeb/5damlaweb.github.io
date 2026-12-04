import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'models/parcel_profile.dart';
import 'models/user_account.dart';
import 'screens/auth_screen.dart';
import 'screens/fields_hub_screen.dart';
import 'screens/home_screen.dart';
import 'screens/parcel_setup_screen.dart';
import 'services/auth_service.dart';
import 'services/irrigation_service.dart';
import 'services/parcel_storage.dart';
import 'services/scenario_presets.dart';
import 'services/sensor_data_source.dart';

void main() {
  // Online + Offline Hibrit LightGBM karar motoru doğrudan tarayıcıda (istemci tarafında)
  // çalışır; kimlik doğrulama ve çoklu tarla kaydı tarayıcı yerel depolamasında saklanır.
  runApp(
    AkilliSulamaApp(
      service: TrainedMlIrrigationService(),
      storage: SharedPrefsParcelStorage(),
      sensorSource: RandomSensorDataSource(),
      authService: SharedPrefsAuthService(),
    ),
  );
}

class AkilliSulamaApp extends StatelessWidget {
  AkilliSulamaApp({
    super.key,
    required this.service,
    required this.storage,
    required this.sensorSource,
    AuthService? authService,
  }) : authService = authService ?? SharedPrefsAuthService();

  final IrrigationService service;
  final ParcelStorage storage;
  final SensorDataSource sensorSource;
  final AuthService authService;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.12)),
    );

    return MaterialApp(
      title: '5Damla · Akıllı Sulama',
      debugShowCheckedModeBanner: false,
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: {
          PointerDeviceKind.mouse,
          PointerDeviceKind.touch,
          PointerDeviceKind.trackpad,
          PointerDeviceKind.stylus,
        },
      ),
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF237A3B),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F7F4),
        appBarTheme: const AppBarTheme(
          centerTitle: false,
          backgroundColor: Color(0xFF0D351C),
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: Colors.black.withValues(alpha: 0.06)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: border,
          enabledBorder: border,
        ),
        // Açılır listeler her zaman alanın hemen altında açılır.
        dropdownMenuTheme: DropdownMenuThemeData(
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            border: border,
            enabledBorder: border,
          ),
          menuStyle: MenuStyle(
            backgroundColor: const WidgetStatePropertyAll(Colors.white),
            surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
      ),
      home: _AppRoot(
        service: service,
        storage: storage,
        sensorSource: sensorSource,
        authService: authService,
      ),
    );
  }
}

/// Akış: Giriş/Kayıt -> Tarlalarım (Hub) -> Seçili Tarla (Bugün / Tasarruf / Tarlam).
class _AppRoot extends StatefulWidget {
  const _AppRoot({
    required this.service,
    required this.storage,
    required this.sensorSource,
    required this.authService,
  });

  final IrrigationService service;
  final ParcelStorage storage;
  final SensorDataSource sensorSource;
  final AuthService authService;

  @override
  State<_AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<_AppRoot> {
  UserAccount? _user;
  List<ParcelProfile> _parcels = const [];
  String? _activeParcelId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final user = await widget.authService.getCurrentUser();
    final parcels = user == null
        ? const <ParcelProfile>[]
        : await widget.storage.loadAll(user.id);
    if (!mounted) return;
    setState(() {
      _user = user;
      _parcels = parcels;
      _activeParcelId = null;
      _loading = false;
    });
  }

  Future<void> _onAuthenticated(UserAccount user) async {
    setState(() => _loading = true);
    final parcels = await widget.storage.loadAll(user.id);
    if (!mounted) return;
    setState(() {
      _user = user;
      _parcels = parcels;
      _activeParcelId = null;
      _loading = false;
    });
  }

  Future<void> _logout() async {
    await widget.authService.logout();
    if (!mounted) return;
    setState(() {
      _user = null;
      _parcels = const [];
      _activeParcelId = null;
    });
  }

  Future<void> _upsertParcel(
    ParcelProfile profile, {
    bool openAfterSave = false,
  }) async {
    final user = _user;
    if (user == null) return;
    final updated = await widget.storage.upsert(user.id, profile);
    if (!mounted) return;
    setState(() {
      _parcels = updated;
      if (openAfterSave) _activeParcelId = profile.id;
    });
  }

  Future<void> _deleteParcel(ParcelProfile parcel) async {
    final user = _user;
    if (user == null) return;
    final updated = await widget.storage.delete(user.id, parcel.id);
    if (!mounted) return;
    setState(() {
      _parcels = updated;
      if (_activeParcelId == parcel.id) {
        _activeParcelId = null;
      }
    });
  }

  Future<void> _addSampleParcel() async {
    final sample = ParcelProfile.sampleDemo(index: _parcels.length + 1);
    await _upsertParcel(sample, openAfterSave: true);
  }

  Future<void> _loadScenarioPack() async {
    final user = _user;
    if (user == null) return;
    final starters = ScenarioPresets.buildStarterScenarioParcels();
    final existingIds = {for (final p in _parcels) p.id};
    final merged = [
      ..._parcels,
      for (final s in starters)
        if (!existingIds.contains(s.id)) s,
    ];
    await widget.storage.saveAll(user.id, merged);
    if (!mounted) return;
    setState(() => _parcels = merged);
  }

  void _openAddParcelWizard() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => ParcelSetupScreen(
          onSave: (p) async {
            await _upsertParcel(p, openAfterSave: true);
            if (ctx.mounted) Navigator.of(ctx).pop();
          },
        ),
      ),
    );
  }

  void _openEditParcelWizard(ParcelProfile target) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => ParcelSetupScreen(
          initial: target,
          onSave: (p) async {
            await _upsertParcel(p);
            if (ctx.mounted) Navigator.of(ctx).pop();
          },
        ),
      ),
    );
  }

  ParcelProfile? get _activeParcel {
    final id = _activeParcelId;
    if (id == null) return null;
    for (final p in _parcels) {
      if (p.id == id) return p;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final user = _user;
    if (user == null) {
      return AuthScreen(
        authService: widget.authService,
        onAuthenticated: _onAuthenticated,
      );
    }

    final active = _activeParcel;
    if (active == null) {
      return FieldsHubScreen(
        user: user,
        parcels: _parcels,
        onSelectParcel: (p) => setState(() => _activeParcelId = p.id),
        onAddParcel: _openAddParcelWizard,
        onAddSampleParcel: _addSampleParcel,
        onLoadScenarioPack: _loadScenarioPack,
        onEditParcel: _openEditParcelWizard,
        onDeleteParcel: _deleteParcel,
        onLogout: _logout,
      );
    }

    return HomeScreen(
      key: ValueKey(active.id),
      user: user,
      profile: active,
      allParcels: _parcels,
      service: widget.service,
      sensorSource: widget.sensorSource,
      onSelectParcel: (p) => setState(() => _activeParcelId = p.id),
      onAddParcel: _openAddParcelWizard,
      onEdit: () => _openEditParcelWizard(active),
      onDeleteParcel: () => _deleteParcel(active),
      onBackToHub: () => setState(() => _activeParcelId = null),
      onLogout: _logout,
      onUpdateProfile: (p) => _upsertParcel(p),
    );
  }
}
