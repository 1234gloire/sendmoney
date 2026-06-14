import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/supabase_service.dart';
import '../../auth/providers/auth_provider.dart';

// ─── Model léger (vue client) ────────────────────────────────────────────────

class MyDisputeEntry {
  final String id;
  final String transactionId;
  final String type;
  final String status;
  final String description;
  final String? resolutionNote;
  final String? txReference;
  final double txAmount;
  final String txType;
  final DateTime txDate;
  final DateTime createdAt;
  final DateTime updatedAt;

  const MyDisputeEntry({
    required this.id,
    required this.transactionId,
    required this.type,
    required this.status,
    required this.description,
    required this.txAmount,
    required this.txType,
    required this.txDate,
    required this.createdAt,
    required this.updatedAt,
    this.resolutionNote,
    this.txReference,
  });

  factory MyDisputeEntry.fromJson(Map<String, dynamic> j) {
    return MyDisputeEntry(
      id:             j['id'] as String,
      transactionId:  j['transaction_id'] as String,
      type:           j['type'] as String? ?? 'other',
      status:         j['status'] as String? ?? 'open',
      description:    j['description'] as String? ?? '',
      resolutionNote: j['resolution_note'] as String?,
      txReference:    j['tx_reference'] as String?,
      txAmount:       (j['tx_amount'] as num?)?.toDouble() ?? 0,
      txType:         j['tx_type'] as String? ?? '',
      txDate:         DateTime.parse(j['tx_date'] as String),
      createdAt:      DateTime.parse(j['created_at'] as String),
      updatedAt:      DateTime.parse(j['updated_at'] as String),
    );
  }

  bool get isOpen       => status == 'open';
  bool get isActive     => status == 'open' || status == 'investigating';
  bool get isTerminal   => status == 'resolved' || status == 'rejected' || status == 'reversed';

  String get statusLabel {
    switch (status) {
      case 'open':          return 'Ouvert';
      case 'investigating': return 'En cours';
      case 'resolved':      return 'Résolu';
      case 'rejected':      return 'Rejeté';
      case 'reversed':      return 'Reversé';
      default:              return status;
    }
  }

  String get typeLabel {
    switch (type) {
      case 'wrong_recipient':   return 'Mauvais destinataire';
      case 'cash_not_received': return 'Cash non reçu';
      case 'merchant_dispute':  return 'Litige marchand';
      case 'double_attempt':    return 'Double tentative';
      default:                  return 'Autre';
    }
  }
}

// ─── State ───────────────────────────────────────────────────────────────────

class MyDisputesState {
  final List<MyDisputeEntry> items;
  final bool isLoading;
  final String? error;

  const MyDisputesState({
    this.items = const [],
    this.isLoading = false,
    this.error,
  });

  /// Map transactionId → dispute (pour lookup rapide dans l'historique)
  Map<String, MyDisputeEntry> get byTransactionId =>
      {for (final d in items) d.transactionId: d};
}

// ─── Notifier ─────────────────────────────────────────────────────────────────

class MyDisputesNotifier extends StateNotifier<MyDisputesState> {
  final String? _sessionUserId;
  bool _isDisposed = false;

  MyDisputesNotifier(this._sessionUserId)
      : super(const MyDisputesState(isLoading: true)) {
    if (_sessionUserId != null) {
      load();
    } else {
      state = const MyDisputesState();
    }
  }

  Future<void> load() async {
    final userId =
        _sessionUserId ?? SupabaseService.client.auth.currentUser?.id;
    if (userId == null) {
      state = const MyDisputesState();
      return;
    }

    state = const MyDisputesState(isLoading: true);
    try {
      final res = await SupabaseService.client.rpc(
        'my_disputes',
        params: {'p_page': 1, 'p_limit': 100},
      ) as Map<String, dynamic>;

      if (_isDisposed) return;

      final items = (res['items'] as List)
          .map((e) => MyDisputeEntry.fromJson(e as Map<String, dynamic>))
          .toList();

      state = MyDisputesState(items: items);
    } catch (e) {
      if (_isDisposed) return;
      state = MyDisputesState(error: e.toString());
    }
  }

  Future<String?> report({
    required String transactionId,
    required String type,
    required String description,
  }) async {
    try {
      await SupabaseService.client.rpc(
        'report_dispute',
        params: {
          'p_transaction_id': transactionId,
          'p_type':           type,
          'p_description':    description,
        },
      );
      await load(); // refresh
      return null;
    } catch (e) {
      final msg = e.toString();
      final idx = msg.indexOf(': ');
      return idx >= 0 ? msg.substring(idx + 2) : msg;
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}

final myDisputesProvider =
    StateNotifierProvider<MyDisputesNotifier, MyDisputesState>(
  (ref) {
    final sessionUserId = ref.watch(
      authProvider.select((state) => state.user?.id),
    );
    return MyDisputesNotifier(sessionUserId);
  },
);
