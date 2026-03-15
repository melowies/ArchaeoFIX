class User {
  const User({
    required this.id,
    required this.email,
    required this.fullName,
    required this.isSuperuser,
    required this.isActive,
  });

  final String id;
  final String email;
  final String fullName;
  final bool isSuperuser;
  final bool isActive;

  String get displayName {
    return fullName.trim().isEmpty ? email : fullName.trim();
  }

  String get accountBadge => isSuperuser ? 'Superuser' : 'Standard user';

  static bool _asBool(dynamic value) {
    if (value is bool) {
      return value;
    }
    if (value is String) {
      return value.toLowerCase() == 'true';
    }
    return false;
  }

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: (json['id'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      fullName: (json['full_name'] ?? '').toString(),
      isSuperuser: _asBool(json['is_superuser']),
      isActive: _asBool(json['is_active']),
    );
  }
}
