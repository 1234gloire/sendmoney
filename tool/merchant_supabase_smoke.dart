import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

const _defaultSupabaseUrl = 'https://onelqfgxcidsxzufglrj.supabase.co';
const _defaultAnonKey = 'sb_publishable_qStxHqSYXcM9f2K6WaQ00g_ozROBkFe';
const _uuid = Uuid();

Future<void> main() async {
  final env = Platform.environment;
  final config = _SmokeConfig.fromEnv(env);

  stdout.writeln('Merchant smoke test');
  stdout.writeln('URL: ${config.supabaseUrl}');
  stdout.writeln('Mode: ${config.allowMutations ? 'mutating' : 'read-only'}');

  final api = _SupabaseSmokeApi(
    supabaseUrl: config.supabaseUrl,
    anonKey: config.anonKey,
  );

  final merchantAuth = await api.signIn(
    email: config.merchantEmail,
    password: config.merchantPassword,
  );
  final clientAuth = await api.signIn(
    email: config.clientEmail,
    password: config.clientPassword,
  );

  final merchantProfile = await api.fetchOwnProfile(
    accessToken: merchantAuth.accessToken,
    userId: merchantAuth.userId,
  );
  final clientProfile = await api.fetchOwnProfile(
    accessToken: clientAuth.accessToken,
    userId: clientAuth.userId,
  );
  final merchantEntry = await api.fetchOwnMerchant(
    accessToken: merchantAuth.accessToken,
    userId: merchantAuth.userId,
  );

  stdout.writeln(
    'Merchant: ${merchantProfile.fullName} (${merchantProfile.phone}) role=${merchantProfile.role}',
  );
  stdout.writeln(
    'Merchant entry: business=${merchantEntry.businessName} qr=${merchantEntry.qrCode} active=${merchantEntry.isActive} rate=${merchantEntry.commissionRate.toStringAsFixed(4)}',
  );
  stdout.writeln(
    'Client: ${clientProfile.fullName} (${clientProfile.phone}) role=${clientProfile.role}',
  );

  if (!merchantEntry.isActive) {
    throw StateError('La fiche marchand est inactive.');
  }

  if (merchantEntry.qrCode.isEmpty) {
    throw StateError('Le marchand n’a pas de qr_code exploitable.');
  }

  final invalidQr = 'merchant:invalid-${_uuid.v4()}';
  final invalidQrFailure = await api.rpcExpectFailure(
    functionName: 'merchant_payment',
    accessToken: clientAuth.accessToken,
    body: {
      'p_customer_id': clientAuth.userId,
      'p_merchant_qr_code': invalidQr,
      'p_amount': config.paymentAmount,
      'p_pin_hash': _hashPin(config.clientPin),
      'p_idempotency_key': _idempotencyKey('merchant-invalid-qr'),
      'p_description': 'Negative QR smoke',
    },
  );
  stdout.writeln('Invalid QR check: $invalidQrFailure');

  if (!config.allowMutations) {
    stdout.writeln(
      'Read-only terminé. Définis ALLOW_MUTATIONS=true pour exécuter merchant_payment.',
    );
    return;
  }

  final merchantWalletBefore = await api.fetchOwnWallet(
    accessToken: merchantAuth.accessToken,
    userId: merchantAuth.userId,
  );
  final clientWalletBefore = await api.fetchOwnWallet(
    accessToken: clientAuth.accessToken,
    userId: clientAuth.userId,
  );

  stdout.writeln(
    'Wallets before: client=${clientWalletBefore.balance.toStringAsFixed(0)} merchant=${merchantWalletBefore.balance.toStringAsFixed(0)}',
  );

  final payment = await api.rpc(
    functionName: 'merchant_payment',
    accessToken: clientAuth.accessToken,
    body: {
      'p_customer_id': clientAuth.userId,
      'p_merchant_qr_code': merchantEntry.qrCode,
      'p_amount': config.paymentAmount,
      'p_pin_hash': _hashPin(config.clientPin),
      'p_idempotency_key': _idempotencyKey('merchant-payment-smoke'),
      'p_description': 'Merchant smoke test',
    },
  );
  stdout.writeln('Merchant payment: ${jsonEncode(payment)}');

  final merchantWalletAfter = await api.fetchOwnWallet(
    accessToken: merchantAuth.accessToken,
    userId: merchantAuth.userId,
  );
  final clientWalletAfter = await api.fetchOwnWallet(
    accessToken: clientAuth.accessToken,
    userId: clientAuth.userId,
  );

  final amount = config.paymentAmount;
  final fee = _merchantPaymentFee(amount);
  final clientDelta = clientWalletAfter.balance - clientWalletBefore.balance;
  final merchantDelta =
      merchantWalletAfter.balance - merchantWalletBefore.balance;

  stdout.writeln(
    'Wallets after: client=${clientWalletAfter.balance.toStringAsFixed(0)} merchant=${merchantWalletAfter.balance.toStringAsFixed(0)}',
  );
  stdout.writeln(
    'Deltas: client=${clientDelta.toStringAsFixed(0)} merchant=${merchantDelta.toStringAsFixed(0)} expectedClient=-${(amount + fee).toStringAsFixed(0)} expectedMerchant=+${amount.toStringAsFixed(0)}',
  );

  stdout.writeln('Smoke test terminé.');
}

