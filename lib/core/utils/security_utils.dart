import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

class SecurityUtils {
  static final Uuid _uuid = Uuid();
  static final Random _random = Random.secure();

  static String hashPin(String pin) {
    final bytes = utf8.encode(pin);
    return sha256.convert(bytes).toString();
  }

  static String hashDevicePin({required String userId, required String pin}) {
    final bytes = utf8.encode('$userId::$pin');
    return sha256.convert(bytes).toString();
  }

  static String generateIdempotencyKey({required String scope}) {
    return '$scope-${_uuid.v4()}';
  }

  static String generateNumericCode({int length = 6}) {
    final buffer = StringBuffer();
    for (var i = 0; i < length; i++) {
      buffer.write(_random.nextInt(10));
    }
    return buffer.toString();
  }

  static String buildCashOutQrPayload({
    required String userId,
    required String phone,
    required String requestId,
    required String code,
    required DateTime expiresAt,
  }) {
    final payload = <String, dynamic>{
      'v': 1,
      'type': 'cashout_request',
      'user_id': userId,
      'phone': phone,
      'request_id': requestId,
      'code': code,
      'expires_at': expiresAt.toUtc().toIso8601String(),
    };

    return base64UrlEncode(utf8.encode(jsonEncode(payload)));
  }

  static CashOutQrPayload? parseCashOutQrPayload(String rawPayload) {
    try {
      final decoded = utf8.decode(
        base64Url.decode(base64Url.normalize(rawPayload)),
      );
      final json = jsonDecode(decoded);
      if (json is! Map<String, dynamic>) return null;
      if (json['type'] != 'cashout_request') return null;

      final expiresAtRaw = json['expires_at'] as String?;
      final requestId = json['request_id'] as String?;
      final code = json['code'] as String?;
      final userId = json['user_id'] as String?;
      final phone = (json['phone'] as String?) ?? '';

      if (expiresAtRaw == null ||
          requestId == null ||
          code == null ||
          userId == null) {
        return null;
      }

      final expiresAt = DateTime.tryParse(expiresAtRaw);
      if (expiresAt == null) return null;

      return CashOutQrPayload(
        version: (json['v'] as num?)?.toInt() ?? 1,
        type: json['type'] as String,
        userId: userId,
        phone: phone,
        requestId: requestId,
        code: code,
        expiresAt: expiresAt,
        rawPayload: rawPayload,
      );
    } catch (_) {
      return null;
    }
  }
}

class CashOutQrPayload {
  final int version;
  final String type;
  final String userId;
  final String phone;
  final String requestId;
  final String code;
  final DateTime expiresAt;
  final String rawPayload;

  const CashOutQrPayload({
    required this.version,
    required this.type,
    required this.userId,
    required this.phone,
    required this.requestId,
    required this.code,
    required this.expiresAt,
    required this.rawPayload,
  });
}
