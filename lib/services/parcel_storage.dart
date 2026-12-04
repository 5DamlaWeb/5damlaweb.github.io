import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/parcel_profile.dart';
import 'scenario_presets.dart';

/// Kullanıcı başına birden fazla tarla profilini telefonda saklar.
abstract class ParcelStorage {
  Future<List<ParcelProfile>> loadAll(String farmerId);
  Future<void> saveAll(String farmerId, List<ParcelProfile> profiles);

  Future<List<ParcelProfile>> upsert(
    String farmerId,
    ParcelProfile profile,
  ) async {
    final list = List<ParcelProfile>.from(await loadAll(farmerId));
    final idx = list.indexWhere((p) => p.id == profile.id);
    if (idx >= 0) {
      list[idx] = profile;
    } else {
      list.add(profile);
    }
    await saveAll(farmerId, list);
    return list;
  }

  Future<List<ParcelProfile>> delete(String farmerId, String parcelId) async {
    final list = (await loadAll(farmerId))
        .where((p) => p.id != parcelId)
        .toList();
    await saveAll(farmerId, list);
    return list;
  }
}

class SharedPrefsParcelStorage extends ParcelStorage {
  static const _legacySingleKey = 'parcel_profile_v1';
  static String _keyFor(String farmerId) => 'parcel_profiles_v2_$farmerId';
  static String _seededKeyFor(String farmerId) =>
      'scenario_pack_seeded_v1_$farmerId';

  @override
  Future<List<ParcelProfile>> loadAll(String farmerId) async {
    final prefs = await SharedPreferences.getInstance();
    var list = <ParcelProfile>[];
    final raw = prefs.getString(_keyFor(farmerId));
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List;
        list = [
          for (final item in decoded)
            ParcelProfile.fromJson(item as Map<String, dynamic>),
        ];
      } catch (_) {
        list = [];
      }
    } else {
      // Eski tek-parsel kaydı varsa yeni çoklu tarla yapısına otomatik taşı.
      final legacyRaw = prefs.getString(_legacySingleKey);
      if (legacyRaw != null && legacyRaw.isNotEmpty) {
        try {
          final migrated = ParcelProfile.fromJson(
            jsonDecode(legacyRaw) as Map<String, dynamic>,
          );
          list = [migrated];
          await prefs.remove(_legacySingleKey);
        } catch (_) {
          // Bozuk eski kaydı yoksay.
        }
      }
    }

    // Uygulama ilk yüklendiğinde veya güncellendiğinde 7 hazır senaryo tarlasını
    // bir kez otomatik ekle (kullanıcı silerse tekrar zorla eklenmez).
    final seeded = prefs.getBool(_seededKeyFor(farmerId)) ?? false;
    if (!seeded) {
      final starters = ScenarioPresets.buildStarterScenarioParcels();
      final existingIds = {for (final p in list) p.id};
      final merged = [
        ...list,
        for (final s in starters)
          if (!existingIds.contains(s.id)) s,
      ];
      await saveAll(farmerId, merged);
      await prefs.setBool(_seededKeyFor(farmerId), true);
      return merged;
    }

    return list;
  }

  @override
  Future<void> saveAll(String farmerId, List<ParcelProfile> profiles) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyFor(farmerId),
      jsonEncode([for (final p in profiles) p.toJson()]),
    );
  }
}

class InMemoryParcelStorage extends ParcelStorage {
  final Map<String, List<ParcelProfile>> _store = {};

  @override
  Future<List<ParcelProfile>> loadAll(String farmerId) async =>
      List<ParcelProfile>.from(_store[farmerId] ?? const []);

  @override
  Future<void> saveAll(String farmerId, List<ParcelProfile> profiles) async {
    _store[farmerId] = List<ParcelProfile>.from(profiles);
  }
}