class _SmokeConfig {
  final String supabaseUrl;
  final String anonKey;
  final String merchantEmail;
  final String merchantPassword;
  final String clientEmail;
  final String clientPassword;
  final String clientPin;
  final double paymentAmount;
  final bool allowMutations;

  const _SmokeConfig({
    required this.supabaseUrl,
    required this.anonKey,
    required this.merchantEmail,
    required this.merchantPassword,
    required this.clientEmail,
    required this.clientPassword,
    required this.clientPin,
    required this.paymentAmount,
    required this.allowMutations,
  });

  factory _SmokeConfig.fromEnv(Map<String, String> env) {
    String requiredVar(String key) {
      final value = env[key]?.trim() ?? '';
      if (value.isEmpty) {
        stderr.writeln('Variable manquante: $key');
        exitCode = 64;
        throw StateError('Missing env var: $key');
      }
      return value;
    }

    double amountVar(String key, double fallback) {
      final raw = env[key]?.trim();
      if (raw == null || raw.isEmpty) return fallback;
      return double.parse(raw);
    }

    final allowMutations =
        (env['ALLOW_MUTATIONS'] ?? '').toLowerCase() == 'true';

    return _SmokeConfig(
      supabaseUrl: env['SUPABASE_URL']?.trim().isNotEmpty == true
          ? env['SUPABASE_URL']!.trim()
          : _defaultSupabaseUrl,
      anonKey: env['SUPABASE_ANON_KEY']?.trim().isNotEmpty == true
          ? env['SUPABASE_ANON_KEY']!.trim()
          : _defaultAnonKey,
      merchantEmail: requiredVar('MERCHANT_EMAIL'),
      merchantPassword: requiredVar('MERCHANT_PASSWORD'),
      clientEmail: requiredVar('CLIENT_EMAIL'),
      clientPassword: requiredVar('CLIENT_PASSWORD'),
      clientPin: requiredVar('CLIENT_PIN'),
      paymentAmount: amountVar('PAYMENT_AMOUNT', 500),
      allowMutations: allowMutations,
    );
  }
}

class _SupabaseSmokeApi {
  final String supabaseUrl;
  final String anonKey;
  final HttpClient _client = HttpClient();

  _SupabaseSmokeApi({required this.supabaseUrl, required this.anonKey});

  Future<_AuthSession> signIn({
    required String email,
    required String password,
  }) async {
    final response = await _requestJson(
      method: 'POST',
      uri: Uri.parse('$supabaseUrl/auth/v1/token?grant_type=password'),
      headers: _baseHeaders(),
      body: {'email': email, 'password': password},
    );

    final accessToken = response['access_token'] as String?;
    final user = response['user'] as Map<String, dynamic>?;
    final userId = user?['id'] as String?;

    if (accessToken == null || userId == null) {
      throw StateError(
        'Connexion impossible pour $email: ${jsonEncode(response)}',
      );
    }

    return _AuthSession(email: email, userId: userId, accessToken: accessToken);
  }

  Future<_Profile> fetchOwnProfile({
    required String accessToken,
    required String userId,
  }) async {
    final uri = Uri.parse(
      '$supabaseUrl/rest/v1/profiles?id=eq.$userId&select=id,full_name,phone,role,status',
    );
    final response = await _requestArray(
      method: 'GET',
      uri: uri,
      headers: _authHeaders(accessToken),
    );

    if (response.isEmpty) {
      throw StateError('Profil introuvable pour $userId');
    }

    final row = response.first;
    return _Profile(
      userId: row['id'] as String,
      fullName: row['full_name'] as String? ?? '',
      phone: row['phone'] as String? ?? '',
      role: row['role'] as String? ?? '',
      status: row['status'] as String? ?? '',
    );
  }

  Future<_MerchantEntry> fetchOwnMerchant({
    required String accessToken,
    required String userId,
  }) async {
    final uri = Uri.parse(
      '$supabaseUrl/rest/v1/merchants?user_id=eq.$userId&select=user_id,business_name,phone,qr_code,category,is_active,commission_rate',
    );
    final response = await _requestArray(
      method: 'GET',
      uri: uri,
      headers: _authHeaders(accessToken),
    );

    if (response.isEmpty) {
      throw StateError('Fiche marchand introuvable pour $userId');
    }

    final row = response.first;
    return _MerchantEntry(
      userId: row['user_id'] as String,
      businessName: row['business_name'] as String? ?? '',
      phone: row['phone'] as String? ?? '',
      qrCode: row['qr_code'] as String? ?? '',
      category: row['category'] as String?,
      isActive: row['is_active'] as bool? ?? true,
      commissionRate: _readNumeric(row['commission_rate']) ?? 0,
    );
  }

