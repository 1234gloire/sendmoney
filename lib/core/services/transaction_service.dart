import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/security_utils.dart';
import 'supabase_service.dart';

class TransactionService {
  /// Verification visuelle d'un client avant depot agent
  static Future<Map<String, dynamic>> lookupCashInCustomer({
    required String agentUserId,
    required String customerPhone,
  }) async {
    return _executeRpc('agent_lookup_cashin_customer', {
      'p_agent_id': agentUserId,
      'p_customer_phone': customerPhone,
    });
  }

  /// Transfert atomique entre deux utilisateurs
  static Future<Map<String, dynamic>> transfer({
    required String senderUserId,
    required String receiverPhone,
    required double amount,
    required String transactionPin,
    required String idempotencyKey,
    String? description,
  }) async {
    return _executeRpc('transfer_funds', {
      'p_sender_id': senderUserId,
      'p_receiver_phone': receiverPhone,
      'p_amount': amount,
      'p_pin_hash': SecurityUtils.hashPin(transactionPin),
      'p_idempotency_key': idempotencyKey,
      'p_description': description,
    });
  }

  /// Dépôt espèces par un agent
  static Future<Map<String, dynamic>> cashIn({
    required String agentUserId,
    required String customerPhone,
    required double amount,
    required String transactionPin,
    required String idempotencyKey,
  }) async {
    return _executeRpc('agent_cashin', {
      'p_agent_id': agentUserId,
      'p_customer_phone': customerPhone,
      'p_amount': amount,
      'p_pin_hash': SecurityUtils.hashPin(transactionPin),
      'p_idempotency_key': idempotencyKey,
    });
  }

  /// Retrait espèces chez un agent
  static Future<Map<String, dynamic>> cashOut({
    required String customerUserId,
    required String agentPhone,
    required double amount,
    required String transactionPin,
    required String idempotencyKey,
  }) async {
    return _executeRpc('agent_cashout', {
      'p_customer_id': customerUserId,
      'p_agent_phone': agentPhone,
      'p_amount': amount,
      'p_pin_hash': SecurityUtils.hashPin(transactionPin),
      'p_idempotency_key': idempotencyKey,
    });
  }

  /// Creation d'une demande de retrait QR par le client
  static Future<Map<String, dynamic>> createCashOutRequest({
    required String customerUserId,
    required String requestId,
    required String code,
    required String qrPayload,
    required DateTime expiresAt,
  }) async {
    return _executeRpc('create_cashout_request', {
      'p_customer_id': customerUserId,
      'p_request_id': requestId,
      'p_code': code,
      'p_qr_payload': qrPayload,
      'p_expires_at': expiresAt.toUtc().toIso8601String(),
    });
  }

  /// Preparation d'un retrait QR par l'agent
  static Future<Map<String, dynamic>> prepareCashOutRequest({
    required String agentUserId,
    required String qrPayload,
    required double amount,
    required String transactionPin,
  }) async {
    return _executeRpc('prepare_cashout_request', {
      'p_agent_id': agentUserId,
      'p_qr_payload': qrPayload,
      'p_amount': amount,
      'p_pin_hash': SecurityUtils.hashPin(transactionPin),
    });
  }

  /// Lecture d'etat d'une demande de retrait QR
  static Future<Map<String, dynamic>> getCashOutRequestStatus({
    required String requestId,
  }) async {
    return _executeRpc('get_cashout_request_status', {
      'p_request_id': requestId,
    });
  }

  /// Confirmation finale d'un retrait QR par le client
  static Future<Map<String, dynamic>> confirmCashOutRequest({
    required String customerUserId,
    required String requestId,
    required String transactionPin,
  }) async {
    return _executeRpc('confirm_cashout_request', {
      'p_customer_id': customerUserId,
      'p_request_id': requestId,
      'p_pin_hash': SecurityUtils.hashPin(transactionPin),
    });
  }

  /// Retrait de commission agent vers wallet principal
  static Future<Map<String, dynamic>> withdrawCommission({
    required String agentUserId,
    required double amount,
    required String transactionPin,
  }) async {
    return _executeRpc('agent_withdraw_commission', {
      'p_agent_user_id': agentUserId,
      'p_amount': amount,
      'p_pin_hash': SecurityUtils.hashPin(transactionPin),
    });
  }

  /// Paiement marchand via QR code
  static Future<Map<String, dynamic>> merchantPayment({
    required String customerUserId,
    required String qrCode,
    required double amount,
    required String transactionPin,
    required String idempotencyKey,
    String? description,
  }) async {
    return _executeRpc('merchant_payment', {
      'p_customer_id': customerUserId,
      'p_merchant_qr_code': qrCode,
      'p_amount': amount,
      'p_pin_hash': SecurityUtils.hashPin(transactionPin),
      'p_idempotency_key': idempotencyKey,
      'p_description': description,
    });
  }

  static Future<Map<String, dynamic>> _executeRpc(
    String functionName,
    Map<String, dynamic> params,
  ) async {
    try {
      final result = await SupabaseService.client.rpc(
        functionName,
        params: params,
      );
      if (result is Map) {
        return Map<String, dynamic>.from(result);
      }
      return {
        'success': false,
        'error': 'Reponse inattendue du serveur transactionnel',
      };
    } on PostgrestException catch (error) {
      return {
        'success': false,
        'error': _mapRpcError(error),
        'code': error.code,
      };
    } catch (_) {
      return {
        'success': false,
        'error': 'Le service transactionnel est temporairement indisponible',
      };
    }
  }

  static String _mapRpcError(PostgrestException error) {
    final message = error.message.trim();
    final details = '${error.details ?? ''}'.trim();
    final hint = (error.hint ?? '').trim();
    final combined = '$message $details $hint'.toLowerCase();

    if (combined.contains('p_pin_hash') ||
        combined.contains('p_idempotency_key') ||
        combined.contains('function') && combined.contains('not found') ||
        combined.contains('could not find the function')) {
      return 'Le moteur de transaction doit etre mis a jour avant cette operation';
    }
    if (combined.contains('idempot')) {
      return 'Cette operation est deja en cours de traitement';
    }
    if (combined.contains('expire')) {
      return 'Cette demande a expire';
    }
    if (combined.contains('pin')) {
      return 'PIN incorrect';
    }
    if (combined.contains('kyc agent en attente de validation')) {
      return 'Le KYC agent doit etre valide par l administration avant cette operation';
    }
    if (combined.contains('kyc marchand en attente de validation')) {
      return 'Le KYC marchand doit etre valide par l administration avant cette operation';
    }
    if (combined.contains('kyc requis')) {
      return 'Votre verification KYC doit etre soumise avant cette operation';
    }
    if (combined.contains('agent non approuve') ||
        combined.contains('fiche agent introuvable')) {
      return 'Le compte agent doit etre valide par l administration avant cette operation';
    }
    if (combined.contains('marchand non approuve')) {
      return 'Ce marchand n est pas encore autorise a encaisser';
    }
    if (message.isNotEmpty) {
      return message;
    }
    return 'Operation refusee par le serveur';
  }
}
