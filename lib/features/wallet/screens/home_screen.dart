import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../app/routes.dart';
import '../../../core/models/transaction_model.dart';
import '../../../core/models/merchant_model.dart';
import '../../../core/models/user_model.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/transaction_receipt_sheet.dart';
import '../../agent/providers/agent_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../merchant/providers/merchant_provider.dart';
import '../../notifications/providers/notifications_provider.dart';
import '../../wallet/providers/wallet_provider.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final walletState = ref.watch(walletProvider);
    final user = authState.user;
    final role = user?.role ?? UserRole.client;
    final content = switch (role) {
      UserRole.client => _ClientHomeContent(
        user: user,
        state: walletState,
        kycSubmissionStatus: authState.kycSubmissionStatus,
      ),
      UserRole.agent => _AgentHomeContent(user: user, state: walletState),
      UserRole.merchant => _MerchantHomeContent(user: user, state: walletState),
      UserRole.support || UserRole.admin => _BackofficeHomeRedirect(user: user),
    };

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        color: AppColors.primary,
        backgroundColor: Colors.white,
        onRefresh: () async {
          await ref.read(walletProvider.notifier).loadWallet();
          if (role == UserRole.merchant) {
            await ref.read(merchantProvider.notifier).refresh();
          }
          if (role == UserRole.agent) {
            await ref.read(agentProvider.notifier).refresh();
          }
        },
        child: content,
      ),
    );
  }
}

class _BackofficeHomeRedirect extends StatelessWidget {
  final UserModel? user;

  const _BackofficeHomeRedirect({required this.user});

  @override
  Widget build(BuildContext context) {
    final route = defaultRouteForUser(user);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) {
        context.go(route);
      }
    });

    return const Center(
      child: CircularProgressIndicator(color: AppColors.primary),
    );
  }
}

class _ClientHomeContent extends StatelessWidget {
  final UserModel? user;
  final WalletState state;
  final String? kycSubmissionStatus;

  const _ClientHomeContent({
    required this.user,
    required this.state,
    required this.kycSubmissionStatus,
  });

  @override
  Widget build(BuildContext context) {
    final firstName = user?.firstName ?? 'Utilisateur';
    final quickActions = _clientActions(context, user);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        _ClientHeader(
          firstName: firstName,
          balanceVisible: state.isBalanceVisible,
          isLoading: state.isLoading,
          balance: state.wallet?.availableBalance ?? 0,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Row(
            children: [
              Expanded(
                child: _ClientTopButton(
                  icon: Icons.qr_code_2_rounded,
                  label: 'Recevoir',
                  onTap: () => _showMyQr(context, user),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ClientTopButton(
                  icon: Icons.qr_code_scanner_rounded,
                  label: 'Scanner',
                  onTap: () => context.push(AppRoutes.scanQr),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: quickActions
                .map((action) => _ClientActionCard(action: action))
                .toList(),
          ),
        ),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: _InlineMessageCard(
              icon: Icons.info_outline_rounded,
              color: AppColors.warning,
              title: 'Chargement incomplet',
              message: state.error!,
            ),
          ),
        if (kycSubmissionStatus == 'pending')
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: _InlineMessageCard(
              icon: Icons.verified_user_outlined,
              color: AppColors.warning,
              title: 'KYC en revue',
              message:
                  'Vos documents sont bien recus. Vous pouvez utiliser l application avec vos limites actuelles pendant la verification admin.',
            ),
          ),
        if (kycSubmissionStatus == 'approved')
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: const _InlineMessageCard(
              icon: Icons.task_alt_rounded,
              color: AppColors.success,
              title: 'KYC valide',
              message:
                  'Votre verification est approuvee. Vos limites disponibles suivent maintenant votre niveau KYC.',
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: _ReceiveCard(user: user),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
          child: _SectionHeader(
            title: 'Activite recente',
            actionLabel: 'Voir tout',
            onTap: () => context.go(AppRoutes.history),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: _TransactionSection(state: state),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          child: _InlineMessageCard(
            icon: Icons.support_agent_rounded,
            color: AppColors.primary,
            title: 'Besoin d aide ?',
            message:
                'Nous gardons ici le parcours client simple: envoyer, payer, retirer et recevoir.',
          ),
        ),
      ],
    );
  }
}

class _AgentHomeContent extends ConsumerWidget {
  final UserModel? user;
  final WalletState state;

  const _AgentHomeContent({required this.user, required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final agentState = ref.watch(agentProvider);
    final agent = agentState.agent;
    final summary = _AgentDailySummary.fromTransactions(
      state.todayTransactions,
      commissionRate: agent?.commissionRate ?? 0.5,
    );
    final shortcuts = _nonClientActions(context, user, UserRole.agent);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        _AgentHeader(
          user: user,
          balance: state.wallet?.availableBalance ?? 0,
          isLoading: state.isLoading || agentState.isLoading,
          shopName: agent?.shopName,
          agentStatus: agent?.status,
        ),

        // ── Erreur profil agent ─────────────────────────────────────────────
        if (agentState.error != null && agent == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: _InlineMessageCard(
              icon: Icons.warning_amber_rounded,
              color: AppColors.warning,
              title: 'Profil agent introuvable',
              message: agentState.error!,
            ),
          ),

        // ── Banners d'état ──────────────────────────────────────────────────
        if (agent?.isPending == true)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: _InlineMessageCard(
              icon: Icons.hourglass_top_rounded,
              color: AppColors.warning,
              title: 'Compte en attente de validation',
              message:
                  'Votre compte agent est en cours de verification par l administration. Les operations seront disponibles apres approbation.',
            ),
          ),

        if (agent?.isSuspended == true)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: _InlineMessageCard(
              icon: Icons.block_rounded,
              color: AppColors.error,
              title: 'Compte agent suspendu',
              message:
                  'Votre compte agent a ete suspendu. Contactez le support pour plus d informations.',
            ),
          ),