  Future<_Wallet> fetchOwnWallet({
    required String accessToken,
    required String userId,
  }) async {
    final uri = Uri.parse(
      '$supabaseUrl/rest/v1/wallets?user_id=eq.$userId&select=id,user_id,balance,locked_balance,currency',
    );
    final response = await _requestArray(
      method: 'GET',
      uri: uri,
      headers: _authHeaders(accessToken),
    );

    if (response.isEmpty) {
      throw StateError('Wallet introuvable pour $userId');
    }

    final row = response.first;
    return _Wallet(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      balance: _readNumeric(row['balance']) ?? 0,
      lockedBalance: _readNumeric(row['locked_balance']) ?? 0,
      currency: row['currency'] as String? ?? 'XAF',
    );
  }

  Future<Map<String, dynamic>> rpc({
    required String functionName,
    required String accessToken,
    required Map<String, dynamic> body,
  }) async {
    return _requestJson(
      method: 'POST',
      uri: Uri.parse('$supabaseUrl/rest/v1/rpc/$functionName'),
      headers: _authHeaders(accessToken),
      body: body,
    );
  }

  Future<String> rpcExpectFailure({
    required String functionName,
    required String accessToken,
    required Map<String, dynamic> body,
  }) async {
    try {
      final result = await rpc(
        functionName: functionName,
        accessToken: accessToken,
        body: body,
      );
      return 'unexpected success: ${jsonEncode(result)}';
    } catch (error) {
      return error.toString();
    }
  }

  Future<Map<String, String>> _baseHeaders() async {
    return {
      'apikey': anonKey,
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
  }

  Future<Map<String, String>> _authHeaders(String accessToken) async {
    final headers = await _baseHeaders();
    headers['Authorization'] = 'Bearer $accessToken';
    return headers;
  }

  Future<Map<String, dynamic>> _requestJson({
    required String method,
    required Uri uri,
    required Future<Map<String, String>> headers,
    Map<String, dynamic>? body,
  }) async {
    final request = await _client.openUrl(method, uri);
    (await headers).forEach(request.headers.set);
    if (body != null) {
      request.write(jsonEncode(body));
    }
    final response = await request.close();
    final text = await utf8.decodeStream(response);
    final decoded = text.isEmpty ? <String, dynamic>{} : jsonDecode(text);

    if (response.statusCode >= 400) {
      throw StateError(
        'HTTP ${response.statusCode} ${uri.path}: ${jsonEncode(decoded)}',
      );
    }

    if (decoded is Map<String, dynamic>) return decoded;
    throw StateError('Réponse JSON inattendue sur ${uri.path}: $decoded');
  }

  Future<List<Map<String, dynamic>>> _requestArray({
    required String method,
    required Uri uri,
    required Future<Map<String, String>> headers,
  }) async {
    final request = await _client.openUrl(method, uri);
    (await headers).forEach(request.headers.set);
    final response = await request.close();
    final text = await utf8.decodeStream(response);
    final decoded = text.isEmpty ? <dynamic>[] : jsonDecode(text);

    if (response.statusCode >= 400) {
      throw StateError(
        'HTTP ${response.statusCode} ${uri.path}: ${jsonEncode(decoded)}',
      );
    }

    if (decoded is List) {
      return decoded.cast<Map<String, dynamic>>();
    }
    throw StateError('Réponse JSON inattendue sur ${uri.path}: $decoded');
  }
}

class _AuthSession {
  final String email;
  final String userId;
  final String accessToken;

  const _AuthSession({
    required this.email,
    required this.userId,
    required this.accessToken,
  });
}

class _Profile {
  final String userId;
  final String fullName;
  final String phone;
  final String role;
  final String status;

  const _Profile({
    required this.userId,
    required this.fullName,
    required this.phone,
    required this.role,
    required this.status,
  });
}

class _MerchantEntry {
  final String userId;
  final String businessName;
  final String phone;
  final String qrCode;
  final String? category;
  final bool isActive;
  final double commissionRate;

  const _MerchantEntry({
    required this.userId,
    required this.businessName,
    required this.phone,
    required this.qrCode,
    required this.category,
    required this.isActive,
    required this.commissionRate,
  });
}

class _Wallet {
  final String id;
  final String userId;
  final double balance;
  final double lockedBalance;
  final String currency;

  const _Wallet({
    required this.id,
    required this.userId,
    required this.balance,
    required this.lockedBalance,
    required this.currency,
  });
}

String _hashPin(String pin) {
  final bytes = utf8.encode(pin);
  return sha256.convert(bytes).toString();
}

String _idempotencyKey(String prefix) => '$prefix-${_uuid.v4()}';

double? _readNumeric(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

double _merchantPaymentFee(double amount) {
  if (amount <= 0) return 0;
  final variableFee = (amount * 0.005).ceilToDouble();
  return variableFee < 50 ? 50 : variableFee;
}
