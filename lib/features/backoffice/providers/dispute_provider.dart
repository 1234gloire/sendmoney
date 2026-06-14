import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/supabase_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// ENUMS
// ─────────────────────────────────────────────────────────────────────────────

enum DisputeStatus { open, investigating, resolved, rejected, reversed }

enum DisputeType {
  wrongRecipient,
  cashNotReceived,
  merchantDispute,
  doubleAttempt,
  other,
}

extension DisputeStatusX on DisputeStatus {
  String get dbValue {
    switch (this) {
      case DisputeStatus.open:          return 'open';
      case DisputeStatus.investigating: return 'investigating';
      case DisputeStatus.resolved:      return 'resolved';
      case DisputeStatus.rejected:      return 'rejected';
      case DisputeStatus.reversed:      return 'reversed';
    }
  }

  String get label {
    switch (this) {
      case DisputeStatus.open:          return 'Ouvert';
      case DisputeStatus.investigating: return 'En cours';
      case DisputeStatus.resolved:      return 'Résolu';
      case DisputeStatus.rejected:      return 'Rejeté';
      case DisputeStatus.reversed:      return 'Reversé';
    }
  }

  bool get isTerminal =>
      this == DisputeStatus.resolved ||
      this == DisputeStatus.rejected ||
      this == DisputeStatus.reversed;

  static DisputeStatus fromDb(String v) {
    switch (v) {
      case 'investigating': return DisputeStatus.investigating;
      case 'resolved':      return DisputeStatus.resolved;
      case 'rejected':      return DisputeStatus.rejected;
      case 'reversed':      return DisputeStatus.reversed;
      default:              return DisputeStatus.open;
    }
  }
}

extension DisputeTypeX on DisputeType {
  String get dbValue {
    switch (this) {
      case DisputeType.wrongRecipient:  return 'wrong_recipient';
      case DisputeType.cashNotReceived: return 'cash_not_received';
      case DisputeType.merchantDispute: return 'merchant_dispute';
      case DisputeType.doubleAttempt:   return 'double_attempt';
      case DisputeType.other:           return 'other';
    }
  }

  String get label {
    switch (this) {
      case DisputeType.wrongRecipient:  return 'Mauvais destinataire';
      case DisputeType.cashNotReceived: return 'Cash non reçu';
      case DisputeType.merchantDispute: return 'Litige marchand';
      case DisputeType.doubleAttempt:   return 'Double tentative';
      case DisputeType.other:           return 'Autre';
    }
  }

  bool get canReverse =>
      this == DisputeType.wrongRecipient ||
      this == DisputeType.merchantDispute;

