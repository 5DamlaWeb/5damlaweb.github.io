/// Yerel kullanıcı hesabı modeli.
///
/// TODO(AUTH-BACKEND): Backend tarafında gerçek kimlik doğrulama hazır
/// olduğunda token/oturum alanları buraya eklenebilir; mevcut `id` alanı
/// `shared-schemas/irrigation-request.json` içindeki `farmer_id` ile birebir
/// uyumludur.
library;

class UserAccount {
  const UserAccount({
    required this.id,
    required this.fullName,
    required this.identifier,
    required this.password,
    required this.createdAt,
  });

  /// `shared-schemas/irrigation-request.json` içindeki `farmer_id` olarak kullanılır.
  final String id;
  final String fullName;

  /// Telefon numarası veya e-posta adresi.
  final String identifier;

  /// Yerel demo saklama için (backend bağlanınca kaldırılır).
  final String password;
  final DateTime createdAt;

  String get firstName {
    final trimmed = fullName.trim();
    if (trimmed.isEmpty) return 'Çiftçi';
    return trimmed.split(RegExp(r'\s+')).first;
  }

  String get initials {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'Ç';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'fullName': fullName,
        'identifier': identifier,
        'password': password,
        'createdAt': createdAt.toIso8601String(),
      };

  factory UserAccount.fromJson(Map<String, dynamic> j) => UserAccount(
        id: j['id'] as String,
        fullName: j['fullName'] as String,
        identifier: j['identifier'] as String,
        password: j['password'] as String,
        createdAt: DateTime.parse(j['createdAt'] as String),
      );
}

