import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../app/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/backoffice_provider.dart';
import 'backoffice_shell.dart';

class BoDashboardScreen extends ConsumerWidget {
  const BoDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(dashboardProvider);

    return RefreshIndicator(
      onRefresh: () => ref.read(dashboardProvider.notifier).load(),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (state.isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(60),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (state.error != null)
              _ErrorCard(
                message: state.error!,
                onRetry: () => ref.read(dashboardProvider.notifier).load(),
              )
            else if (state.stats != null) ...[
              _AlertSection(stats: state.stats!, context: context),
              _HeroSection(stats: state.stats!, context: context),
              const SizedBox(height: 20),
              _KpiSection(stats: state.stats!, context: context),
              const SizedBox(height: 20),
              _HealthSection(stats: state.stats!),
              const SizedBox(height: 20),
              _TodaySection(stats: state.stats!),
              const SizedBox(height: 20),
              _RevenueSection(stats: state.stats!),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Hero Section ────────────────────────────────────────────────────────────

class _HeroSection extends StatelessWidget {
  final DashboardStats stats;
  final BuildContext context;

  const _HeroSection({required this.stats, required this.context});

  @override
  Widget build(BuildContext outerContext) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.walletGradientStart, AppColors.walletGradientEnd],
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pilotage du jour',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${stats.todayTxCount} mouvements suivis, ${_fmt(stats.todayVolume)} de volume et ${_fmt(stats.todayFees)} de frais collectés.',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'Taux d’échec',
                      style: TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_failureRate(stats).toStringAsFixed(1)} %',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _QuickActionButton(
                icon: Icons.people_outline_rounded,
                label: 'Utilisateurs',
                onTap: () => outerContext.go(AppRoutes.backofficeUsers),
              ),
              _QuickActionButton(
                icon: Icons.receipt_long_outlined,
                label: 'Transactions',
                onTap: () => outerContext.go(AppRoutes.backofficeTransactions),
              ),
              _QuickActionButton(
                icon: Icons.store_mall_directory_outlined,
                label: 'Agents',
                onTap: () => outerContext.go(AppRoutes.backofficeAgents),
              ),
              _QuickActionButton(
                icon: Icons.storefront_outlined,
                label: 'Marchands',
                onTap: () => outerContext.go(AppRoutes.backofficeMerchants),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: Colors.white),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Alerts ───────────────────────────────────────────────────────────────────

class _AlertSection extends StatelessWidget {
  final DashboardStats stats;
  final BuildContext context;

  const _AlertSection({required this.stats, required this.context});

  @override
  Widget build(BuildContext outerContext) {
    final alerts = <Widget>[];

    if (stats.pendingAgents > 0) {
      alerts.add(
        _AlertBanner(
          icon: Icons.store_mall_directory_rounded,
          color: AppColors.agentColor,
          label:
              '${stats.pendingAgents} agent${stats.pendingAgents > 1 ? 's' : ''} en attente de validation',
          actionLabel: 'Valider',
          onTap: () => outerContext.go(AppRoutes.backofficeAgents),
        ),
      );
    }

    if (stats.pendingMerchants > 0) {
      alerts.add(
        _AlertBanner(
          icon: Icons.storefront_rounded,
          color: AppColors.paymentColor,
          label:
              '${stats.pendingMerchants} marchand${stats.pendingMerchants > 1 ? 's' : ''} en attente de validation',
          actionLabel: 'Gérer',
          onTap: () => outerContext.go(AppRoutes.backofficeMerchants),
        ),
      );
    }

    if (stats.todayFailed > 0) {
      alerts.add(
        _AlertBanner(
          icon: Icons.warning_amber_rounded,
          color: AppColors.error,
          label:
              '${stats.todayFailed} transaction${stats.todayFailed > 1 ? 's' : ''} en échec aujourd\'hui',
          actionLabel: 'Voir',
          onTap: () => outerContext.go(AppRoutes.backofficeTransactions),
        ),
      );
    }

    if (alerts.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        for (int i = 0; i < alerts.length; i++) ...[
          alerts[i],
          if (i < alerts.length - 1) const SizedBox(height: 10),
        ],
        const SizedBox(height: 20),
      ],
    );
  }
}

class _AlertBanner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String actionLabel;
  final VoidCallback onTap;

