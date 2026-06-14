enum KycTier { tier0, tier1, tier2, tier3 }

enum AccountStatus { active, suspended, closed }

enum UserRole { client, agent, merchant, support, admin }

class UserModel {
  final String id;
  final String firstName;
  final String lastName;
  final String phone;
  final UserRole role;
  final KycTier kycTier;
  final AccountStatus status;
  final String? email;
  final String? avatarUrl;
  final DateTime createdAt;
  final bool isBiometricEnabled;

  const UserModel({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.phone,
    required this.role,
    required this.kycTier,
    required this.status,
    required this.createdAt,
    this.email,
    this.avatarUrl,
    this.isBiometricEnabled = false,
  });

  String get fullName => '$firstName $lastName';

  factory UserModel.fromJson(Map<String, dynamic> json) {
    // Gestion full_name (Supabase) ou first_name/last_name séparés
    String firstName = json['first_name'] ?? '';
    String lastName = json['last_name'] ?? '';
    if (firstName.isEmpty && json['full_name'] != null) {
      final parts = (json['full_name'] as String).trim().split(' ');
      firstName = parts.first;
      lastName = parts.length > 1 ? parts.sublist(1).join(' ') : '';
    }

    return UserModel(
      id: json['id'],
      firstName: firstName,
      lastName: lastName,
      phone: json['phone'] ?? '',
      // DB utilise 'user', Dart utilise 'client'
      role: UserRole.values.firstWhere(
        (e) =>
            e.name == json['role'] ||
            (e == UserRole.client && json['role'] == 'user'),
        orElse: () => UserRole.client,
      ),
      kycTier: KycTier.values.firstWhere(
        (e) => e.name == json['kyc_tier'],
        orElse: () => KycTier.tier0,
      ),
      status: AccountStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => AccountStatus.active,
      ),
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'])
          : DateTime.now(),
      email: json['email'],
      avatarUrl: json['avatar_url'],
      isBiometricEnabled: json['is_biometric_enabled'] ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'full_name': fullName,
    'phone': phone,
    'role': role == UserRole.client ? 'user' : role.name,
    'kyc_tier': kycTier.name,
    'status': status.name,
    'created_at': createdAt.toIso8601String(),
    'email': email,
    'avatar_url': avatarUrl,
    'is_biometric_enabled': isBiometricEnabled,
  };

  UserModel copyWith({
    String? firstName,
    String? lastName,
    String? email,
    String? avatarUrl,
    KycTier? kycTier,
    AccountStatus? status,
    bool? isBiometricEnabled,
  }) {
    return UserModel(
      id: id,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      phone: phone,
      role: role,
      kycTier: kycTier ?? this.kycTier,
      status: status ?? this.status,
      createdAt: createdAt,
      email: email ?? this.email,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      isBiometricEnabled: isBiometricEnabled ?? this.isBiometricEnabled,
    );
  }
}
