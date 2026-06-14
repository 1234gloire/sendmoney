import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/transaction_model.dart';
import '../../../core/services/supabase_service.dart';
import '../../auth/providers/auth_provider.dart';

// ─── Period ───────────────────────────────────────────────────────────────────

enum SalesPeriod { today, week, month }

extension SalesPeriodExt on SalesPeriod {
  String get label {
    switch (this) {
      case SalesPeriod.today:
        return 'Aujourd\'hui';
      case SalesPeriod.week:
        return '7 jours';
      case SalesPeriod.month:
        return '30 jours';
    }
  }

  DateTime get dateFrom {
    final now = DateTime.now();
    switch (this) {
      case SalesPeriod.today:
        return DateTime(now.year, now.month, now.day);
      case SalesPeriod.week:
        return now.subtract(const Duration(days: 6));
      case SalesPeriod.month:
        return now.subtract(const Duration(days: 29));
    }
  }
}

// ─── State ────────────────────────────────────────────────────────────────────

class MerchantSalesState {
  final SalesPeriod period;
  final List<TransactionModel> transactions;
  final bool isLoading;
  final String? error;

  const MerchantSalesState({
    this.period = SalesPeriod.today,
    this.transactions = const [],
    this.isLoading = false,
    this.error,
  });

  double get totalRevenue => transactions.fold(0, (s, t) => s + t.amount);
  int get totalCount => transactions.length;
  double get avgTicket =>
      totalCount > 0 ? totalRevenue / totalCount : 0;

  MerchantSalesState copyWith({
    SalesPeriod? period,
    List<TransactionModel>? transactions,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return MerchantSalesState(
      period: period ?? this.period,
      transactions: transactions ?? this.transactions,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

// ─── Notifier ────────────────────────────────────────────────────────────────

class MerchantSalesNotifier extends StateNotifier<MerchantSalesState> {
  final String? _sessionUserId;
  bool _isDisposed = false;

  MerchantSalesNotifier(this._sessionUserId)
      : super(const MerchantSalesState()) {
    if (_sessionUserId != null) {
      load(SalesPeriod.today);
    }
  }

  Future<void> load(SalesPeriod period) async {
    final userId =
        _sessionUserId ?? SupabaseService.client.auth.currentUser?.id;
    if (userId == null) return;

    state = state.copyWith(period: period, isLoading: true, clearError: true);

    try {
      final dateFrom = period.dateFrom.toUtc().toIso8601String();

      final data = await SupabaseService.client
          .from('transactions')
          .select(
            '*, sender:profiles!sender_id(full_name, phone), receiver:profiles!receiver_id(full_name, phone)',
          )
          .eq('type', 'payment')
          .eq('receiver_id', userId)
          .eq('status', 'completed')
          .gte('created_at', dateFrom)
          .order('created_at', ascending: false);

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
        clearError: true,
      );
    } catch (_) {
      if (_isDisposed) return;
      state = state.copyWith(
        isLoading: false,
        error: 'Impossible de charger les ventes',
      );
    }
  }

  Future<void> changePeriod(SalesPeriod period) => load(period);

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}

// ─── Provider ────────────────────────────────────────────────────────────────

final merchantSalesProvider =
    StateNotifierProvider<MerchantSalesNotifier, MerchantSalesState>((ref) {
  final sessionUserId = ref.watch(
    authProvider.select((s) => s.user?.id),
  );
  return MerchantSalesNotifier(sessionUserId);
});

// Commission earned for a given period (uses merchant commission rate)
double computeCommissionEarned(
  double totalRevenue,
  double commissionRate,
) {
  return totalRevenue * commissionRate / 100;
}
