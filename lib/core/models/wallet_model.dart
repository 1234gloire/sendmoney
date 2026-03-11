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
    return WalletModel(
      id: json['id'],
      userId: json['user_id'],
      balance: (json['balance'] as num).toDouble(),
      lockedBalance: (json['locked_balance'] as num?)?.toDouble() ?? 0,
      currency: json['currency'] ?? 'XAF',
      status: WalletStatus.values.firstWhere((e) => e.name == json['status'], orElse: () => WalletStatus.active),
      updatedAt: DateTime.parse(json['updated_at']),
    );
  }
}
