import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/models/user_model.dart';
import '../../../core/theme/app_colors.dart';
import '../../../features/auth/providers/auth_provider.dart';
import '../../../app/routes.dart';

class BackofficeShell extends ConsumerWidget {
  final Widget child;
  final String location;

  const BackofficeShell({
    super.key,
    required this.child,
    required this.location,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final isAdmin = user?.role == UserRole.admin;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      body: Row(
        children: [
          _Sidebar(location: location, isAdmin: isAdmin, user: user),
          Expanded(
            child: Column(
              children: [
                _TopBar(location: location),
                Expanded(child: child),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Sidebar ─────────────────────────────────────────────────────────────────

class _Sidebar extends ConsumerWidget {
  final String location;
  final bool? isAdmin;
  final UserModel? user;

  const _Sidebar({required this.location, this.isAdmin, this.user});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      width: 240,
      color: const Color(0xFF0D1B4B),
      child: Column(
        children: [
          // Logo
          Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Color(0xFF1E3070), width: 1),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.account_balance_wallet_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'SendMoney',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'BO',
                    style: TextStyle(
                      color: AppColors.primaryLight,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Nav items
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              children: [
                if (isAdmin == true)
                  _NavItem(
                    icon: Icons.dashboard_outlined,
                    activeIcon: Icons.dashboard_rounded,
                    label: 'Dashboard',
                    route: AppRoutes.backofficeDashboard,
                    location: location,
                  ),
                _NavItem(
                  icon: Icons.people_outline_rounded,
                  activeIcon: Icons.people_rounded,
                  label: 'Utilisateurs',
                  route: AppRoutes.backofficeUsers,
                  location: location,
                ),
                _NavItem(
                  icon: Icons.receipt_long_outlined,
                  activeIcon: Icons.receipt_long_rounded,
                  label: 'Transactions',
                  route: AppRoutes.backofficeTransactions,
                  location: location,
                ),
                if (isAdmin == true) ...[
                  _NavItem(
                    icon: Icons.store_mall_directory_outlined,
                    activeIcon: Icons.store_mall_directory_rounded,
                    label: 'Agents',
                    route: AppRoutes.backofficeAgents,
                    location: location,
                  ),
                  _NavItem(
                    icon: Icons.storefront_outlined,
                    activeIcon: Icons.storefront_rounded,
                    label: 'Marchands',
                    route: AppRoutes.backofficeMerchants,
                    location: location,
                  ),
                  _NavItem(
                    icon: Icons.verified_user_outlined,
                    activeIcon: Icons.verified_user_rounded,
                    label: 'KYC / Documents',
                    route: AppRoutes.backofficeKyc,
                    location: location,
                  ),
                  _NavItem(
                    icon: Icons.report_problem_outlined,
                    activeIcon: Icons.report_problem_rounded,
                    label: 'Incidents',
                    route: AppRoutes.backofficeDisputes,
                    location: location,
                  ),
                  _NavItem(
                    icon: Icons.history_outlined,
                    activeIcon: Icons.history_rounded,
                    label: 'Audit Logs',
                    route: AppRoutes.backofficeAudit,
                    location: location,
                  ),
                ],
              ],
            ),
          ),

          // User + logout
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: Color(0xFF1E3070), width: 1),
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: AppColors.primary.withValues(alpha: 0.3),
                      child: Text(
                        (user?.firstName.isNotEmpty == true
                                ? user!.firstName[0]
                                : '?')
                            .toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user?.fullName ?? '',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            user?.role.name ?? '',
                            style: const TextStyle(
                              color: Color(0xFF8EA7D6),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Consumer(
                  builder: (ctx, ref, _) => SizedBox(
                    width: double.infinity,
                    child: TextButton.icon(
                      onPressed: () async {
                        await ref.read(authProvider.notifier).logout();
                        if (ctx.mounted) ctx.go(AppRoutes.login);
                      },
                      icon: const Icon(
                        Icons.logout_rounded,
                        size: 16,
                        color: Color(0xFF8EA7D6),
                      ),
                      label: const Text(
                        'Déconnexion',
                        style: TextStyle(
                          color: Color(0xFF8EA7D6),
                          fontSize: 12,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        alignment: Alignment.centerLeft,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final String route;
  final String location;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.route,
    required this.location,
  });

  bool get isActive => location.startsWith(route);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Material(
        color: isActive
            ? AppColors.primary.withValues(alpha: 0.2)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => context.go(route),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  isActive ? activeIcon : icon,
                  size: 20,
                  color: isActive ? Colors.white : const Color(0xFF8EA7D6),
                ),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                    color: isActive ? Colors.white : const Color(0xFF8EA7D6),
                  ),
                ),
                if (isActive) ...[
                  const Spacer(),
                  Container(
                    width: 4,
                    height: 4,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Top Bar ──────────────────────────────────────────────────────────────────

class _TopBar extends ConsumerWidget {
  final String location;

  const _TopBar({required this.location});

  String get _title {
    if (location.startsWith(AppRoutes.backofficeDashboard)) {
      return 'Dashboard';
    }
    if (location.startsWith(AppRoutes.backofficeTransactions)) {
      return 'Transactions';
    }
    if (location.startsWith(AppRoutes.backofficeAgents)) {
      return 'Agents';
    }
    if (location.startsWith(AppRoutes.backofficeMerchants)) {
      return 'Marchands';
    }
    if (location.startsWith(AppRoutes.backofficeAudit)) {
      return 'Audit Logs';
    }
    if (location.startsWith(AppRoutes.backofficeKyc)) {
      return 'KYC / Documents';
    }
    if (location.startsWith(AppRoutes.backofficeDisputes)) {
      return 'Incidents';
    }
    if (location.startsWith(AppRoutes.backofficeUsers)) {
      return 'Utilisateurs';
    }
    return 'Backoffice';
  }

  String get _subtitle {
    if (location.startsWith(AppRoutes.backofficeDashboard)) {
      return 'Vue globale des operations et du risque';
    }
    if (location.startsWith(AppRoutes.backofficeTransactions)) {
      return 'Suivi des mouvements financiers et des frais';
    }
    if (location.startsWith(AppRoutes.backofficeAgents)) {
      return 'Validation et supervision du reseau terrain';
    }
    if (location.startsWith(AppRoutes.backofficeMerchants)) {
      return 'Pilotage de l encaissement marchand';
    }
    if (location.startsWith(AppRoutes.backofficeAudit)) {
      return 'Trace des actions sensibles du personnel';
    }
    if (location.startsWith(AppRoutes.backofficeKyc)) {
      return 'Révision des documents soumis par les utilisateurs';
    }
    if (location.startsWith(AppRoutes.backofficeDisputes)) {
      return 'Gestion des litiges et reversals transactionnels';
    }
    if (location.startsWith(AppRoutes.backofficeUsers)) {
      return 'Recherche, gel wallet, statut et roles';
    }
    return 'Console interne';
  }

  String _formatToday() {
    final now = DateTime.now();
    const months = <String>[
      'janv',
      'fevr',
      'mars',
      'avr',
      'mai',
      'juin',
      'juil',
      'aout',
      'sept',
      'oct',
      'nov',
      'dec',
    ];
    return '${now.day.toString().padLeft(2, '0')} ${months[now.month - 1]} ${now.year}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;

    return Container(
      height: 76,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.divider, width: 1)),
      ),
      child: Row(
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _subtitle,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const Spacer(),
          if (user != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F9FC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.divider),
              ),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.verified_user_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        user.fullName,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        '${user.role.name} • ${_formatToday()}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Shared Widgets ───────────────────────────────────────────────────────────

class BoCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const BoCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

class BoActionChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Color color;
  final IconData? icon;

  const BoActionChip({
    super.key,
    required this.label,
    required this.onTap,
    this.color = AppColors.primary,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BoPagination extends StatelessWidget {
  final int page;
  final int totalPages;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final int total;

  const BoPagination({
    super.key,
    required this.page,
    required this.totalPages,
    required this.total,
    this.onPrev,
    this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          Text(
            '$total résultats',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          const Spacer(),
          Text(
            'Page $page / ${totalPages == 0 ? 1 : totalPages}',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          IconButton(
            onPressed: onPrev,
            icon: const Icon(Icons.chevron_left_rounded),
            iconSize: 20,
            tooltip: 'Précédent',
          ),
          IconButton(
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right_rounded),
            iconSize: 20,
            tooltip: 'Suivant',
          ),
        ],
      ),
    );
  }
}

Future<String?> showReasonDialog(BuildContext context, String title) async {
  final ctrl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLines: 2,
        decoration: const InputDecoration(
          hintText: 'Raison obligatoire...',
          border: OutlineInputBorder(),
          contentPadding: EdgeInsets.all(12),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Annuler'),
        ),
        ElevatedButton(
          onPressed: () {
            if (ctrl.text.trim().isEmpty) return;
            Navigator.pop(ctx, ctrl.text.trim());
          },
          child: const Text('Confirmer'),
        ),
      ],
    ),
  );
}
