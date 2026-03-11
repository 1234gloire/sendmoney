import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/models/transaction_model.dart';
import '../../../app/routes.dart';
import '../../wallet/providers/wallet_provider.dart';
import '../../auth/providers/auth_provider.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final walletState = ref.watch(walletProvider);
    final authState = ref.watch(authProvider);
    final user = authState.user;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () => ref.read(walletProvider.notifier).loadWallet(),
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _buildHeader(context, ref, user?.firstName ?? 'Utilisateur', walletState)),
            SliverToBoxAdapter(child: _buildQuickActions(context)),
            SliverToBoxAdapter(child: _buildRecentTransactions(context, walletState)),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, WidgetRef ref, String firstName, WalletState state) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.walletGradientStart, Color(0xFF0D47A1)],
        ),
        borderRadius: BorderRadius.only(bottomLeft: Radius.circular(28), bottomRight: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 56, 24, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Bonjour, $firstName 👋', style: const TextStyle(color: Colors.white70, fontSize: 14, fontFamily: 'Poppins')),
                  const Text('Votre portefeuille', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700, fontFamily: 'Poppins')),
                ],
              ),
              Row(
                children: [
                  IconButton(
                    onPressed: () => context.push(AppRoutes.notifications),
                    icon: Stack(
                      children: [
                        const Icon(Icons.notifications_outlined, color: Colors.white, size: 26),
                        Positioned(right: 0, top: 0, child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.error, shape: BoxShape.circle))),
                      ],
                    ),
                  ),
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: Colors.white24,
                    child: Text(firstName.isNotEmpty ? firstName[0].toUpperCase() : 'U', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 28),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Solde disponible', style: TextStyle(color: Colors.white70, fontSize: 13, fontFamily: 'Poppins')),
                    GestureDetector(
                      onTap: () => ref.read(walletProvider.notifier).toggleBalanceVisibility(),
                      child: Icon(
                        state.isBalanceVisible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        color: Colors.white70, size: 20,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                state.isLoading
                    ? Container(height: 36, width: 180, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(8)))
                    : Text(
                        state.isBalanceVisible
                            ? CurrencyFormatter.format(state.wallet?.availableBalance ?? 0)
                            : '••••••• FCFA',
                        style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700, fontFamily: 'Poppins'),
                      ),
                const SizedBox(height: 4),
                Text(
                  state.wallet?.id != null ? 'Wallet ID: ${state.wallet!.id}' : '',
                  style: const TextStyle(color: Colors.white54, fontSize: 11, fontFamily: 'Poppins'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActions(BuildContext context) {
    final actions = [
      _QuickAction(icon: Icons.send_rounded, label: 'Envoyer', color: AppColors.transferColor, route: AppRoutes.transfer),
      _QuickAction(icon: Icons.add_circle_outline_rounded, label: 'Dépôt', color: AppColors.depositColor, route: AppRoutes.cashIn),
      _QuickAction(icon: Icons.arrow_circle_down_rounded, label: 'Retrait', color: AppColors.withdrawColor, route: AppRoutes.cashOut),
      _QuickAction(icon: Icons.qr_code_scanner_rounded, label: 'Scanner', color: AppColors.paymentColor, route: AppRoutes.scanQr),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Actions rapides', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: actions.map((a) => _buildActionItem(context, a)).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildActionItem(BuildContext context, _QuickAction action) {
    return GestureDetector(
      onTap: () => context.push(action.route),
      child: Column(
        children: [
          Container(
            width: 60, height: 60,
            decoration: BoxDecoration(color: action.color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
            child: Icon(action.icon, color: action.color, size: 28),
          ),
          const SizedBox(height: 8),
          Text(action.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textSecondary)),
        ],
      ),
    );
  }

  Widget _buildRecentTransactions(BuildContext context, WalletState state) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Transactions récentes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              GestureDetector(
                onTap: () => context.push(AppRoutes.history),
                child: const Text('Voir tout', style: TextStyle(fontSize: 13, color: AppColors.primary, fontWeight: FontWeight.w500)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (state.isLoading)
            ...List.generate(3, (_) => _buildTransactionSkeleton())
          else if (state.recentTransactions.isEmpty)
            const Center(child: Padding(
              padding: EdgeInsets.all(32),
              child: Text('Aucune transaction', style: TextStyle(color: AppColors.textHint)),
            ))
          else
            ...state.recentTransactions.take(5).map((t) => _buildTransactionItem(t)),
        ],
      ),
    );
  }

  Widget _buildTransactionItem(TransactionModel tx) {
    final isReceived = tx.direction == TransactionDirection.received;
    final icon = _getTransactionIcon(tx.type);
    final color = _getTransactionColor(tx.type);
    final title = _getTransactionTitle(tx);
    final subtitle = _getTransactionSubtitle(tx);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${isReceived ? '+' : '-'}${CurrencyFormatter.format(tx.amount)}',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: isReceived ? AppColors.success : AppColors.textPrimary),
              ),
              const SizedBox(height: 2),
              Text(DateFormatter.formatRelative(tx.createdAt), style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionSkeleton() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.shimmerBase, borderRadius: BorderRadius.circular(14)),
      height: 70,
    );
  }

  IconData _getTransactionIcon(TransactionType type) {
    switch (type) {
      case TransactionType.transfer: return Icons.swap_horiz_rounded;
      case TransactionType.deposit: return Icons.add_circle_outline_rounded;
      case TransactionType.withdrawal: return Icons.arrow_circle_down_rounded;
      case TransactionType.merchantPayment: return Icons.store_outlined;
      default: return Icons.receipt_outlined;
    }
  }

  Color _getTransactionColor(TransactionType type) {
    switch (type) {
      case TransactionType.transfer: return AppColors.transferColor;
      case TransactionType.deposit: return AppColors.depositColor;
      case TransactionType.withdrawal: return AppColors.withdrawColor;
      case TransactionType.merchantPayment: return AppColors.paymentColor;
      default: return AppColors.textSecondary;
    }
  }

  String _getTransactionTitle(TransactionModel tx) {
    switch (tx.type) {
      case TransactionType.transfer:
        return tx.direction == TransactionDirection.sent
            ? (tx.receiverName ?? tx.receiverPhone ?? 'Transfert')
            : (tx.senderName ?? tx.senderPhone ?? 'Transfert reçu');
      case TransactionType.deposit: return tx.agentName ?? 'Dépôt agent';
      case TransactionType.withdrawal: return tx.agentName ?? 'Retrait agent';
      case TransactionType.merchantPayment: return tx.merchantName ?? 'Paiement marchand';
      default: return 'Transaction';
    }
  }

  String _getTransactionSubtitle(TransactionModel tx) {
    switch (tx.type) {
      case TransactionType.transfer: return tx.direction == TransactionDirection.sent ? 'Transfert envoyé' : 'Transfert reçu';
      case TransactionType.deposit: return 'Dépôt espèces';
      case TransactionType.withdrawal: return 'Retrait espèces';
      case TransactionType.merchantPayment: return 'Paiement QR';
      default: return 'Transaction';
    }
  }
}

class _QuickAction {
  final IconData icon;
  final String label;
  final Color color;
  final String route;
  const _QuickAction({required this.icon, required this.label, required this.color, required this.route});
}
