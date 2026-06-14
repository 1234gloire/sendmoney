import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/transaction_model.dart';
import '../../../core/services/supabase_service.dart';
import '../../auth/providers/auth_provider.dart';

class HistoryState {
  static const _unset = Object();

  final List<TransactionModel> transactions;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final String? error;
  final TransactionType? filterType;
  final TransactionStatus? filterStatus;

  const HistoryState({
    this.transactions = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = true,
    this.error,
    this.filterType,
    this.filterStatus,
  });

  HistoryState copyWith({
    List<TransactionModel>? transactions,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    Object? error = _unset,
    Object? filterType = _unset,
    Object? filterStatus = _unset,
  }) {
    return HistoryState(
      transactions: transactions ?? this.transactions,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      error: identical(error, _unset) ? this.error : error as String?,
      filterType: identical(filterType, _unset)
          ? this.filterType
          : filterType as TransactionType?,
      filterStatus: identical(filterStatus, _unset)
          ? this.filterStatus
          : filterStatus as TransactionStatus?,
    );
  }

  bool get hasActiveFilter => filterType != null || filterStatus != null;
}

class HistoryNotifier extends StateNotifier<HistoryState> {
  static const _pageSize = 20;

  final String? _sessionUserId;
  bool _isDisposed = false;

  HistoryNotifier(this._sessionUserId) : super(const HistoryState()) {
    if (_sessionUserId != null) {
      load();
    }
  }

  Future<void> load({
    TransactionType? filterType,
    TransactionStatus? filterStatus,
  }) async {
    final userId =
        _sessionUserId ?? SupabaseService.client.auth.currentUser?.id;
    if (userId == null) return;

    state = HistoryState(
      isLoading: true,
      filterType: filterType,
      filterStatus: filterStatus,
    );

    try {
      final data = await _buildQuery(
        userId,
        filterType,
        filterStatus,
        0,
        _pageSize - 1,
      );
      if (_isDisposed) return;
      final transactions = (data as List)
          .map(
            (t) => TransactionModel.fromSupabase(
              t as Map<String, dynamic>,
              userId,
            ),
          )
          .toList();

      state = state.copyWith(
        transactions: transactions,
        isLoading: false,
        hasMore: transactions.length >= _pageSize,
        error: null,
      );
    } catch (_) {
      if (_isDisposed) return;
      state = state.copyWith(
        isLoading: false,
        error: 'Impossible de charger l\'historique',
      );
    }
  }

  Future<void> loadMore() async {
    if (!state.hasMore || state.isLoadingMore || state.isLoading) return;
    final userId =
        _sessionUserId ?? SupabaseService.client.auth.currentUser?.id;
    if (userId == null) return;

    state = state.copyWith(isLoadingMore: true);
    try {
      final offset = state.transactions.length;
      final data = await _buildQuery(
        userId,
        state.filterType,
        state.filterStatus,
        offset,
        offset + _pageSize - 1,
      );
      if (_isDisposed) return;
      final more = (data as List)
          .map(
            (t) => TransactionModel.fromSupabase(
              t as Map<String, dynamic>,
              userId,
            ),
          )
          .toList();

      state = state.copyWith(
        transactions: [...state.transactions, ...more],
        isLoadingMore: false,
        hasMore: more.length >= _pageSize,
      );
    } catch (_) {
      if (_isDisposed) return;
      state = state.copyWith(isLoadingMore: false);
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  Future<dynamic> _buildQuery(
    String userId,
    TransactionType? filterType,
    TransactionStatus? filterStatus,
    int from,
    int to,
  ) async {
    var query = SupabaseService.client
        .from('transactions')
        .select(
          '*, sender:profiles!sender_id(full_name, phone), receiver:profiles!receiver_id(full_name, phone)',
        )
        .or('sender_id.eq.$userId,receiver_id.eq.$userId');

    if (filterType != null) {
      query = query.eq('type', _typeToDb(filterType));
    }
    if (filterStatus != null) {
      query = query.eq('status', _statusToDb(filterStatus));
    }

    return query.order('created_at', ascending: false).range(from, to);
  }

  static String _typeToDb(TransactionType type) {
    switch (type) {
      case TransactionType.deposit:
        return 'cashin';
      case TransactionType.withdrawal:
        return 'cashout';
      case TransactionType.merchantPayment:
        return 'payment';
      case TransactionType.reversal:
        return 'reversal';
      default:
        return 'transfer';
    }
  }

  static String _statusToDb(TransactionStatus status) {
    switch (status) {
      case TransactionStatus.success:
        return 'completed';
      case TransactionStatus.failed:
        return 'failed';
      case TransactionStatus.cancelled:
        return 'cancelled';
      default:
        return 'pending';
    }
  }
}

final historyProvider = StateNotifierProvider<HistoryNotifier, HistoryState>((
  ref,
) {
  final sessionUserId = ref.watch(
    authProvider.select((state) => state.user?.id),
  );
  return HistoryNotifier(sessionUserId);
});
