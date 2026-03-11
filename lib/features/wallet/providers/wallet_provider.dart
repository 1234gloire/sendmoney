import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/wallet_model.dart';
import '../../../core/models/transaction_model.dart';

class WalletState {
  final WalletModel? wallet;
  final List<TransactionModel> recentTransactions;
  final bool isLoading;
  final bool isBalanceVisible;
  final String? error;

  const WalletState({
    this.wallet,
    this.recentTransactions = const [],
    this.isLoading = false,
    this.isBalanceVisible = true,
    this.error,
  });

  WalletState copyWith({
    WalletModel? wallet,
    List<TransactionModel>? recentTransactions,
    bool? isLoading,
    bool? isBalanceVisible,
    String? error,
  }) {
    return WalletState(
      wallet: wallet ?? this.wallet,
      recentTransactions: recentTransactions ?? this.recentTransactions,
      isLoading: isLoading ?? this.isLoading,
      isBalanceVisible: isBalanceVisible ?? this.isBalanceVisible,
      error: error ?? this.error,
    );
  }
}

class WalletNotifier extends StateNotifier<WalletState> {
  WalletNotifier() : super(const WalletState()) {
    loadWallet();
  }

  Future<void> loadWallet() async {
    state = state.copyWith(isLoading: true);
    await Future.delayed(const Duration(milliseconds: 800));
    final wallet = WalletModel(
      id: 'wlt_001',
      userId: 'usr_001',
      balance: 125000,
      lockedBalance: 0,
      currency: 'XAF',
      status: WalletStatus.active,
      updatedAt: DateTime.now(),
    );
    final transactions = _mockTransactions();
    state = state.copyWith(wallet: wallet, recentTransactions: transactions, isLoading: false);
  }

  void toggleBalanceVisibility() {
    state = state.copyWith(isBalanceVisible: !state.isBalanceVisible);
  }

  List<TransactionModel> _mockTransactions() {
    return [
      TransactionModel(
        id: 'txn_001', walletId: 'wlt_001',
        type: TransactionType.transfer, status: TransactionStatus.success,
        direction: TransactionDirection.sent, amount: 15000, fee: 150,
        currency: 'XAF', createdAt: DateTime.now().subtract(const Duration(hours: 2)),
        receiverName: 'Marie Nguesso', receiverPhone: '+242 06 123 4567',
        description: 'Remboursement',
      ),
      TransactionModel(
        id: 'txn_002', walletId: 'wlt_001',
        type: TransactionType.deposit, status: TransactionStatus.success,
        direction: TransactionDirection.received, amount: 50000, fee: 0,
        currency: 'XAF', createdAt: DateTime.now().subtract(const Duration(days: 1)),
        agentName: 'Agent Central', description: 'Dépôt espèces',
      ),
      TransactionModel(
        id: 'txn_003', walletId: 'wlt_001',
        type: TransactionType.merchantPayment, status: TransactionStatus.success,
        direction: TransactionDirection.sent, amount: 8500, fee: 43,
        currency: 'XAF', createdAt: DateTime.now().subtract(const Duration(days: 2)),
        merchantName: 'Supermarché Casino', description: 'Paiement QR',
      ),
      TransactionModel(
        id: 'txn_004', walletId: 'wlt_001',
        type: TransactionType.transfer, status: TransactionStatus.success,
        direction: TransactionDirection.received, amount: 20000, fee: 0,
        currency: 'XAF', createdAt: DateTime.now().subtract(const Duration(days: 3)),
        senderName: 'Paul Bongo', senderPhone: '+242 05 987 6543',
      ),
      TransactionModel(
        id: 'txn_005', walletId: 'wlt_001',
        type: TransactionType.withdrawal, status: TransactionStatus.success,
        direction: TransactionDirection.sent, amount: 30000, fee: 450,
        currency: 'XAF', createdAt: DateTime.now().subtract(const Duration(days: 4)),
        agentName: 'Agent Poto-Poto',
      ),
    ];
  }
}

final walletProvider = StateNotifierProvider<WalletNotifier, WalletState>((ref) => WalletNotifier());
