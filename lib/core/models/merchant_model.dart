class MerchantModel {
  final String id;
  final String userId;
  final String businessName;
  final String phone;
  final String? qrCode;
  final String? category;
  final bool isActive;
  final double commissionRate;
  final DateTime createdAt;

  const MerchantModel({
    required this.id,
    required this.userId,
    required this.businessName,
    required this.phone,
    required this.isActive,
    required this.commissionRate,
    required this.createdAt,
    this.qrCode,
    this.category,
  });

  factory MerchantModel.fromJson(Map<String, dynamic> json) {
    return MerchantModel(
      id: json['id'],
      userId: json['user_id'],
      businessName: json['business_name'],
      phone: json['phone'],
      qrCode: json['qr_code'],
      category: json['category'],
      isActive: json['is_active'] ?? true,
      commissionRate: (json['commission_rate'] as num?)?.toDouble() ?? 0.5,
      createdAt: DateTime.parse(json['created_at']),
    );
  }
}
