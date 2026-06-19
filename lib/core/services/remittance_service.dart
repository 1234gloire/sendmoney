import 'package:supabase_flutter/supabase_flutter.dart';

import '../utils/security_utils.dart';
import 'storage_service.dart';
import 'supabase_service.dart';

/// Service des transferts transfrontaliers (corridor Sénégal -> Congo via pawaPay).
///
/// Deux étapes :
///  1. [createQuote] : RPC `create_remittance_quote` -> fige taux + frais (état 'quoted').
///     Aucun mouvement d'argent.
///  2. [initiateCollection] : Edge Function `remittance-initiate` -> valide le PIN,
///     transitionne vers 'collecting' et lance la collecte pawaPay (deposit).
class RemittanceService {
  /// Crée un devis. Renvoie `{success, remittance_id, reference, send_amount,
  /// fee_amount, total_charged, receive_amount, fx_rate, quote_expires_at, ...}`.
  static Future<Map<String, dynamic>> createQuote({
    required String senderId,
    required double sendAmount,
    required String recipientPhone,
    required String recipientProvider,
    String? recipientFirstName,
    String? recipientLastName,
    String sendCountry = 'SEN',
    String receiveCountry = 'COG',
  }) async {
    return _executeRpc('create_remittance_quote', {
      'p_sender_id': senderId,
      'p_send_amount': sendAmount,
      'p_recipient_phone': recipientPhone,
      'p_recipient_first_name': recipientFirstName,
      'p_recipient_last_name': recipientLastName,
      'p_recipient_provider': recipientProvider,
      'p_send_country': sendCountry,
      'p_receive_country': receiveCountry,
    });
  }