        if (agent != null &&
            agent.isApproved &&
            (agentState.kycStatus == null || agentState.kycStatus == 'rejected'))
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: _InlineMessageCard(
              icon: Icons.badge_outlined,
              color: AppColors.primary,
              title: agentState.kycStatus == 'rejected'
                  ? 'KYC rejeté — action requise'
                  : 'KYC non soumis',
              message: agentState.kycStatus == 'rejected'
                  ? 'Votre document KYC a ete rejete. Soumettez-en un nouveau pour continuer.'
                  : 'Soumettez vos documents KYC pour debloquer toutes les limites de transactions.',
              actionLabel: 'Soumettre KYC',
              onAction: () => context.push(AppRoutes.kyc),
            ),
          ),

        if (agent != null &&
            agent.isApproved &&
            agentState.kycStatus == 'pending')
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: const _InlineMessageCard(
              icon: Icons.hourglass_empty_rounded,
              color: AppColors.primary,
              title: 'KYC en cours de verification',
              message:
                  'Vos documents KYC sont en cours d examen. Vous serez notifie apres la decision.',
            ),
          ),

        // ── Métriques du jour ───────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Row(
            children: [
              Expanded(
                child: _AgentMetricCard(
                  title: 'Depots du jour',
                  amount: summary.cashInAmount,
                  count: summary.cashInCount,
                  icon: Icons.add_circle_outline_rounded,
                  color: AppColors.depositColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _AgentMetricCard(
                  title: 'Retraits du jour',
                  amount: summary.cashOutAmount,
                  count: summary.cashOutCount,
                  icon: Icons.qr_code_scanner_rounded,
                  color: AppColors.withdrawColor,
                ),
              ),
            ],
          ),
        ),
        // ── Commissions ─────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Row(
            children: [
              Expanded(
                child: _AgentMetricCard(
                  title: 'Commission du jour',
                  amount: summary.commissionToday,
                  count: summary.totalCount,
                  icon: Icons.trending_up_rounded,
                  color: AppColors.success,
                  countLabel: 'op.',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: () => context.push(AppRoutes.agentCommission),
                  child: _AgentMetricCard(
                    title: 'Commission cumulee',
                    amount: agent?.commissionBalance ?? 0,
                    icon: Icons.account_balance_wallet_outlined,
                    color: AppColors.primary,
                    showCount: false,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: _InlineMessageCard(
            icon: Icons.insights_rounded,
            color: AppColors.primary,
            title: 'Volume traite aujourd hui',
            message:
                '${CurrencyFormatter.format(summary.totalVolume)} sur ${summary.totalCount} operation${summary.totalCount > 1 ? 's' : ''} finalisee${summary.totalCount > 1 ? 's' : ''}.',
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: shortcuts
                .map((action) => _ClientActionCard(action: action))
                .toList(),
          ),
        ),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: _InlineMessageCard(
              icon: Icons.info_outline_rounded,
              color: AppColors.warning,
              title: 'Chargement incomplet',
              message: state.error!,
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: const _InlineMessageCard(
            icon: Icons.verified_user_outlined,
            color: AppColors.withdrawColor,
            title: 'Retrait QR',
            message:
                'Le client presente un QR temporaire, vous saisissez le montant, puis le client confirme sur son propre telephone.',
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
          child: _SectionHeader(
            title: 'Dernieres operations agent',
            actionLabel: 'Voir tout',
            onTap: () => context.go(AppRoutes.history),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: _TransactionSection(state: state),
        ),
      ],
    );
  }
}

class _MerchantHomeContent extends ConsumerWidget {
  final UserModel? user;
  final WalletState state;

  const _MerchantHomeContent({required this.user, required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final merchantState = ref.watch(merchantProvider);
    final merchant = merchantState.merchant;

    final summary = _MerchantDailySummary.fromTransactions(
      state.todayTransactions,
      commissionRate: merchant?.commissionRate ?? 0.5,
    );
    final recentPayments = state.recentTransactions
        .where(
          (tx) =>
              tx.type == TransactionType.merchantPayment &&
              tx.direction == TransactionDirection.received,
        )
        .toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        _MerchantHeader(
          user: user,
          merchant: merchant,
          collectedAmount: summary.collectedAmount,
          paymentCount: summary.paymentCount,
          isLoading: state.isLoading || merchantState.isLoading,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _ClientTopButton(
                      icon: Icons.qr_code_2_rounded,
                      label: 'Mon QR',
                      onTap: () => _showMerchantQr(context, merchant, user),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ClientTopButton(
                      icon: Icons.receipt_long_outlined,
                      label: 'Historique',
                      onTap: () => context.go(AppRoutes.history),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _ClientTopButton(
                icon: Icons.bar_chart_rounded,
                label: 'Mes ventes',
                onTap: () => context.push(AppRoutes.merchantSales),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Row(
            children: [
              Expanded(
                child: _MerchantMetricCard(
                  title: 'Paiements du jour',
                  value: summary.paymentCount.toString(),
                  hint:
                      '${summary.paymentCount} operation${summary.paymentCount > 1 ? 's' : ''} confirmee${summary.paymentCount > 1 ? 's' : ''}',
                  icon: Icons.receipt_long_outlined,
                  color: AppColors.warning,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MerchantMetricCard(
                  title: 'Commission du jour',
                  value: CurrencyFormatter.format(summary.commissionEarned),
                  hint: merchant != null
                      ? 'Taux ${merchant.commissionRate.toStringAsFixed(1)}%'
                      : 'Commission sur paiements',
                  icon: Icons.trending_up_rounded,
                  color: AppColors.success,
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Row(
            children: [
              Expanded(
                child: _MerchantMetricCard(
                  title: 'Ticket moyen',
                  value: CurrencyFormatter.format(summary.averageTicket),
                  hint: summary.paymentCount > 0
                      ? 'Moyenne par paiement'
                      : 'Aucun paiement aujourd hui',
                  icon: Icons.show_chart_rounded,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MerchantMetricCard(
                  title: 'Encaisse',
                  value: CurrencyFormatter.format(summary.collectedAmount),
                  hint: 'Total recu aujourd hui',
                  icon: Icons.payments_outlined,
                  color: AppColors.paymentColor,
                ),
              ),
            ],
          ),
        ),
        if (state.error != null || merchantState.error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: _InlineMessageCard(
              icon: Icons.info_outline_rounded,
              color: AppColors.warning,
              title: 'Chargement incomplet',
              message: state.error ?? merchantState.error!,
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: _MerchantQrCard(merchant: merchant, user: user),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
          child: _SectionHeader(
            title: 'Paiements recents',
            actionLabel: 'Voir tout',
            onTap: () => context.go(AppRoutes.history),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: _TransactionSection(
            state: state,
            transactions: recentPayments,
            emptyTitle: 'Aucun paiement',
            emptyMessage: 'Vos prochains paiements encaisses apparaitront ici.',
          ),
        ),
      ],
    );
  }
}

class _ClientHeader extends ConsumerWidget {
  final String firstName;
  final bool balanceVisible;
  final bool isLoading;
  final double balance;

  const _ClientHeader({
    required this.firstName,
    required this.balanceVisible,
    required this.isLoading,
    required this.balance,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unreadCount = ref.watch(
      notificationsProvider.select((s) => s.unreadCount),
    );
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.of(context).padding.top + 20,
        20,
        28,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.walletGradientStart, AppColors.walletGradientEnd],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: Colors.white24,
                child: Text(
                  firstName.isNotEmpty ? firstName[0].toUpperCase() : 'U',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bonjour, $firstName',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Text(
                      'Votre argent en un coup d oeil',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => context.push(AppRoutes.notifications),
                icon: Badge(
                  isLabelVisible: unreadCount > 0,
                  label: unreadCount > 9
                      ? const Text('9+')
                      : Text('$unreadCount'),
                  child: const Icon(
                    Icons.notifications_outlined,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 18,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Solde principal',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => ref
                          .read(walletProvider.notifier)
                          .toggleBalanceVisibility(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              balanceVisible
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              color: AppColors.primary,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              balanceVisible ? 'Masquer' : 'Afficher',
                              style: const TextStyle(
                                color: AppColors.primary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  isLoading
                      ? 'Chargement...'
                      : balanceVisible
                      ? CurrencyFormatter.format(balance)
                      : '........',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                const _HeaderContextRow(
                  icon: Icons.flash_on_rounded,
                  label: 'Client',
                  caption: 'Envoyer, payer, retirer et recevoir rapidement.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AgentHeader extends StatelessWidget {
  final UserModel? user;
  final double balance;
  final bool isLoading;
  final String? shopName;
  final String? agentStatus;

  const _AgentHeader({
    required this.user,
    required this.balance,
    required this.isLoading,
    this.shopName,
    this.agentStatus,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.of(context).padding.top + 20,
        20,
        28,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.walletGradientStart, AppColors.walletGradientEnd],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: Colors.white24,
                child: Text(
                  (user?.firstName.isNotEmpty == true)
                      ? user!.firstName[0].toUpperCase()
                      : 'A',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user?.fullName ?? 'Agent',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (shopName != null)
                      Text(
                        shopName!,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      )
                    else
                      const Text(
                        'Votre caisse et vos operations du jour',
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                  ],
                ),
              ),
              _AgentStatusPill(status: agentStatus),
            ],
          ),
          const SizedBox(height: 22),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 18,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Fonds disponibles',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  isLoading
                      ? 'Chargement...'
                      : CurrencyFormatter.format(balance),
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                const _HeaderContextRow(
                  icon: Icons.payments_outlined,
                  label: 'Caisse active',
                  caption: 'Depot cash et retrait QR au meme endroit.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AgentStatusPill extends StatelessWidget {
  final String? status;
  const _AgentStatusPill({required this.status});

  @override
  Widget build(BuildContext context) {
    final Color bgColor;
    final String label;
    final IconData icon;

    switch (status) {
      case 'approved':
        bgColor = AppColors.success;
        label = 'Approuve';
        icon = Icons.verified_rounded;
        break;
      case 'suspended':
        bgColor = AppColors.error;
        label = 'Suspendu';
        icon = Icons.block_rounded;
        break;
      case 'pending':
      default:
        bgColor = AppColors.warning;
        label = status == null ? 'Agent' : 'En attente';
        icon = status == null
            ? Icons.support_agent_rounded
            : Icons.hourglass_top_rounded;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: bgColor.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 14),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _MerchantHeader extends StatelessWidget {
  final UserModel? user;
  final MerchantModel? merchant;
  final double collectedAmount;
  final int paymentCount;
  final bool isLoading;

  const _MerchantHeader({
    required this.user,
    required this.merchant,
    required this.collectedAmount,
    required this.paymentCount,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    final businessName = merchant?.businessName ?? user?.fullName ?? 'Marchand';
    final category = merchant?.category;
    final initials = businessName.isNotEmpty
        ? businessName[0].toUpperCase()
        : 'M';

    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.of(context).padding.top + 20,
        20,
        28,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.walletGradientStart, AppColors.walletGradientEnd],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: Colors.white24,
                child: Text(
                  initials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      businessName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (category != null && category.isNotEmpty)
                      Text(
                        category,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      )
                    else
                      Text(
                        user?.fullName ?? 'Marchand',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white24),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.storefront_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                    SizedBox(width: 6),
                    Text(
                      'Marchand',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 18,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Montant encaisse aujourd hui',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  isLoading
                      ? 'Chargement...'
                      : CurrencyFormatter.format(collectedAmount),
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$paymentCount paiement${paymentCount > 1 ? 's' : ''} confirme${paymentCount > 1 ? 's' : ''}',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                _HeaderContextRow(
                  icon: _merchantQrStatusIcon(merchant),
                  label: _merchantQrStatusLabel(merchant),
                  caption: _merchantQrStatusCaption(merchant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ClientTopButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ClientTopButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.divider),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: AppColors.primary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.textHint,
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderContextRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String caption;

  const _HeaderContextRow({
    required this.icon,
    required this.label,
    required this.caption,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: AppColors.primary),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            caption,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

class _AgentMetricCard extends StatelessWidget {
  final String title;
  final double amount;
  final int count;
  final IconData icon;
  final Color color;
  final bool showCount;
  final String countLabel;

  const _AgentMetricCard({
    required this.title,
    required this.amount,
    required this.icon,
    required this.color,
    this.count = 0,
    this.showCount = true,
    this.countLabel = 'operation',
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            CurrencyFormatter.format(amount),
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (showCount) ...[
            const SizedBox(height: 6),
            Text(
              '$count $countLabel${count > 1 ? 's' : ''}',
              style: const TextStyle(
                color: AppColors.textHint,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MerchantMetricCard extends StatelessWidget {
  final String title;
  final String value;
  final String hint;
  final IconData icon;
  final Color color;

  const _MerchantMetricCard({
    required this.title,
    required this.value,
    required this.hint,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            hint,
            style: const TextStyle(
              color: AppColors.textHint,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ClientActionCard extends StatelessWidget {
  final _HomeAction action;

  const _ClientActionCard({required this.action});

  @override
  Widget build(BuildContext context) {
    final width = (MediaQuery.of(context).size.width - 52) / 2;

    return InkWell(
      onTap: action.onTap,
      borderRadius: BorderRadius.circular(22),
      child: Ink(
        width: width,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: action.color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(action.icon, color: action.color, size: 22),
            ),
            const SizedBox(height: 14),
            Text(
              action.label,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              action.description,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: action.color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Ouvrir',
                    style: TextStyle(
                      color: action.color,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Spacer(),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 18,
                  color: action.color,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiveCard extends StatelessWidget {
  final UserModel? user;

  const _ReceiveCard({required this.user});

  @override
  Widget build(BuildContext context) {
    final phone = user?.phone ?? '';
    final hasPhone = phone.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Recevoir de l argent',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Partagez votre numero ou votre QR pour recevoir un transfert rapidement.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.phone_iphone_rounded,
                  size: 18,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    hasPhone ? phone : 'Numero indisponible',
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: hasPhone
                      ? () {
                          Clipboard.setData(ClipboardData(text: phone));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Numero copie'),
                              behavior: SnackBarBehavior.floating,
                              duration: Duration(seconds: 1),
                            ),
                          );
                        }
                      : null,
                  child: Icon(
                    Icons.copy_rounded,
                    size: 18,
                    color: hasPhone ? AppColors.primary : AppColors.textHint,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _ReceiveActionButton(
                  icon: Icons.qr_code_2_rounded,
                  label: 'Afficher mon QR',
                  onTap: hasPhone ? () => _showMyQr(context, user) : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ReceiveActionButton(
                  icon: Icons.copy_all_rounded,
                  label: 'Copier mon numero',
                  onTap: hasPhone
                      ? () {
                          Clipboard.setData(ClipboardData(text: phone));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Numero copie'),
                              behavior: SnackBarBehavior.floating,
                              duration: Duration(seconds: 1),
                            ),
                          );
                        }
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MerchantQrCard extends StatelessWidget {
  final MerchantModel? merchant;
  final UserModel? user;

  const _MerchantQrCard({required this.merchant, required this.user});

  @override
  Widget build(BuildContext context) {
    final merchantCode = merchant?.displayCode ?? '';
    final merchantQrPayload = merchant?.qrPayload ?? '';
    final isMerchantReady = _isMerchantReady(merchant);
    final hasMerchantCode =
        merchantCode.isNotEmpty &&
        merchantQrPayload.isNotEmpty &&
        isMerchantReady;
    final merchantName = merchant?.businessName.trim().isNotEmpty == true
        ? merchant!.businessName.trim()
        : (user?.fullName.trim().isNotEmpty == true
              ? user!.fullName.trim()
              : 'Marchand');
    final statusText = merchant == null
        ? 'QR marchand indisponible'
        : !isMerchantReady
        ? _merchantQrStatusLabel(merchant)
        : merchantCode;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Encaisser avec votre QR',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Le client scanne ce QR, saisit le montant et confirme le paiement sur son telephone.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.storefront_rounded,
                  size: 18,
                  color: AppColors.warning,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        merchantName,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasMerchantCode ? 'Code $statusText' : statusText,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: hasMerchantCode
                      ? () {
                          Clipboard.setData(ClipboardData(text: merchantCode));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Identifiant marchand copie'),
                              behavior: SnackBarBehavior.floating,
                              duration: Duration(seconds: 1),
                            ),
                          );
                        }
                      : null,
                  child: Icon(
                    Icons.copy_rounded,
                    size: 18,
                    color: hasMerchantCode
                        ? AppColors.primary
                        : AppColors.textHint,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _ReceiveActionButton(
                  icon: Icons.qr_code_2_rounded,
                  label: 'Afficher mon QR',
                  onTap: hasMerchantCode
                      ? () => _showMerchantQr(context, merchant, user)
                      : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ReceiveActionButton(
                  icon: Icons.copy_all_rounded,
                  label: 'Copier l identifiant',
                  onTap: hasMerchantCode
                      ? () {
                          Clipboard.setData(ClipboardData(text: merchantCode));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Identifiant marchand copie'),
                              behavior: SnackBarBehavior.floating,
                              duration: Duration(seconds: 1),
                            ),
                          );
                        }
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReceiveActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _ReceiveActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.divider),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: onTap != null ? AppColors.primary : AppColors.textHint,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: onTap != null
                      ? AppColors.textPrimary
                      : AppColors.textHint,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String actionLabel;
  final VoidCallback onTap;

  const _SectionHeader({
    required this.title,
    required this.actionLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        GestureDetector(
          onTap: onTap,
          child: Text(
            actionLabel,
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _TransactionSection extends StatelessWidget {
  final WalletState state;
  final List<TransactionModel>? transactions;
  final String emptyTitle;
  final String emptyMessage;

  const _TransactionSection({
    required this.state,
    this.transactions,
    this.emptyTitle = 'Aucune transaction',
    this.emptyMessage = 'Vos prochaines operations apparaitront ici.',
  });

  @override
  Widget build(BuildContext context) {
    final items = transactions ?? state.recentTransactions;

    if (state.isLoading) {
      return Column(
        children: List.generate(
          3,
          (_) => Container(
            height: 74,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: AppColors.shimmerBase,
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        ),
      );
    }

    if (items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.divider),
        ),
        child: Column(
          children: [
            const Icon(
              Icons.receipt_long_outlined,
              size: 34,
              color: AppColors.textHint,
            ),
            const SizedBox(height: 10),
            Text(
              emptyTitle,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              emptyMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: items
          .map(
            (tx) => _TransactionItem(
              tx: tx,
              onTap: () => showTransactionReceiptSheet(context, tx),
            ),
          )
          .toList(),
    );
  }
}

class _TransactionItem extends StatelessWidget {
  final TransactionModel tx;
  final VoidCallback onTap;

  const _TransactionItem({required this.tx, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isReceived = tx.direction == TransactionDirection.received;
    final icon = _getTransactionIcon(tx.type);
    final color = _getTransactionColor(tx.type);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.divider),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _getTransactionTitle(tx),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            _getTransactionSubtitle(tx),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _TransactionStatusDot(status: tx.status),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${isReceived ? '+' : '-'}${CurrencyFormatter.format(tx.amount)}',
                    style: TextStyle(
                      color: isReceived
                          ? AppColors.success
                          : AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        DateFormatter.formatRelative(tx.createdAt),
                        style: const TextStyle(
                          color: AppColors.textHint,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: AppColors.textHint,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineMessageCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _InlineMessageCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: onAction,
                    child: Text(
                      actionLabel!,
                      style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MyQrSheet extends StatelessWidget {
  final _QrSheetData data;

  const _MyQrSheet({required this.data});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.all(32),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: data.accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  data.badgeLabel,
                  style: TextStyle(
                    color: data.accentColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                data.title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                data.subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 28),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: data.accentColor.withValues(alpha: 0.25),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: data.accentColor.withValues(alpha: 0.10),
                      blurRadius: 24,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: QrImageView(
                  data: data.qrData,
                  version: QrVersions.auto,
                  size: 220,
                  eyeStyle: QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: data.accentColor,
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: data.accentColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      data.valueLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(data.valueIcon, size: 16, color: data.accentColor),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            data.valueText,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () {
                            Clipboard.setData(
                              ClipboardData(text: data.copyValue),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Valeur copiee'),
                                behavior: SnackBarBehavior.floating,
                                duration: Duration(seconds: 1),
                              ),
                            );
                          },
                          child: Icon(
                            Icons.copy_rounded,
                            size: 16,
                            color: data.accentColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: 'Copier',
                      icon: Icons.copy_rounded,
                      isOutlined: true,
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: data.copyValue));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Valeur copiee'),
                            behavior: SnackBarBehavior.floating,
                            duration: Duration(seconds: 1),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppButton(
                      label: 'Fermer',
                      color: data.accentColor,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _TransactionStatusDot extends StatelessWidget {
  final TransactionStatus status;

  const _TransactionStatusDot({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      TransactionStatus.success => AppColors.success,
      TransactionStatus.pending => AppColors.warning,
      TransactionStatus.failed => AppColors.error,
      TransactionStatus.cancelled => AppColors.textHint,
    };

    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

List<_HomeAction> _clientActions(BuildContext context, UserModel? user) {
  return [
    _HomeAction(
      icon: Icons.send_rounded,
      label: 'Envoyer',
      description: 'Transferer a un proche en quelques secondes.',
      color: AppColors.primary,
      onTap: () => context.push(AppRoutes.transfer),
    ),
    _HomeAction(
      icon: Icons.storefront_rounded,
      label: 'Payer',
      description: 'Scanner un QR pour payer un marchand.',
      color: AppColors.warning,
      onTap: () => context.push(AppRoutes.scanQr),
    ),
    _HomeAction(
      icon: Icons.public_rounded,
      label: 'International',
      description: 'Envoyer vers le Congo (mobile money).',
      color: AppColors.primary,
      onTap: () => context.push(AppRoutes.remittance),
    ),
    _HomeAction(
      icon: Icons.arrow_circle_down_rounded,
      label: 'Retirer',
      description: 'Faire un retrait chez un agent.',
      color: AppColors.withdrawColor,
      onTap: () => context.push(AppRoutes.cashOut),
    ),
    _HomeAction(
      icon: Icons.qr_code_rounded,
      label: 'Mon QR',
      description: 'Afficher votre code pour recevoir.',
      color: AppColors.success,
      onTap: () => _showMyQr(context, user),
    ),
  ];
}

List<_HomeAction> _nonClientActions(
  BuildContext context,
  UserModel? user,
  UserRole role,
) {
  switch (role) {
    case UserRole.agent:
      return [
        _HomeAction(
          icon: Icons.add_circle_outline_rounded,
          label: 'Depot client',
          description: 'Crediter rapidement un client.',
          color: AppColors.success,
          onTap: () => context.push(AppRoutes.cashIn),
        ),
        _HomeAction(
          icon: Icons.qr_code_scanner_rounded,
          label: 'Retrait QR',
          description: 'Scanner le QR client pour un retrait.',
          color: AppColors.withdrawColor,
          onTap: () => context.push(AppRoutes.agentCashOutScan),
        ),
        _HomeAction(
          icon: Icons.public_rounded,
          label: 'International',
          description: 'Envoyer vers le Congo (mobile money).',
          color: AppColors.primary,
          onTap: () => context.push(AppRoutes.remittance),
        ),
        _HomeAction(
          icon: Icons.receipt_long_outlined,
          label: 'Historique',
          description: 'Consulter les dernieres operations.',
          color: AppColors.primary,
          onTap: () => context.go(AppRoutes.history),
        ),
      ];
    case UserRole.merchant:
      return [
        _HomeAction(
          icon: Icons.qr_code_rounded,
          label: 'Mon QR',
          description: 'Afficher le QR a presenter au client.',
          color: AppColors.warning,
          onTap: () => _showMyQr(context, user),
        ),
        _HomeAction(
          icon: Icons.public_rounded,
          label: 'International',
          description: 'Envoyer vers le Congo (mobile money).',
          color: AppColors.primary,
          onTap: () => context.push(AppRoutes.remittance),
        ),
        _HomeAction(
          icon: Icons.receipt_long_outlined,
          label: 'Historique',
          description: 'Suivre les paiements recus.',
          color: AppColors.primary,
          onTap: () => context.go(AppRoutes.history),
        ),
      ];
    case UserRole.support:
    case UserRole.admin:
      return const [];
    case UserRole.client:
      return const [];
  }
}

void _showMyQr(BuildContext context, UserModel? user) {
  final qrData = _qrSheetDataForUser(user);
  if (qrData == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Informations QR indisponibles'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return;
  }

  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => _MyQrSheet(data: qrData),
  );
}

void _showMerchantQr(
  BuildContext context,
  MerchantModel? merchant,
  UserModel? user,
) {
  final qrCode = merchant?.qrPayload.trim();
  final displayCode = merchant?.displayCode.trim() ?? '';
  if (merchant == null || !_isMerchantReady(merchant)) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_merchantUnavailableMessage(merchant)),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return;
  }
  if (qrCode == null || qrCode.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('QR marchand indisponible'),
        behavior: SnackBarBehavior.floating,
      ),
    );
    return;
  }
  final businessName = merchant.businessName.trim().isNotEmpty
      ? merchant.businessName.trim()
      : (user?.fullName ?? 'Marchand');
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => _MyQrSheet(
      data: _QrSheetData(
        title: 'Mon QR marchand',
        subtitle: 'Faites scanner ce code pour encaisser un paiement.',
        qrData: qrCode,
        valueLabel: businessName,
        valueText: displayCode.isNotEmpty ? displayCode : qrCode,
        valueIcon: Icons.storefront_rounded,
        copyValue: displayCode.isNotEmpty ? displayCode : qrCode,
        badgeLabel: 'Paiement marchand',
        accentColor: AppColors.warning,
      ),
    ),
  );
}

_QrSheetData? _qrSheetDataForUser(UserModel? user) {
  if (user == null) return null;

  switch (user.role) {
    case UserRole.merchant:
      return null;
    case UserRole.client:
      if (user.phone.isEmpty) return null;
      return _QrSheetData(
        title: 'Mon QR code',
        subtitle:
            'Faites scanner ce code pour recevoir un transfert ou vous identifier chez un agent.',
        qrData: user.phone,
        valueLabel: 'Numero associe',
        valueText: user.phone,
        valueIcon: Icons.phone_outlined,
        copyValue: user.phone,
        badgeLabel: 'Reception',
        accentColor: AppColors.primary,
      );
    case UserRole.agent:
    case UserRole.support:
    case UserRole.admin:
      if (user.phone.isEmpty) return null;
      return _QrSheetData(
        title: 'Mon QR code',
        subtitle: 'Faites scanner ce code pour recevoir un transfert.',
        qrData: user.phone,
        valueLabel: 'Numero associe',
        valueText: user.phone,
        valueIcon: Icons.phone_outlined,
        copyValue: user.phone,
        badgeLabel: 'Reception',
        accentColor: AppColors.primary,
      );
  }
}

IconData _getTransactionIcon(TransactionType type) {
  switch (type) {
    case TransactionType.transfer:
      return Icons.swap_horiz_rounded;
    case TransactionType.deposit:
      return Icons.add_circle_outline_rounded;
    case TransactionType.withdrawal:
      return Icons.arrow_circle_down_rounded;
    case TransactionType.merchantPayment:
      return Icons.storefront_outlined;
    case TransactionType.reversal:
      return Icons.undo_rounded;
    default:
      return Icons.receipt_outlined;
  }
}

Color _getTransactionColor(TransactionType type) {
  switch (type) {
    case TransactionType.transfer:
      return AppColors.primary;
    case TransactionType.deposit:
      return AppColors.success;
    case TransactionType.withdrawal:
      return AppColors.withdrawColor;
    case TransactionType.merchantPayment:
      return AppColors.warning;
    case TransactionType.reversal:
      return AppColors.primary;
    default:
      return AppColors.textSecondary;
  }
}

String _getTransactionTitle(TransactionModel tx) {
  switch (tx.type) {
    case TransactionType.transfer:
      return tx.direction == TransactionDirection.sent
          ? (tx.receiverName ?? tx.receiverPhone ?? 'Transfert')
          : (tx.senderName ?? tx.senderPhone ?? 'Transfert recu');
    case TransactionType.deposit:
      return tx.direction == TransactionDirection.sent
          ? (tx.receiverName ?? tx.receiverPhone ?? 'Depot client')
          : (tx.agentName ?? tx.senderName ?? tx.senderPhone ?? 'Depot agent');
    case TransactionType.withdrawal:
      return tx.direction == TransactionDirection.sent
          ? (tx.agentName ??
                tx.receiverName ??
                tx.receiverPhone ??
                'Retrait agent')
          : (tx.senderName ?? tx.senderPhone ?? 'Retrait client');
    case TransactionType.merchantPayment:
      return tx.direction == TransactionDirection.sent
          ? (tx.merchantName ??
                tx.receiverName ??
                tx.receiverPhone ??
                'Paiement marchand')
          : (tx.senderName ?? tx.senderPhone ?? 'Paiement client');
    case TransactionType.reversal:
      return tx.direction == TransactionDirection.sent
          ? (tx.receiverName ?? tx.receiverPhone ?? 'Reversal emis')
          : (tx.senderName ?? tx.senderPhone ?? 'Reversal recu');
    default:
      return 'Transaction';
  }
}

String _getTransactionSubtitle(TransactionModel tx) {
  switch (tx.type) {
    case TransactionType.transfer:
      return tx.direction == TransactionDirection.sent
          ? 'Transfert envoye'
          : 'Transfert recu';
    case TransactionType.deposit:
      return tx.direction == TransactionDirection.sent
          ? 'Depot client'
          : 'Depot especes';
    case TransactionType.withdrawal:
      return tx.direction == TransactionDirection.sent
          ? 'Retrait especes'
          : 'Retrait client';
    case TransactionType.merchantPayment:
      return tx.direction == TransactionDirection.sent
          ? 'Paiement QR'
          : 'Paiement recu';
    case TransactionType.reversal:
      return 'Correction backoffice';
    default:
      return 'Transaction';
  }
}

class _HomeAction {
  final IconData icon;
  final String label;
  final String description;
  final Color color;
  final VoidCallback onTap;

  const _HomeAction({
    required this.icon,
    required this.label,
    required this.description,
    required this.color,
    required this.onTap,
  });
}

class _QrSheetData {
  final String title;
  final String subtitle;
  final String qrData;
  final String valueLabel;
  final String valueText;
  final IconData valueIcon;
  final String copyValue;
  final String badgeLabel;
  final Color accentColor;

  const _QrSheetData({
    required this.title,
    required this.subtitle,
    required this.qrData,
    required this.valueLabel,
    required this.valueText,
    required this.valueIcon,
    required this.copyValue,
    required this.badgeLabel,
    required this.accentColor,
  });
}

class _AgentDailySummary {
  final double cashInAmount;
  final int cashInCount;
  final double cashOutAmount;
  final int cashOutCount;
  final double commissionToday;

  const _AgentDailySummary({
    required this.cashInAmount,
    required this.cashInCount,
    required this.cashOutAmount,
    required this.cashOutCount,
    required this.commissionToday,
  });

  double get totalVolume => cashInAmount + cashOutAmount;
  int get totalCount => cashInCount + cashOutCount;

  factory _AgentDailySummary.fromTransactions(
    List<TransactionModel> transactions, {
    double commissionRate = 0.5,
  }) {
    double cashInAmount = 0;
    int cashInCount = 0;
    double cashOutAmount = 0;
    int cashOutCount = 0;

    for (final tx in transactions) {
      if (tx.status != TransactionStatus.success) continue;

      if (tx.type == TransactionType.deposit &&
          tx.direction == TransactionDirection.sent) {
        cashInAmount += tx.amount;
        cashInCount++;
      }

      if (tx.type == TransactionType.withdrawal &&
          tx.direction == TransactionDirection.received) {
        cashOutAmount += tx.amount;
        cashOutCount++;
      }
    }

    final commissionToday =
        (cashInAmount + cashOutAmount) * commissionRate / 100;

    return _AgentDailySummary(
      cashInAmount:     cashInAmount,
      cashInCount:      cashInCount,
      cashOutAmount:    cashOutAmount,
      cashOutCount:     cashOutCount,
      commissionToday:  commissionToday,
    );
  }
}

class _MerchantDailySummary {
  final double collectedAmount;
  final int paymentCount;
  final double commissionEarned;

  const _MerchantDailySummary({
    required this.collectedAmount,
    required this.paymentCount,
    required this.commissionEarned,
  });

  double get averageTicket =>
      paymentCount == 0 ? 0 : collectedAmount / paymentCount;

  factory _MerchantDailySummary.fromTransactions(
    List<TransactionModel> transactions, {
    double commissionRate = 0.5,
  }) {
    double collectedAmount = 0;
    int paymentCount = 0;

    for (final tx in transactions) {
      if (tx.status != TransactionStatus.success) continue;

      if (tx.type == TransactionType.merchantPayment &&
          tx.direction == TransactionDirection.received) {
        collectedAmount += tx.amount;
        paymentCount++;
      }
    }

    return _MerchantDailySummary(
      collectedAmount: collectedAmount,
      paymentCount: paymentCount,
      commissionEarned: collectedAmount * commissionRate / 100,
    );
  }
}

bool _isMerchantReady(MerchantModel? merchant) {
  return merchant != null && merchant.status == 'approved' && merchant.isActive;
}

String _merchantQrStatusLabel(MerchantModel? merchant) {
  if (merchant == null) return 'QR indisponible';
  switch (merchant.status) {
    case 'pending':
      return 'Validation en attente';
    case 'rejected':
      return 'Fiche rejetée';
    case 'suspended':
      return 'Fiche suspendue';
    case 'approved':
      return merchant.isActive ? 'QR actif' : 'QR inactif';
    default:
      return merchant.isActive ? 'QR actif' : 'QR inactif';
  }
}

String _merchantQrStatusCaption(MerchantModel? merchant) {
  if (merchant == null) {
    return 'Complétez votre fiche marchand pour générer votre QR.';
  }
  switch (merchant.status) {
    case 'pending':
      return 'Un administrateur doit approuver votre fiche avant l encaissement.';
    case 'rejected':
      return 'Votre fiche marchand a été rejetée. Vérifiez vos informations avec le support.';
    case 'suspended':
      return 'Votre fiche marchand est suspendue. Contactez l administration.';
    case 'approved':
      return merchant.isActive
          ? 'Encaissez les paiements clients depuis votre QR.'
          : 'Réactivez la fiche marchand pour encaisser.';
    default:
      return 'Encaissez les paiements clients depuis votre QR.';
  }
}

IconData _merchantQrStatusIcon(MerchantModel? merchant) {
  if (merchant == null) return Icons.pause_circle_outline_rounded;
  switch (merchant.status) {
    case 'pending':
      return Icons.pending_outlined;
    case 'rejected':
      return Icons.cancel_outlined;
    case 'suspended':
      return Icons.pause_circle_outline_rounded;
    case 'approved':
      return merchant.isActive
          ? Icons.qr_code_2_rounded
          : Icons.pause_circle_outline_rounded;
    default:
      return merchant.isActive
          ? Icons.qr_code_2_rounded
          : Icons.pause_circle_outline_rounded;
  }
}

String _merchantUnavailableMessage(MerchantModel? merchant) {
  if (merchant == null) {
    return 'Le QR marchand n est pas disponible pour ce compte';
  }
  switch (merchant.status) {
    case 'pending':
      return 'Votre fiche marchand est en attente de validation admin';
    case 'rejected':
      return 'Votre fiche marchand a été rejetée';
    case 'suspended':
      return 'Votre fiche marchand est suspendue';
    case 'approved':
      return merchant.isActive
          ? 'Le QR marchand n est pas disponible pour ce compte'
          : 'Votre fiche marchand est inactive';
    default:
      return 'Le QR marchand n est pas disponible pour ce compte';
  }
}
