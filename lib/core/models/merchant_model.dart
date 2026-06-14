class MerchantModel {
  final String id;
  final String userId;
  final String businessName;
  final String phone;
  final String? publicCode;
  final String? qrCode;
  final String? category;
  final String status;
  final bool isActive;
  final double commissionRate;
  final DateTime createdAt;

  const MerchantModel({
    required this.id,
    required this.userId,
    required this.businessName,
    required this.phone,
    required this.status,
    required this.isActive,
    required this.commissionRate,
    required this.createdAt,
    this.publicCode,
    this.qrCode,
    this.category,
  });

  String get displayCode {
    final code = publicCode?.trim();
    if (code != null && code.isNotEmpty) return code;
    return qrCode?.trim() ?? '';
  }

  String get qrPayload {
    final qr = qrCode?.trim();
    if (qr != null && qr.isNotEmpty) return qr;
    return displayCode;
  }

  factory MerchantModel.fromJson(Map<String, dynamic> json) {
    return MerchantModel(
      id: json['id'],
      userId: json['user_id'],
      businessName: json['business_name'],
      phone: json['phone'],
      publicCode: json['public_code'],
      qrCode: json['qr_code'],
      category: json['category'],
      status: (json['status'] as String?)?.trim().isNotEmpty == true
          ? (json['status'] as String).trim()
          : ((json['is_active'] ?? true) ? 'approved' : 'pending'),
      isActive: json['is_active'] ?? true,
      commissionRate: (json['commission_rate'] as num?)?.toDouble() ?? 0.5,
      createdAt: DateTime.parse(json['created_at']),
    );
  }
}
