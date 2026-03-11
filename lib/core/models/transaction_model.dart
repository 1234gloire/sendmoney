enum TransactionType { transfer, deposit, withdrawal, merchantPayment, fee, commission }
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

  factory TransactionModel.fromJson(Map<String, dynamic> json) {
    return TransactionModel(
      id: json['id'],
      walletId: json['wallet_id'],
      type: TransactionType.values.firstWhere((e) => e.name == json['type']),
      status: TransactionStatus.values.firstWhere((e) => e.name == json['status']),
      direction: TransactionDirection.values.firstWhere((e) => e.name == json['direction']),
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
}
