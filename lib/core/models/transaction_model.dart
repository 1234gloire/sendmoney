enum TransactionType {
  transfer,
  deposit,
  withdrawal,
  merchantPayment,
  reversal,
  fee,
  commission,
}

enum TransactionStatus { pending, success, failed, cancelled }

enum TransactionDirection { sent, received }

class TransactionModel {
  final String id;
  final String walletId;
  final TransactionType type;
  final TransactionStatus status;
  final TransactionDirection direction;
  final double amount;
  final double fee;
  final String currency;
  final String? senderPhone;
  final String? senderName;
  final String? receiverPhone;
  final String? receiverName;
  final String? reference;
  final String? description;
  final DateTime createdAt;
  final String? merchantName;
  final String? agentName;

  const TransactionModel({
    required this.id,
    required this.walletId,
    required this.type,
    required this.status,
    required this.direction,
    required this.amount,
    required this.fee,
    required this.currency,
    required this.createdAt,
    this.senderPhone,
    this.senderName,
    this.receiverPhone,
    this.receiverName,
    this.reference,
    this.description,
    this.merchantName,
    this.agentName,
  });

  /// Factory pour les données venant de Supabase (avec joins)
  factory TransactionModel.fromSupabase(
    Map<String, dynamic> json,
    String currentUserId,
  ) {
    final sender = json['sender'] as Map<String, dynamic>?;
    final receiver = json['receiver'] as Map<String, dynamic>?;
    final metadata = json['metadata'] as Map<String, dynamic>? ?? {};
    final isSender = json['sender_id'] == currentUserId;

    return TransactionModel(
      id: json['id'],
      walletId: currentUserId,
      type: _typeFromDb(json['type'] as String),
      status: _statusFromDb(json['status'] as String),
      direction: isSender
          ? TransactionDirection.sent
          : TransactionDirection.received,
      amount: (json['amount'] as num).toDouble(),
      fee: (json['fees'] as num?)?.toDouble() ?? 0,
      currency: json['currency'] ?? 'XAF',
      createdAt: DateTime.parse(json['created_at']),
      senderName: sender?['full_name'],
      senderPhone: sender?['phone'],
      receiverName: receiver?['full_name'],
      receiverPhone: receiver?['phone'],
      reference: json['reference'],
      description: json['description'],
      merchantName: metadata['merchant_name'],
      agentName: metadata['agent_name'],
    );
  }

  factory TransactionModel.fromJson(Map<String, dynamic> json) {
    return TransactionModel(
      id: json['id'],
      walletId: json['wallet_id'] ?? '',
      type: _typeFromDb(json['type'] as String? ?? 'transfer'),
      status: TransactionStatus.values.firstWhere(
        (e) => e.name == json['status'],
        orElse: () => TransactionStatus.pending,
      ),
      direction: TransactionDirection.values.firstWhere(
        (e) => e.name == json['direction'],
        orElse: () => TransactionDirection.sent,
      ),
      amount: (json['amount'] as num).toDouble(),
      fee: (json['fee'] as num?)?.toDouble() ?? 0,
      currency: json['currency'] ?? 'XAF',
      createdAt: DateTime.parse(json['created_at']),
      senderPhone: json['sender_phone'],
      senderName: json['sender_name'],
      receiverPhone: json['receiver_phone'],
      receiverName: json['receiver_name'],
      reference: json['reference'],
      description: json['description'],
      merchantName: json['merchant_name'],
      agentName: json['agent_name'],
    );
  }

  static TransactionType _typeFromDb(String type) {
    switch (type) {
      case 'cashin':
        return TransactionType.deposit;
      case 'cashout':
        return TransactionType.withdrawal;
      case 'payment':
        return TransactionType.merchantPayment;
      case 'reversal':
        return TransactionType.reversal;
      case 'fee':
        return TransactionType.fee;
      case 'commission':
        return TransactionType.commission;
      default:
        return TransactionType.transfer;
    }
  }

  static TransactionStatus _statusFromDb(String status) {
    switch (status) {
      case 'completed':
        return TransactionStatus.success;
      case 'failed':
        return TransactionStatus.failed;
      case 'cancelled':
        return TransactionStatus.cancelled;
      default:
        return TransactionStatus.pending;
    }
  }
}