  /// Liste les transferts RÉELS de l'utilisateur (RLS: select own).
  /// Exclut les devis non finalisés ('quoted') et expirés sans paiement :
  /// ce ne sont pas des transferts, juste des estimations abandonnées.
  static Future<List<Map<String, dynamic>>> listMyRemittances({
    int limit = 50,
    bool includeHidden = false,
  }) async {
    try {
      final hiddenIds = includeHidden
          ? <String>{}
          : await _listHiddenRemittanceIds();
      final rows = await SupabaseService.client
          .from('remittances')
          .select(
            'id, reference, status, send_currency, send_amount, fee_amount, '
            'total_charged, receive_currency, receive_amount, fx_rate, '
            'recipient_phone, recipient_first_name, recipient_last_name, '
            'recipient_provider, created_at, completed_at',
          )
          .not('status', 'in', '(quoted,expired)')
          .order('created_at', ascending: false)
          .limit(limit + hiddenIds.length);
      return List<Map<String, dynamic>>.from(rows)
          .where((row) => !hiddenIds.contains(row['id'] as String?))
          .take(limit)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<bool> hideRemittance(String id) async {
    final userId = SupabaseService.client.auth.currentUser?.id;
    if (userId == null) return false;

    await StorageService.saveHiddenRemittanceId(
      userId: userId,
      remittanceId: id,
    );

    try {
      await SupabaseService.client.from('remittance_hidden_items').insert({
        'remittance_id': id,
      });
      return true;
    } catch (_) {
      return true;
    }
  }

  static Future<Set<String>> _listHiddenRemittanceIds() async {
    final userId = SupabaseService.client.auth.currentUser?.id;
    final localIds = userId == null
        ? <String>{}
        : await StorageService.getHiddenRemittanceIds(userId);

    try {
      final rows = await SupabaseService.client
          .from('remittance_hidden_items')
          .select('remittance_id');
      final serverIds = List<Map<String, dynamic>>.from(rows)
          .map((row) => row['remittance_id'] as String?)
          .whereType<String>()
          .toSet();
      return {...localIds, ...serverIds};
    } catch (_) {
      return localIds;
    }
  }

  /// Liste les bénéficiaires enregistrés de l'utilisateur (récents d'abord).
  static Future<List<Map<String, dynamic>>> listRecipients() async {
    try {
      final rows = await SupabaseService.client
          .from('remittance_recipients')
          .select(
            'id, first_name, last_name, phone, provider, country, last_used_at',
          )
          .order('last_used_at', ascending: false, nullsFirst: false)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      return [];
    }
  }

  /// Enregistre/met à jour un bénéficiaire (appelé après un envoi réussi).
  static Future<void> saveRecipient({
    required String firstName,
    String? lastName,
    required String phone,
    required String provider,
    required String country,
  }) async {
    try {
      await SupabaseService.client.rpc(
        'upsert_remittance_recipient',
        params: {
          'p_first_name': firstName,
          'p_last_name': lastName,
          'p_phone': phone,
          'p_provider': provider,
          'p_country': country,
        },
      );
    } catch (_) {
      // Échec silencieux : le carnet est un confort, pas bloquant pour l'envoi.
    }
  }

  static Future<void> deleteRecipient(String id) async {
    try {
      await SupabaseService.client
          .from('remittance_recipients')
          .delete()
          .eq('id', id);
    } catch (_) {}
  }

  /// Déclenche la collecte via l'Edge Function (valide le PIN côté serveur).
  /// Renvoie `{success, status, reference, ...}` ou `{success:false, error}`.
  static Future<Map<String, dynamic>> initiateCollection({
    required String remittanceId,
    required String transactionPin,
    required String payerPhone,
    required String payerProvider,
  }) async {
    try {
      final res = await SupabaseService.client.functions.invoke(
        'remittance-initiate',
        body: {
          'remittance_id': remittanceId,
          'pin_hash': SecurityUtils.hashPin(transactionPin),
          'payer_phone': payerPhone,
          'payer_provider': payerProvider,
        },
      );
      final data = res.data;
      if (data is Map) {
        final map = Map<String, dynamic>.from(data);
        if (map['success'] != true && map['error'] != null) {
          map['error'] = translateError(map['error'].toString());
        }
        return map;
      }
      return {'success': false, 'error': 'Réponse inattendue du serveur'};
    } on FunctionException catch (e) {
      // L'Edge Function renvoie un corps JSON {success:false, error} sur 4xx.
      final details = e.details;
      if (details is Map && details['error'] != null) {
        return {
          'success': false,
          'error': translateError(details['error'].toString()),
        };
      }
      return {'success': false, 'error': 'Échec de l\'initiation du transfert'};
    } catch (_) {
      return {
        'success': false,
        'error': 'Le service de transfert est temporairement indisponible',
      };
    }
  }

  /// Traduit les messages d'erreur (pawaPay / serveur) en français explicite.
  static String translateError(String raw) {
    final lower = raw.toLowerCase();

    if (lower.contains('msisdn') && lower.contains('too short')) {
      return 'Numéro trop court. Saisissez le numéro avec l\'indicatif '
          'pays (221 pour le Sénégal, 242 pour le Congo), sans + ni espace.';
    }
    if (lower.contains('msisdn') && lower.contains('too long')) {
      return 'Numéro trop long. Vérifiez l\'indicatif et le numéro.';
    }
    if (lower.contains('invalid') && lower.contains('phone') ||
        lower.contains('invalid_phone') ||
        lower.contains('invalid msisdn')) {
      return 'Numéro de téléphone invalide. Vérifiez l\'indicatif et le numéro.';
    }
    if (lower.contains('provider') &&
        (lower.contains('not') || lower.contains('mismatch'))) {
      return 'L\'opérateur ne correspond pas au numéro. Vérifiez votre choix '
          '(Orange/Free au Sénégal, MTN/Airtel au Congo).';
    }
    if (lower.contains('insufficient') || lower.contains('balance')) {
      return 'Solde insuffisant sur le compte mobile money.';
    }
    if (lower.contains('pin')) return 'PIN incorrect';
    if (lower.contains('expire')) {
      return 'Le devis a expiré, merci d\'en demander un nouveau.';
    }
    if (lower.contains('amount') &&
        (lower.contains('limit') || lower.contains('exceed'))) {
      return 'Montant hors limites autorisées pour ce transfert.';
    }
    if (lower.contains('rejected') || lower.contains('refuse')) {
      return 'Paiement refusé par l\'opérateur. Réessayez ou contactez votre opérateur.';
    }
    // Par défaut : on garde le message tel quel (déjà en français côté RPC).
    return raw;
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
      return {'success': false, 'error': 'Réponse inattendue du serveur'};
    } on PostgrestException catch (error) {
      return {'success': false, 'error': error.message, 'code': error.code};
    } catch (_) {
      return {
        'success': false,
        'error': 'Le service de transfert est temporairement indisponible',
      };
    }
  }
}