  const _AlertBanner({
    required this.icon,
    required this.color,
    required this.label,
    required this.actionLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 12),
          GestureDetector(
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                actionLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Health Section ──────────────────────────────────────────────────────────

class _HealthSection extends StatelessWidget {
  final DashboardStats stats;

  const _HealthSection({required this.stats});

  @override
  Widget build(BuildContext context) {
    final clientRate = _safePercent(stats.activeUsers, stats.totalUsers);
    final agentRate = _safePercent(stats.activeAgents, stats.totalAgents);
    final merchantRate = _safePercent(
      stats.activeMerchants,
      stats.totalMerchants,
    );
    final failureRate = _failureRate(stats);

    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Santé opérationnelle',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Vue rapide de l’activation du réseau et de la qualité d’exécution du jour.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _HealthCard(
                label: 'Clients actifs',
                value: '${clientRate.toStringAsFixed(0)} %',
                helper: '${stats.activeUsers}/${stats.totalUsers}',
                color: AppColors.primary,
                icon: Icons.people_alt_rounded,
              ),
              _HealthCard(
                label: 'Agents actifs',
                value: '${agentRate.toStringAsFixed(0)} %',
                helper: '${stats.activeAgents}/${stats.totalAgents}',
                color: AppColors.agentColor,
                icon: Icons.store_mall_directory_rounded,
              ),
              _HealthCard(
                label: 'Marchands actifs',
                value: '${merchantRate.toStringAsFixed(0)} %',
                helper: '${stats.activeMerchants}/${stats.totalMerchants}',
                color: AppColors.paymentColor,
                icon: Icons.storefront_rounded,
              ),
              _HealthCard(
                label: 'Échecs du jour',
                value: '${failureRate.toStringAsFixed(1)} %',
                helper: '${stats.todayFailed}/${stats.todayTxCount}',
                color: failureRate >= 5 ? AppColors.error : AppColors.success,
                icon: Icons.health_and_safety_outlined,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HealthCard extends StatelessWidget {
  final String label;
  final String value;
  final String helper;
  final Color color;
  final IconData icon;

  const _HealthCard({
    required this.label,
    required this.value,
    required this.helper,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 210,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            helper,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── KPI Grid ─────────────────────────────────────────────────────────────────

class _KpiSection extends StatelessWidget {
  final DashboardStats stats;
  final BuildContext context;

  const _KpiSection({required this.stats, required this.context});

  @override
  Widget build(BuildContext outerContext) {
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [
        _KpiCard(
          label: 'Clients',
          value: '${stats.totalUsers}',
          sub: stats.newUsersToday > 0
              ? '+${stats.newUsersToday} aujourd\'hui'
              : '${stats.activeUsers} actifs',
          subColor: stats.newUsersToday > 0
              ? AppColors.success
              : AppColors.textSecondary,
          icon: Icons.people_rounded,
          color: AppColors.primary,
          onTap: () => outerContext.go(AppRoutes.backofficeUsers),
        ),
        _KpiCard(
          label: 'Agents',
          value: '${stats.activeAgents}',
          sub: stats.pendingAgents > 0
              ? '${stats.pendingAgents} en attente'
              : '${stats.totalAgents} total',
          subColor: stats.pendingAgents > 0
              ? AppColors.agentColor
              : AppColors.textSecondary,
          icon: Icons.store_mall_directory_rounded,
          color: AppColors.agentColor,
          badge: stats.pendingAgents > 0 ? stats.pendingAgents : null,
          badgeColor: AppColors.agentColor,
          onTap: () => outerContext.go(AppRoutes.backofficeAgents),
        ),
        _KpiCard(
          label: 'Marchands',
          value: '${stats.activeMerchants}',
          sub: stats.pendingMerchants > 0
              ? '${stats.pendingMerchants} en attente'
              : '${stats.totalMerchants} total',
          subColor: stats.pendingMerchants > 0
              ? AppColors.paymentColor
              : AppColors.textSecondary,
          icon: Icons.storefront_rounded,
          color: AppColors.paymentColor,
          badge: stats.pendingMerchants > 0 ? stats.pendingMerchants : null,
          badgeColor: AppColors.paymentColor,
          onTap: () => outerContext.go(AppRoutes.backofficeMerchants),
        ),
        _KpiCard(
          label: 'Wallets gelés',
          value: '${stats.frozenWallets}',
          sub: stats.frozenWallets > 0 ? 'surveillance requise' : 'aucun',
          subColor: stats.frozenWallets > 0
              ? AppColors.error
              : AppColors.success,
          icon: Icons.ac_unit_rounded,
          color: stats.frozenWallets > 0 ? AppColors.error : AppColors.success,
          onTap: () => outerContext.go(AppRoutes.backofficeUsers),
        ),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final Color subColor;
  final IconData icon;
  final Color color;
  final int? badge;
  final Color? badgeColor;
  final VoidCallback? onTap;

  const _KpiCard({
    required this.label,
    required this.value,
    required this.sub,
    required this.subColor,
    required this.icon,
    required this.color,
    this.badge,
    this.badgeColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 200,
      child: GestureDetector(
        onTap: onTap,
        child: BoCard(
          child: Stack(
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: color, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          value,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          label,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          sub,
                          style: TextStyle(
                            fontSize: 11,
                            color: subColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (badge != null)
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor ?? color,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$badge',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Today Section ────────────────────────────────────────────────────────────

class _TodaySection extends StatelessWidget {
  final DashboardStats stats;

  const _TodaySection({required this.stats});

  @override
  Widget build(BuildContext context) {
    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                "Activité d'aujourd'hui",
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              if (stats.todayFailed > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 12,
                        color: AppColors.error,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${stats.todayFailed} échoué${stats.todayFailed > 1 ? 's' : ''}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          // Main metrics
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  label: 'Transactions',
                  value: '${stats.todayTxCount}',
                  icon: Icons.swap_horiz_rounded,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatTile(
                  label: 'Volume',
                  value: _fmt(stats.todayVolume),
                  icon: Icons.trending_up_rounded,
                  color: AppColors.success,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatTile(
                  label: 'Frais collectés',
                  value: _fmt(stats.todayFees),
                  icon: Icons.account_balance_rounded,
                  color: AppColors.warning,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, thickness: 0.5),
          const SizedBox(height: 16),
          // Breakdown by type
          const Text(
            'Répartition par type',
            style: TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _TypeTile(
                  label: 'Transferts',
                  count: stats.todayTransfer,
                  icon: Icons.compare_arrows_rounded,
                  color: AppColors.transferColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TypeTile(
                  label: 'Cash-in',
                  count: stats.todayDeposit,
                  icon: Icons.arrow_circle_down_rounded,
                  color: AppColors.depositColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TypeTile(
                  label: 'Retraits',
                  count: stats.todayCashout,
                  icon: Icons.arrow_circle_up_rounded,
                  color: AppColors.withdrawColor,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TypeTile(
                  label: 'Paiements',
                  count: stats.todayPayment,
                  icon: Icons.store_outlined,
                  color: AppColors.paymentColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TypeTile extends StatelessWidget {
  final String label;
  final int count;
  final IconData icon;
  final Color color;

  const _TypeTile({
    required this.label,
    required this.count,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 6),
          Text(
            '$count',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 10,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Revenue Section ──────────────────────────────────────────────────────────

class _RevenueSection extends StatelessWidget {
  final DashboardStats stats;

  const _RevenueSection({required this.stats});

  @override
  Widget build(BuildContext context) {
    final revenueRate = stats.totalVolume > 0
        ? (stats.totalFees / stats.totalVolume * 100)
        : 0.0;

    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Totaux plateforme',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  label: 'Volume total',
                  value: _fmt(stats.totalVolume),
                  icon: Icons.bar_chart_rounded,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatTile(
                  label: 'Frais totaux',
                  value: _fmt(stats.totalFees),
                  icon: Icons.account_balance_wallet_rounded,
                  color: AppColors.success,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatTile(
                  label: 'Taux de marge',
                  value: '${revenueRate.toStringAsFixed(2)} %',
                  icon: Icons.pie_chart_rounded,
                  color: AppColors.warning,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Error Card ───────────────────────────────────────────────────────────────

class _ErrorCard extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorCard({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return BoCard(
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.error),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppColors.error),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Réessayer')),
        ],
      ),
    );
  }
}

// ─── Helpers ──────────────────────────────────────────────────────────────────

String _fmt(double v) {
  if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)} M';
  if (v >= 1000) return '${(v / 1000).toStringAsFixed(0)} k';
  return v.toStringAsFixed(0);
}

double _safePercent(int part, int total) {
  if (total <= 0) return 0;
  return (part / total) * 100;
}

double _failureRate(DashboardStats stats) {
  if (stats.todayTxCount <= 0) return 0;
  return (stats.todayFailed / stats.todayTxCount) * 100;
}