  static DisputeType fromDb(String v) {
    switch (v) {
      case 'wrong_recipient':  return DisputeType.wrongRecipient;
      case 'cash_not_received': return DisputeType.cashNotReceived;
      case 'merchant_dispute': return DisputeType.merchantDispute;
      case 'double_attempt':   return DisputeType.doubleAttempt;
      default:                 return DisputeType.other;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────────

class DisputeModel {
  final String id;
  final String transactionId;
  final DisputeType type;
  final DisputeStatus status;
  final String description;
  final String? resolutionNote;
  final String? reporterName;
  final String? reporterPhone;
  final String? reporterId;
  final String? assignedName;
  final String? txReference;
  final double txAmount;
  final double txFees;
  final String txType;
  final DateTime txDate;
  final DateTime createdAt;
  final DateTime updatedAt;

  const DisputeModel({
    required this.id,
    required this.transactionId,
    required this.type,
    required this.status,
    required this.description,
    required this.txAmount,
    required this.txFees,
    required this.txType,
    required this.txDate,
    required this.createdAt,
    required this.updatedAt,
    this.resolutionNote,
    this.reporterName,
    this.reporterPhone,
    this.reporterId,
    this.assignedName,
    this.txReference,
  });

  factory DisputeModel.fromJson(Map<String, dynamic> j) {
    return DisputeModel(
      id:             j['id'] as String,
      transactionId:  j['transaction_id'] as String,
      type:           DisputeTypeX.fromDb(j['type'] as String? ?? 'other'),
      status:         DisputeStatusX.fromDb(j['status'] as String? ?? 'open'),
      description:    j['description'] as String? ?? '',
      resolutionNote: j['resolution_note'] as String?,
      reporterName:   j['reporter_name'] as String?,
      reporterPhone:  j['reporter_phone'] as String?,
      reporterId:     j['reporter_id'] as String?,
      assignedName:   j['assigned_name'] as String?,
      txReference:    j['tx_reference'] as String?,
      txAmount:       (j['tx_amount'] as num?)?.toDouble() ?? 0,
      txFees:         (j['tx_fees']  as num?)?.toDouble() ?? 0,
      txType:         j['tx_type'] as String? ?? '',
      txDate:         DateTime.parse(j['tx_date'] as String),
      createdAt:      DateTime.parse(j['created_at'] as String),
      updatedAt:      DateTime.parse(j['updated_at'] as String),
    );
  }
}

class DisputeNote {
  final String id;
  final String content;
  final bool isInternal;
  final String authorName;
  final DateTime createdAt;

  const DisputeNote({
    required this.id,
    required this.content,
    required this.isInternal,
    required this.authorName,
    required this.createdAt,
  });

  factory DisputeNote.fromJson(Map<String, dynamic> j) {
    return DisputeNote(
      id:          j['id'] as String,
      content:     j['content'] as String,
      isInternal:  j['is_internal'] as bool? ?? false,
      authorName:  j['author_name'] as String? ?? 'Inconnu',
      createdAt:   DateTime.parse(j['created_at'] as String),
    );
  }
}

class DisputeDetail {
  final DisputeModel dispute;
  final List<DisputeNote> notes;
  // reversal info
  final String? reversalId;
  final String? reversalReason;
  final DateTime? reversalDate;
  final String? reversalExecutedBy;
  final String? txReceiverName;

  const DisputeDetail({
    required this.dispute,
    required this.notes,
    this.reversalId,
    this.reversalReason,
    this.reversalDate,
    this.reversalExecutedBy,
    this.txReceiverName,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// BACKOFFICE LIST PROVIDER
// ─────────────────────────────────────────────────────────────────────────────

class BoDisputeState {
  final List<DisputeModel> items;
  final int total;
  final int page;
  final bool isLoading;
  final String? error;
  final DisputeStatus? filterStatus;
  final DisputeType? filterType;

  const BoDisputeState({
    this.items = const [],
    this.total = 0,
    this.page = 1,
    this.isLoading = false,
    this.error,
    this.filterStatus,
    this.filterType,
  });

  bool get hasMore => items.length < total;

  BoDisputeState copyWith({
    List<DisputeModel>? items,
    int? total,
    int? page,
    bool? isLoading,
    String? error,
    Object? filterStatus = _unset,
    Object? filterType = _unset,
  }) {
    return BoDisputeState(
      items:        items ?? this.items,
      total:        total ?? this.total,
      page:         page ?? this.page,
      isLoading:    isLoading ?? this.isLoading,
      error:        error,
      filterStatus: identical(filterStatus, _unset)
          ? this.filterStatus
          : filterStatus as DisputeStatus?,
      filterType:   identical(filterType, _unset)
          ? this.filterType
          : filterType as DisputeType?,
    );
  }

  static const _unset = Object();
}

class BoDisputeNotifier extends StateNotifier<BoDisputeState> {
  BoDisputeNotifier() : super(const BoDisputeState()) {
    load();
  }

  static const _limit = 30;

  Future<void> load({bool reset = true}) async {
    if (state.isLoading) return;
    final page = reset ? 1 : state.page + 1;
    state = state.copyWith(isLoading: true, error: null);

    try {
      final res = await SupabaseService.client.rpc(
        'admin_list_disputes',
        params: {
          'p_page':   page,
          'p_limit':  _limit,
          if (state.filterStatus != null)
            'p_status': state.filterStatus!.dbValue,
          if (state.filterType != null)
            'p_type': state.filterType!.dbValue,
        },
      ) as Map<String, dynamic>;

      final newItems = (res['items'] as List)
          .map((e) => DisputeModel.fromJson(e as Map<String, dynamic>))
          .toList();

      state = state.copyWith(
        items:     reset ? newItems : [...state.items, ...newItems],
        total:     res['total'] as int,
        page:      page,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
      );
    }
  }

  static const _unset = Object();

  void setFilters({
    Object? status = _unset,
    Object? type   = _unset,
  }) {
    state = state.copyWith(
      filterStatus: identical(status, _unset) ? state.filterStatus : status as DisputeStatus?,
      filterType:   identical(type,   _unset) ? state.filterType   : type   as DisputeType?,
    );
    load();
  }

  void clearFilters() {
    state = BoDisputeState();
    load(reset: true);
  }

  Future<void> refresh() => load(reset: true);
}

final boDisputeProvider =
    StateNotifierProvider<BoDisputeNotifier, BoDisputeState>(
  (ref) => BoDisputeNotifier(),
);

// ─────────────────────────────────────────────────────────────────────────────
// DETAIL PROVIDER (autoDispose + family)
// ─────────────────────────────────────────────────────────────────────────────

class BoDisputeDetailState {
  final DisputeDetail? detail;
  final bool isLoading;
  final String? error;

  const BoDisputeDetailState({
    this.detail,
    this.isLoading = false,
    this.error,
  });

  BoDisputeDetailState copyWith({
    DisputeDetail? detail,
    bool? isLoading,
    String? error,
  }) {
    return BoDisputeDetailState(
      detail:    detail ?? this.detail,
      isLoading: isLoading ?? this.isLoading,
      error:     error,
    );
  }
}

class BoDisputeDetailNotifier
    extends StateNotifier<BoDisputeDetailState> {
  final String disputeId;

  BoDisputeDetailNotifier(this.disputeId)
      : super(const BoDisputeDetailState(isLoading: true)) {
    load();
  }

  Future<void> load() async {
    state = const BoDisputeDetailState(isLoading: true);
    try {
      final res = await SupabaseService.client.rpc(
        'admin_get_dispute',
        params: {'p_dispute_id': disputeId},
      ) as Map<String, dynamic>;

      final d = res['dispute'] as Map<String, dynamic>;
      final notesRaw = res['notes'] as List? ?? [];

      final dispute = DisputeModel.fromJson({
        ...d,
        // admin_get_dispute returns reporter_id separately
        'reporter_id': d['reporter_id'],
      });

      final notes = notesRaw
          .map((n) => DisputeNote.fromJson(n as Map<String, dynamic>))
          .toList();

      state = BoDisputeDetailState(
        detail: DisputeDetail(
          dispute:            dispute,
          notes:              notes,
          reversalId:         d['reversal_id'] as String?,
          reversalReason:     d['reversal_reason'] as String?,
          reversalDate:       d['reversal_date'] != null
              ? DateTime.parse(d['reversal_date'] as String)
              : null,
          reversalExecutedBy: d['reversal_executed_by'] as String?,
          txReceiverName:     d['tx_receiver_name'] as String?,
        ),
      );
    } catch (e) {
      state = BoDisputeDetailState(error: e.toString());
    }
  }

  Future<String?> updateStatus(
    DisputeStatus newStatus, {
    String? note,
  }) async {
    try {
      await SupabaseService.client.rpc(
        'admin_update_dispute_status',
        params: {
          'p_dispute_id': disputeId,
          'p_new_status': newStatus.dbValue,
          if (note != null && note.isNotEmpty) 'p_note': note,
        },
      );
      await load();
      return null;
    } catch (e) {
      final msg = e.toString();
      final idx = msg.indexOf(': ');
      return idx >= 0 ? msg.substring(idx + 2) : msg;
    }
  }

  Future<String?> addNote(String content, {bool isInternal = true}) async {
    try {
      await SupabaseService.client.rpc(
        'admin_add_dispute_note',
        params: {
          'p_dispute_id':  disputeId,
          'p_content':     content,
          'p_is_internal': isInternal,
        },
      );
      await load();
      return null;
    } catch (e) {
      final msg = e.toString();
      final idx = msg.indexOf(': ');
      return idx >= 0 ? msg.substring(idx + 2) : msg;
    }
  }

  Future<String?> reverseTransaction(String reason) async {
    try {
      await SupabaseService.client.rpc(
        'admin_reverse_transaction',
        params: {
          'p_dispute_id': disputeId,
          'p_reason':     reason,
        },
      );
      await load();
      return null;
    } catch (e) {
      final msg = e.toString();
      final idx = msg.indexOf(': ');
      return idx >= 0 ? msg.substring(idx + 2) : msg;
    }
  }
}

final boDisputeDetailProvider = StateNotifierProvider.autoDispose
    .family<BoDisputeDetailNotifier, BoDisputeDetailState, String>(
  (ref, disputeId) => BoDisputeDetailNotifier(disputeId),
);
