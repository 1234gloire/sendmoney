import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/models/user_model.dart';
import '../../../app/routes.dart';
import '../../auth/providers/auth_provider.dart';
import '../../wallet/providers/wallet_provider.dart';
import '../../../core/utils/formatters.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final walletState = ref.watch(walletProvider);
    final user = authState.user;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _buildHeader(user)),
          SliverToBoxAdapter(child: _buildKycBanner(context, user)),
          SliverToBoxAdapter(child: _buildWalletInfo(walletState.wallet?.availableBalance ?? 0)),
          SliverToBoxAdapter(child: _buildMenu(context, ref)),
        ],
      ),
    );
  }

  Widget _buildHeader(UserModel? user) {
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
        children: [
          CircleAvatar(
            radius: 40,
            backgroundColor: Colors.white24,
            child: Text(
              user?.firstName.isNotEmpty == true ? user!.firstName[0].toUpperCase() : 'U',
              style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w700, color: Colors.white),
            ),
          ),
          const SizedBox(height: 14),
          Text(user?.fullName ?? 'Utilisateur', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white)),
          const SizedBox(height: 4),
          Text(user?.phone ?? '', style: const TextStyle(fontSize: 14, color: Colors.white70)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(20)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  user?.kycTier == KycTier.tier2 ? Icons.verified_rounded : Icons.person_outline_rounded,
                  color: Colors.white, size: 16,
                ),
                const SizedBox(width: 6),
                Text(
                  user?.kycTier == KycTier.tier2 ? 'KYC Tier 2 — Vérifié' : 'KYC Tier 1 — Basique',
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKycBanner(BuildContext context, UserModel? user) {
    if (user?.kycTier == KycTier.tier2) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, color: AppColors.warning, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Améliorez votre compte', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                const Text('Vérifiez votre identité pour des limites plus élevées', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ],
            ),
          ),
          TextButton(
            onPressed: () {},
            child: const Text('Vérifier', style: TextStyle(color: AppColors.warning, fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _buildWalletInfo(double balance) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.divider)),
      child: Row(
        children: [
          const Icon(Icons.account_balance_wallet_outlined, color: AppColors.primary),
          const SizedBox(width: 12),
          const Text('Solde du wallet', style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
          const Spacer(),
          Text(CurrencyFormatter.format(balance), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _buildMenu(BuildContext context, WidgetRef ref) {
    final sections = [
      _MenuSection(title: 'Mon compte', items: [
        _MenuItem(icon: Icons.person_outline_rounded, label: 'Informations personnelles', onTap: () {}),
        _MenuItem(icon: Icons.badge_outlined, label: 'Vérification KYC', onTap: () {}),
        _MenuItem(icon: Icons.pin_outlined, label: 'Modifier le PIN', onTap: () {}),
        _MenuItem(icon: Icons.lock_outline_rounded, label: 'Sécurité & mot de passe', onTap: () {}),
      ]),
      _MenuSection(title: 'Notifications', items: [
        _MenuItem(icon: Icons.notifications_outlined, label: 'Préférences de notifications', onTap: () {}),
      ]),
      _MenuSection(title: 'Support', items: [
        _MenuItem(icon: Icons.help_outline_rounded, label: 'Centre d\'aide', onTap: () {}),
        _MenuItem(icon: Icons.description_outlined, label: 'Conditions d\'utilisation', onTap: () {}),
        _MenuItem(icon: Icons.privacy_tip_outlined, label: 'Politique de confidentialité', onTap: () {}),
      ]),
      _MenuSection(title: '', items: [
        _MenuItem(
          icon: Icons.logout_rounded,
          label: 'Se déconnecter',
          color: AppColors.error,
          onTap: () => _confirmLogout(context, ref),
        ),
      ]),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      child: Column(
        children: sections.map((s) => _buildSection(s)).toList(),
      ),
    );
  }

  Widget _buildSection(_MenuSection section) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (section.title.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8, top: 16),
            child: Text(section.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
          ),
        ] else
          const SizedBox(height: 16),
        Container(
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.divider)),
          child: Column(
            children: section.items.asMap().entries.map((e) {
              final isLast = e.key == section.items.length - 1;
              final item = e.value;
              return Column(
                children: [
                  ListTile(
                    leading: Icon(item.icon, color: item.color ?? AppColors.textSecondary, size: 22),
                    title: Text(item.label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: item.color ?? AppColors.textPrimary)),
                    trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textHint),
                    onTap: item.onTap,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  ),
                  if (!isLast) const Divider(height: 1, indent: 54),
                ],
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  void _confirmLogout(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Déconnexion'),
        content: const Text('Voulez-vous vraiment vous déconnecter ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await ref.read(authProvider.notifier).logout();
              if (context.mounted) context.go(AppRoutes.login);
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Déconnecter'),
          ),
        ],
      ),
    );
  }
}

class _MenuSection {
  final String title;
  final List<_MenuItem> items;
  const _MenuSection({required this.title, required this.items});
}

class _MenuItem {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  const _MenuItem({required this.icon, required this.label, required this.onTap, this.color});
}
