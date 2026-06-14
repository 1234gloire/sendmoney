import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/wallet_model.dart';
import '../../../core/models/transaction_model.dart';
import '../../../core/services/supabase_service.dart';
import '../../auth/providers/auth_provider.dart';

class WalletState {
  static const _unset = Object();

  final WalletModel? wallet;
  final List<TransactionModel> recentTransactions;
  final List<TransactionModel> todayTransactions;
  final bool isLoading;
  final bool isBalanceVisible;
  final String? error;

  const WalletState({
    this.wallet,
    this.recentTransactions = const [],
    this.todayTransactions = const [],
    this.isLoading = false,
    this.isBalanceVisible = true,
    this.error,
  });

  WalletState copyWith({
    Object? wallet = _unset,
    List<TransactionModel>? recentTransactions,
    List<TransactionModel>? todayTransactions,
    bool? isLoading,
    bool? isBalanceVisible,
    Object? error = _unset,
  }) {
    return WalletState(
      wallet: identical(wallet, _unset) ? this.wallet : wallet as WalletModel?,
      recentTransactions: recentTransactions ?? this.recentTransactions,
      todayTransactions: todayTransactions ?? this.todayTransactions,
      isLoading: isLoading ?? this.isLoading,
      isBalanceVisible: isBalanceVisible ?? this.isBalanceVisible,
      error: identical(error, _unset) ? this.error : error as String?,
    );
  }
}

class WalletNotifier extends StateNotifier<WalletState> {
  final String? _sessionUserId;
  int _loadRequestId = 0;
  bool _isDisposed = false;

  WalletNotifier(this._sessionUserId) : super(const WalletState()) {
    if (_sessionUserId != null) {
      loadWallet();
    }
  }

  Future<void> loadWallet() async {
    final userId =
        _sessionUserId ?? SupabaseService.client.auth.currentUser?.id;
    if (userId == null) {
      state = const WalletState();
      return;
    }

    final requestId = ++_loadRequestId;
    final keepCurrentState = state.wallet?.userId == userId;

    state = state.copyWith(
      wallet: keepCurrentState ? WalletState._unset : null,
      recentTransactions: keepCurrentState
          ? state.recentTransactions
          : const [],
      todayTransactions: keepCurrentState ? state.todayTransactions : const [],
      isLoading: true,
      error: null,
    );
    try {
      final todayStart = DateTime(
        DateTime.now().year,
        DateTime.now().month,
        DateTime.now().day,
      );

      // Charger le wallet
      final walletData = await SupabaseService.client
          .from('wallets')
          .select()
          .eq('user_id', userId)
          .single();
      final wallet = WalletModel.fromJson(walletData);

      // Charger les transactions récentes avec les noms des utilisateurs
      final txData = await SupabaseService.client
          .from('transactions')
          .select(
            '*, sender:profiles!sender_id(full_name, phone), receiver:profiles!receiver_id(full_name, phone)',
          )
          .or('sender_id.eq.$userId,receiver_id.eq.$userId')
          .order('created_at', ascending: false)
          .limit(5);

      final transactions = (txData as List)
          .map(
            (t) => TransactionModel.fromSupabase(
              t as Map<String, dynamic>,
              userId,
            ),
          )
          .toList();

      final todayTxData = await SupabaseService.client
          .from('transactions')
          .select(
            '*, sender:profiles!sender_id(full_name, phone), receiver:profiles!receiver_id(full_name, phone)',
          )
          .or('sender_id.eq.$userId,receiver_id.eq.$userId')
          .gte('created_at', todayStart.toIso8601String())
          .order('created_at', ascending: false);

      final todayTransactions = (todayTxData as List)
          .map(
            (t) => TransactionModel.fromSupabase(
              t as Map<String, dynamic>,
              userId,
            ),
          )
          .toList();

      if (!_canApplyResult(requestId)) return;

      state = state.copyWith(
        wallet: wallet,
        recentTransactions: transactions,
        todayTransactions: todayTransactions,
        isLoading: false,
      );
    } catch (e) {
      if (!_canApplyResult(requestId)) return;
      state = state.copyWith(
        isLoading: false,
        error: 'Impossible de charger le portefeuille',
      );
    }
  }

  bool _canApplyResult(int requestId) {
    return !_isDisposed && requestId == _loadRequestId;
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  void toggleBalanceVisibility() {
    state = state.copyWith(isBalanceVisible: !state.isBalanceVisible);
  }
}

final walletProvider = StateNotifierProvider<WalletNotifier, WalletState>((
  ref,
) {
  final sessionUserId = ref.watch(
    authProvider.select((state) => state.user?.id),
  );
  return WalletNotifier(sessionUserId);
});
