import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_account.dart';

/// Kimlik doğrulama hatası (ekranda doğrudan kullanıcıya gösterilir).
class AuthException implements Exception {
  const AuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Kimlik doğrulama arayüzü.
///
/// TODO(AUTH-BACKEND): Backend tarafında gerçek giriş/kayıt API'si hazır
/// olduğunda bu arayüzü uygulayan `ApiAuthService` yazılıp `lib/main.dart`
/// içinde değiştirilebilir; ekranlarda değişiklik gerekmez.
abstract class AuthService {
  Future<UserAccount?> getCurrentUser();

  Future<UserAccount> login({
    required String identifier,
    required String password,
  });

  Future<UserAccount> register({
    required String fullName,
    required String identifier,
    required String password,
  });

  Future<void> logout();
}

String _normalizeIdentifier(String raw) => raw.trim().toLowerCase();

/// Cihaz içi yerel kullanıcı veritabanı (`SharedPreferences` üzerinde JSON).
/// Backend'e dokunmadan tam giriş / kayıt / çıkış deneyimi sağlar.
class SharedPrefsAuthService implements AuthService {
  static const _usersKey = 'local_auth_users_v1';
  static const _currentUserIdKey = 'local_auth_current_user_id_v1';
  static const _defaultFarmerSeededKey = 'default_farmer_seeded_v1';

  Future<List<UserAccount>> _loadUsers(SharedPreferences prefs) async {
    final raw = prefs.getString(_usersKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List;
      return [
        for (final item in decoded)
          UserAccount.fromJson(item as Map<String, dynamic>),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveUsers(
    SharedPreferences prefs,
    List<UserAccount> users,
  ) async {
    await prefs.setString(
      _usersKey,
      jsonEncode([for (final u in users) u.toJson()]),
    );
  }

  @override
  Future<UserAccount?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final users = await _loadUsers(prefs);
    final id = prefs.getString(_currentUserIdKey);
    if (id != null) {
      for (final u in users) {
        if (u.id == id) return u;
      }
    }

    // Uygulama cihaza ilk yüklendiğinde hiç hesap yoksa hazır çiftçi hesabıyla
    // doğrudan açılır; böylece örnek senaryolar anında incelenebilir.
    final alreadySeeded = prefs.getBool(_defaultFarmerSeededKey) ?? false;
    if (!alreadySeeded && users.isEmpty) {
      final demoUser = UserAccount(
        id: 'farmer-demo-starter',
        fullName: 'Örnek Çiftçi',
        identifier: '05550000000',
        password: '1234',
        createdAt: DateTime.now(),
      );
      await _saveUsers(prefs, [demoUser]);
      await prefs.setString(_currentUserIdKey, demoUser.id);
      await prefs.setBool(_defaultFarmerSeededKey, true);
      return demoUser;
    }
    return null;
  }

  @override
  Future<UserAccount> login({
    required String identifier,
    required String password,
  }) async {
    final norm = _normalizeIdentifier(identifier);
    final prefs = await SharedPreferences.getInstance();
    final users = await _loadUsers(prefs);
    for (final u in users) {
      if (_normalizeIdentifier(u.identifier) == norm) {
        if (u.password != password) {
          throw const AuthException('Şifre hatalı. Lütfen tekrar deneyin.');
        }
        await prefs.setString(_currentUserIdKey, u.id);
        return u;
      }
    }
    throw const AuthException(
      'Bu telefon veya e-posta ile kayıtlı hesap bulunamadı.',
    );
  }

  @override
  Future<UserAccount> register({
    required String fullName,
    required String identifier,
    required String password,
  }) async {
    final cleanName = fullName.trim();
    final cleanId = identifier.trim();
    final norm = _normalizeIdentifier(cleanId);

    if (cleanName.length < 2) {
      throw const AuthException('Lütfen adınızı ve soyadınızı yazın.');
    }
    if (cleanId.length < 4) {
      throw const AuthException('Geçerli bir telefon veya e-posta girin.');
    }
    if (password.length < 4) {
      throw const AuthException('Şifre en az 4 karakter olmalıdır.');
    }

    final prefs = await SharedPreferences.getInstance();
    final users = await _loadUsers(prefs);
    final exists = users.any((u) => _normalizeIdentifier(u.identifier) == norm);
    if (exists) {
      throw const AuthException(
        'Bu telefon veya e-posta ile zaten bir hesap var. Giriş yapın.',
      );
    }

    final now = DateTime.now();
    final user = UserAccount(
      id: 'farmer-${now.microsecondsSinceEpoch}',
      fullName: cleanName,
      identifier: cleanId,
      password: password,
      createdAt: now,
    );
    await _saveUsers(prefs, [...users, user]);
    await prefs.setString(_currentUserIdKey, user.id);
    return user;
  }

  @override
  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_currentUserIdKey);
  }
}

/// Testler için bellek içi kimlik doğrulama servisi.
class InMemoryAuthService implements AuthService {
  InMemoryAuthService({UserAccount? initialUser})
      : _currentUser = initialUser,
        _users = initialUser != null ? [initialUser] : [];

  final List<UserAccount> _users;
  UserAccount? _currentUser;

  @override
  Future<UserAccount?> getCurrentUser() async => _currentUser;

  @override
  Future<UserAccount> login({
    required String identifier,
    required String password,
  }) async {
    final norm = _normalizeIdentifier(identifier);
    for (final u in _users) {
      if (_normalizeIdentifier(u.identifier) == norm) {
        if (u.password != password) {
          throw const AuthException('Şifre hatalı. Lütfen tekrar deneyin.');
        }
        _currentUser = u;
        return u;
      }
    }
    throw const AuthException(
      'Bu telefon veya e-posta ile kayıtlı hesap bulunamadı.',
    );
  }

  @override
  Future<UserAccount> register({
    required String fullName,
    required String identifier,
    required String password,
  }) async {
    final norm = _normalizeIdentifier(identifier);
    if (_users.any((u) => _normalizeIdentifier(u.identifier) == norm)) {
      throw const AuthException(
        'Bu telefon veya e-posta ile zaten bir hesap var. Giriş yapın.',
      );
    }
    final user = UserAccount(
      id: 'farmer-${_users.length + 1}',
      fullName: fullName.trim(),
      identifier: identifier.trim(),
      password: password,
      createdAt: DateTime.now(),
    );
    _users.add(user);
    _currentUser = user;
    return user;
  }

  @override
  Future<void> logout() async {
    _currentUser = null;
  }
}

