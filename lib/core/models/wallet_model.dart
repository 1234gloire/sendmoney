enum WalletStatus { active, suspended, closed }

class WalletModel {
  final String id;
  final String userId;
  final double balance;
  final double lockedBalance;
  final String currency;
  final WalletStatus status;
  final DateTime updatedAt;

  const WalletModel({
    required this.id,
    required this.userId,
    required this.balance,
    required this.lockedBalance,
    required this.currency,
    required this.status,
    required this.updatedAt,
  });

  double get availableBalance => balance - lockedBalance;

  factory WalletModel.fromJson(Map<String, dynamic> json) {
    // DB utilise is_frozen (bool) ou status (enum)
    WalletStatus walletStatus;
    if (json['is_frozen'] != null) {
      walletStatus = (json['is_frozen'] as bool) ? WalletStatus.suspended : WalletStatus.active;
    } else {
      walletStatus = WalletStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => WalletStatus.active,
      );
    }

    return WalletModel(
      id: json['id'],
      userId: json['user_id'],
      balance: (json['balance'] as num).toDouble(),
      lockedBalance: (json['locked_balance'] as num?)?.toDouble() ?? 0,
      currency: json['currency'] ?? 'XAF',
      status: walletStatus,
      updatedAt: DateTime.parse(json['updated_at']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'user_id': userId,
    'balance': balance,
    'locked_balance': lockedBalance,
    'currency': currency,
    'is_frozen': status == WalletStatus.suspended,
    'updated_at': updatedAt.toIso8601String(),
  };
}