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

  stdout.writeln('Agent smoke test');
  stdout.writeln('URL: ${config.supabaseUrl}');
  stdout.writeln('Mode: ${config.allowMutations ? 'mutating' : 'lookup-only'}');

  final api = _SupabaseSmokeApi(
    supabaseUrl: config.supabaseUrl,
    anonKey: config.anonKey,
  );

  final agentAuth = await api.signIn(
    email: config.agentEmail,
    password: config.agentPassword,
  );
  final clientAuth = await api.signIn(
    email: config.clientEmail,
    password: config.clientPassword,
  );

  final agentProfile = await api.fetchOwnProfile(
    accessToken: agentAuth.accessToken,
    userId: agentAuth.userId,
  );
  final clientProfile = await api.fetchOwnProfile(
    accessToken: clientAuth.accessToken,
    userId: clientAuth.userId,
  );

  stdout.writeln(
    'Agent: ${agentProfile.fullName} (${agentProfile.phone}) role=${agentProfile.role}',
  );
  stdout.writeln(
    'Client: ${clientProfile.fullName} (${clientProfile.phone}) role=${clientProfile.role}',
  );

  final lookup = await api.rpc(
    functionName: 'agent_lookup_cashin_customer',
    accessToken: agentAuth.accessToken,
    body: {
      'p_agent_id': agentAuth.userId,
      'p_customer_phone': clientProfile.phone,
    },
  );
  stdout.writeln('Lookup cash-in: ${jsonEncode(lookup)}');

  if (!config.allowMutations) {
    stdout.writeln(
      'Lookup-only terminé. Définis ALLOW_MUTATIONS=true pour exécuter cash-in et cash-out QR.',
    );
    return;
  }

  final cashIn = await api.rpc(
    functionName: 'agent_cashin',
    accessToken: agentAuth.accessToken,
    body: {
      'p_agent_id': agentAuth.userId,
      'p_customer_phone': clientProfile.phone,
      'p_amount': config.cashInAmount,
      'p_pin_hash': _hashPin(config.agentPin),
      'p_idempotency_key': _idempotencyKey('cash-in-smoke'),
    },
  );
  stdout.writeln('Cash-in: ${jsonEncode(cashIn)}');

  final requestId = _idempotencyKey('cashout-request');
  final code = _numericCode();
  final expiresAt = DateTime.now().toUtc().add(const Duration(seconds: 90));
  final qrPayload = _buildCashOutQrPayload(
    userId: clientAuth.userId,
    phone: clientProfile.phone,
    requestId: requestId,
    code: code,
    expiresAt: expiresAt,
  );

  final createCashOut = await api.rpc(
    functionName: 'create_cashout_request',
    accessToken: clientAuth.accessToken,
    body: {
      'p_customer_id': clientAuth.userId,
      'p_request_id': requestId,
      'p_code': code,
      'p_qr_payload': qrPayload,
      'p_expires_at': expiresAt.toIso8601String(),
    },
  );
  stdout.writeln('Create cash-out QR: ${jsonEncode(createCashOut)}');

  final prepareCashOut = await api.rpc(
    functionName: 'prepare_cashout_request',
    accessToken: agentAuth.accessToken,
    body: {
      'p_agent_id': agentAuth.userId,
      'p_qr_payload': qrPayload,
      'p_amount': config.cashOutAmount,
      'p_pin_hash': _hashPin(config.agentPin),
    },
  );
  stdout.writeln('Prepare cash-out QR: ${jsonEncode(prepareCashOut)}');

  final clientStatusBefore = await api.rpc(
    functionName: 'get_cashout_request_status',
    accessToken: clientAuth.accessToken,
    body: {'p_request_id': requestId},
  );
  stdout.writeln(
    'Client status before confirm: ${jsonEncode(clientStatusBefore)}',
  );

  final confirmCashOut = await api.rpc(
    functionName: 'confirm_cashout_request',
    accessToken: clientAuth.accessToken,
    body: {
      'p_customer_id': clientAuth.userId,
      'p_request_id': requestId,
      'p_pin_hash': _hashPin(config.clientPin),
    },
  );
  stdout.writeln('Confirm cash-out QR: ${jsonEncode(confirmCashOut)}');

  final agentStatusAfter = await api.rpc(
    functionName: 'get_cashout_request_status',
    accessToken: agentAuth.accessToken,
    body: {'p_request_id': requestId},
  );
  stdout.writeln('Agent status after confirm: ${jsonEncode(agentStatusAfter)}');

  stdout.writeln('Smoke test terminé.');
}

class _SmokeConfig {
  final String supabaseUrl;
  final String anonKey;
  final String agentEmail;
  final String agentPassword;
  final String agentPin;
  final String clientEmail;
  final String clientPassword;
  final String clientPin;
  final double cashInAmount;
  final double cashOutAmount;
  final bool allowMutations;

  const _SmokeConfig({
    required this.supabaseUrl,
    required this.anonKey,
    required this.agentEmail,
    required this.agentPassword,
    required this.agentPin,
    required this.clientEmail,
    required this.clientPassword,
    required this.clientPin,
    required this.cashInAmount,
    required this.cashOutAmount,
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
      agentEmail: requiredVar('AGENT_EMAIL'),
      agentPassword: requiredVar('AGENT_PASSWORD'),
      agentPin: requiredVar('AGENT_PIN'),
      clientEmail: requiredVar('CLIENT_EMAIL'),
      clientPassword: requiredVar('CLIENT_PASSWORD'),
      clientPin: requiredVar('CLIENT_PIN'),
      cashInAmount: amountVar('CASHIN_AMOUNT', 500),
      cashOutAmount: amountVar('CASHOUT_AMOUNT', 500),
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

String _hashPin(String pin) {
  final bytes = utf8.encode(pin);
  return sha256.convert(bytes).toString();
}

String _idempotencyKey(String prefix) => '$prefix-${_uuid.v4()}';

String _numericCode([int length = 6]) {
  final now = DateTime.now().microsecondsSinceEpoch.toString();
  return now.substring(now.length - length);
}

String _buildCashOutQrPayload({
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
