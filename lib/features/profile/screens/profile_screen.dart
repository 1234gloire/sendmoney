import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../app/routes.dart';
import '../../../core/models/merchant_model.dart';
import '../../../core/models/user_model.dart';
import '../../../core/services/biometric_service.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/providers/auth_provider.dart';
import '../../merchant/providers/merchant_provider.dart';
import '../../wallet/providers/wallet_provider.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final walletState = ref.watch(walletProvider);
    final user = authState.user;
    final merchantState = user?.role == UserRole.merchant
        ? ref.watch(merchantProvider)
        : const MerchantState();
    final email = SupabaseService.client.auth.currentUser?.email ?? '';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: RefreshIndicator(
        onRefresh: () async {
          await ref.read(authProvider.notifier).refreshAuthenticatedProfile();
          await ref.read(walletProvider.notifier).loadWallet();
          if (user?.role == UserRole.merchant) {
            await ref.read(merchantProvider.notifier).refresh();
          }
        },
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: _Header(user: user, email: email),
            ),
            SliverToBoxAdapter(
              child: _KycBanner(
                user: user,
                kycSubmissionStatus: authState.kycSubmissionStatus,
              ),
            ),
            SliverToBoxAdapter(
              child: _WalletCard(
                balance: walletState.wallet?.availableBalance,
                isLoading: walletState.isLoading,
              ),
            ),
            SliverToBoxAdapter(
              child: _AccountInfoCard(
                user: user,
                email: email,
                merchant: merchantState.merchant,
                isMerchantLoading: merchantState.isLoading,
              ),
            ),
            if (user != null && isWalletRole(user.role))
              SliverToBoxAdapter(child: _BiometricUnlockCard(user: user)),
            SliverToBoxAdapter(child: _MenuCard(user: user)),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }
}

// ─── Header ───────────────────────────────────────────────────────────────────

class _Header extends ConsumerWidget {
  final UserModel? user;
  final String email;

  const _Header({required this.user, required this.email});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final initial = user?.firstName.isNotEmpty == true
        ? user!.firstName[0].toUpperCase()
        : 'U';

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.walletGradientStart, Color(0xFF0D47A1)],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(28),
          bottomRight: Radius.circular(28),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(24, 56, 24, 28),
      child: Column(
        children: [
          // Avatar + bouton éditer
          Stack(
            alignment: Alignment.bottomRight,
            children: [
              CircleAvatar(
                radius: 42,
                backgroundColor: Colors.white24,
                child: Text(
                  initial,
                  style: const TextStyle(
                    fontSize: 38,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              GestureDetector(
                onTap: () => _showEditNameSheet(context, ref, user),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.edit_rounded,
                    size: 15,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            user?.fullName ?? 'Utilisateur',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 3),
          if (user?.phone.isNotEmpty == true)
            Text(
              user!.phone,
              style: const TextStyle(fontSize: 13, color: Colors.white70),
            ),
          if (email.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              email,
              style: const TextStyle(fontSize: 12, color: Colors.white54),
            ),
          ],
          const SizedBox(height: 12),
          // KYC + Rôle badges
          Wrap(
            spacing: 8,
            children: [
              _HeaderBadge(
                icon: _kycIcon(user?.kycTier),
                label: _kycLabel(user?.kycTier),
              ),
              _HeaderBadge(
                icon: Icons.shield_outlined,
                label: _roleLabel(user?.role),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderBadge extends StatelessWidget {
  final IconData icon;
  final String label;

  const _HeaderBadge({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white24,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 13),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── KYC Banner ───────────────────────────────────────────────────────────────

class _KycBanner extends StatelessWidget {
  final UserModel? user;
  final String? kycSubmissionStatus;

  const _KycBanner({required this.user, required this.kycSubmissionStatus});

  @override
  Widget build(BuildContext context) {
    final status = kycSubmissionStatus?.trim().toLowerCase();
    final isMerchant = user?.role == UserRole.merchant;

    if (status == 'approved' ||
        user?.kycTier == KycTier.tier2 ||
        user?.kycTier == KycTier.tier3) {
      return const SizedBox.shrink();
    }

    final isPending = status == 'pending';
    final title = isPending
        ? (isMerchant
              ? 'Documents marchand en revue'
              : 'Documents KYC en revue')
        : (isMerchant
              ? 'Vérification marchand incomplète'
              : 'Vérification KYC incomplète');
    final message = isPending
        ? (isMerchant
              ? 'Vos pièces sont en cours de validation admin pour votre compte marchand.'
              : 'Vos pièces sont en cours de revue. Vous pouvez continuer à utiliser l’application.')
        : (isMerchant
              ? 'Soumettez vos pièces pour finaliser votre dossier marchand.'
              : 'Soumettez vos pièces pour débloquer des limites élevées.');
    final actionLabel = isPending ? 'Voir' : 'Vérifier';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.verified_user_outlined,
            color: AppColors.warning,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => context.push(AppRoutes.kyc),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.warning,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              actionLabel,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Wallet Card ──────────────────────────────────────────────────────────────

class _WalletCard extends StatelessWidget {
  final double? balance;
  final bool isLoading;

  const _WalletCard({required this.balance, required this.isLoading});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.account_balance_wallet_rounded,
              color: AppColors.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 14),
          const Text(
            'Solde disponible',
            style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
          ),
          const Spacer(),
          isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  CurrencyFormatter.format(balance ?? 0),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
        ],
      ),
    );
  }
}

// ─── Account Info Card ────────────────────────────────────────────────────────

class _AccountInfoCard extends StatelessWidget {
  final UserModel? user;
  final String email;
  final MerchantModel? merchant;
  final bool isMerchantLoading;

  const _AccountInfoCard({
    required this.user,
    required this.email,
    this.merchant,
    this.isMerchantLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    if (user == null) return const SizedBox.shrink();

    final isMerchant = user!.role == UserRole.merchant;
    final merchantCode = merchant?.displayCode.trim() ?? '';
    final identifierLabel = isMerchant ? 'Code marchand' : 'Identifiant';
    final identifierValue = isMerchant
        ? (merchantCode.isNotEmpty
              ? merchantCode
              : (isMerchantLoading ? 'Chargement...' : 'Indisponible'))
        : user!.id.substring(0, 8).toUpperCase();
    final copyValue = isMerchant
        ? (merchantCode.isNotEmpty ? merchantCode : null)
        : user!.id;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Informations du compte',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          _InfoRow(
            icon: Icons.badge_outlined,
            label: identifierLabel,
            value: identifierValue,
            canCopy: copyValue != null,
            copyValue: copyValue,
          ),
          _InfoRow(
            icon: Icons.phone_outlined,
            label: 'Téléphone',
            value: user!.phone.isNotEmpty ? user!.phone : '—',
          ),
          _InfoRow(
            icon: Icons.email_outlined,
            label: 'Email',
            value: email.isNotEmpty ? email : '—',
          ),
          _InfoRow(
            icon: Icons.calendar_today_outlined,
            label: 'Membre depuis',
            value: _formatDate(user!.createdAt),
          ),
          _InfoRow(
            icon: Icons.verified_user_outlined,
            label: 'KYC',
            value: _kycLabel(user!.kycTier),
            isLast: true,
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool canCopy;
  final String? copyValue;
  final bool isLast;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.canCopy = false,
    this.copyValue,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 16, color: AppColors.textSecondary),
              const SizedBox(width: 10),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const Spacer(),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              if (canCopy) ...[
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: copyValue ?? value));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Identifiant copié'),
                        behavior: SnackBarBehavior.floating,
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                  child: const Icon(
                    Icons.copy_rounded,
                    size: 14,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (!isLast) const Divider(height: 1),
      ],
    );
  }
}

class _BiometricUnlockCard extends ConsumerStatefulWidget {
  final UserModel user;

  const _BiometricUnlockCard({required this.user});

  @override
  ConsumerState<_BiometricUnlockCard> createState() =>
      _BiometricUnlockCardState();
}

class _BiometricUnlockCardState extends ConsumerState<_BiometricUnlockCard> {
  bool _isLoading = true;
  bool _isSupported = false;
  bool _isTrusted = false;
  bool _isEnabled = false;
  String _label = 'Biométrie';

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _loadState() async {
    final availability = await BiometricService.getAvailability();
    final isTrusted = await StorageService.hasTrustedDeviceLock(widget.user.id);
    final isEnabled = isTrusted
        ? await StorageService.isBiometricUnlockEnabled(widget.user.id)
        : false;

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _isSupported = availability.isAvailable;
      _isTrusted = isTrusted;
      _isEnabled = isEnabled;
      _label = availability.displayLabel;
    });
  }

  Future<void> _toggle(bool enabled) async {
    if (_isLoading) return;

    if (!_isTrusted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Activez d’abord le déverrouillage PIN sur cet appareil',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (!_isSupported) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Biométrie indisponible sur cet appareil'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (enabled) {
      final authenticated = await BiometricService.authenticate(
        reason: 'Activez le déverrouillage biométrique pour DiakMoney',
      );
      if (!authenticated || !mounted) return;
    }

    await StorageService.saveBiometricUnlockPreference(
      userId: widget.user.id,
      enabled: enabled,
    );

    if (!mounted) return;
    setState(() => _isEnabled = enabled);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          enabled
              ? 'Déverrouillage $_label activé'
              : 'Déverrouillage biométrique désactivé',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.divider),
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Chargement du verrouillage biométrique...',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }

    if (!_isTrusted && !_isSupported) {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.fingerprint_rounded,
              color: AppColors.primary,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Déverrouillage $_label',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  !_isTrusted
                      ? 'Configurez d’abord le déverrouillage PIN sur cet appareil.'
                      : (_isSupported
                            ? 'Ouvrez l’app plus vite avec $_label.'
                            : 'Biométrie indisponible sur cet appareil.'),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: _isEnabled,
            onChanged: (_isTrusted && _isSupported) ? _toggle : null,
            activeThumbColor: AppColors.primary,
          ),
        ],
      ),
    );
  }
}

// ─── Menu Card ────────────────────────────────────────────────────────────────

class _MenuCard extends ConsumerWidget {
  final UserModel? user;

  const _MenuCard({required this.user});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Column(
        children: [
          // Mon compte
          _SectionCard(
            title: 'Mon compte',
            items: [
              _MenuItem(
                icon: Icons.person_outline_rounded,
                label: 'Modifier le profil',
                subtitle: 'Nom, prénom',
                onTap: () => _showEditNameSheet(context, ref, user),
              ),
              _MenuItem(
                icon: Icons.pin_outlined,
                label: 'Modifier le PIN',
                subtitle: 'Code d\'accès de l\'application',
                onTap: () => context.push(AppRoutes.createPin),
              ),
              _MenuItem(
                icon: Icons.lock_reset_rounded,
                label: 'Changer le mot de passe',
                subtitle: 'Lien envoyé par email',
                onTap: () => _showPasswordResetDialog(context, ref),
              ),
              _MenuItem(
                icon: Icons.verified_user_outlined,
                label: 'Vérification KYC',
                subtitle: _kycLabel(user?.kycTier),
                onTap: () => context.push(AppRoutes.kyc),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // À propos & Légal
          _SectionCard(
            title: 'À propos & Légal',
            items: [
              _MenuItem(
                icon: Icons.description_outlined,
                label: 'Conditions d\'utilisation',
                onTap: () => _showLegalSheet(
                  context,
                  title: 'Conditions d\'utilisation',
                  content: _kCguContent,
                ),
              ),
              _MenuItem(
                icon: Icons.privacy_tip_outlined,
                label: 'Politique de confidentialité',
                onTap: () => _showLegalSheet(
                  context,
                  title: 'Politique de confidentialité',
                  content: _kPrivacyContent,
                ),
              ),
              _MenuItem(
                icon: Icons.gavel_rounded,
                label: 'Mentions légales',
                onTap: () => _showLegalSheet(
                  context,
                  title: 'Mentions légales',
                  content: _kLegalContent,
                ),
              ),
              _MenuItem(
                icon: Icons.info_outline_rounded,
                label: 'À propos',
                onTap: () => _showAboutSheet(context),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Danger zone
          _SectionCard(
            title: '',
            items: [
              _MenuItem(
                icon: Icons.logout_rounded,
                label: 'Se déconnecter',
                color: AppColors.error,
                onTap: () => _confirmLogout(context, ref),
              ),
              _MenuItem(
                icon: Icons.delete_outline_rounded,
                label: 'Supprimer le compte',
                color: AppColors.error,
                onTap: () => _confirmDeleteAccount(context, ref),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final List<_MenuItem> items;

  const _SectionCard({required this.title, required this.items});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.divider),
          ),
          child: Column(
            children: items.asMap().entries.map((e) {
              final isLast = e.key == items.length - 1;
              final item = e.value;
              return Column(
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: (item.color ?? AppColors.primary).withValues(
                          alpha: 0.1,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        item.icon,
                        size: 18,
                        color: item.color ?? AppColors.primary,
                      ),
                    ),
                    title: Text(
                      item.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: item.color ?? AppColors.textPrimary,
                      ),
                    ),
                    subtitle: item.subtitle != null
                        ? Text(
                            item.subtitle!,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          )
                        : null,
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: (item.color ?? AppColors.textHint).withValues(
                        alpha: 0.6,
                      ),
                      size: 20,
                    ),
                    onTap: item.onTap,
                  ),
                  if (!isLast)
                    const Divider(height: 1, indent: 68, endIndent: 16),
                ],
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

// ─── Edit Name Sheet ──────────────────────────────────────────────────────────

void _showEditNameSheet(BuildContext context, WidgetRef ref, UserModel? user) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _EditNameSheet(user: user, ref: ref),
  );
}

class _EditNameSheet extends StatefulWidget {
  final UserModel? user;
  final WidgetRef ref;

  const _EditNameSheet({required this.user, required this.ref});

  @override
  State<_EditNameSheet> createState() => _EditNameSheetState();
}

class _EditNameSheetState extends State<_EditNameSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _firstNameCtrl;
  late final TextEditingController _lastNameCtrl;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _firstNameCtrl = TextEditingController(text: widget.user?.firstName ?? '');
    _lastNameCtrl = TextEditingController(text: widget.user?.lastName ?? '');
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        16,
        24,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Modifier le profil',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _firstNameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Prénom',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Prénom obligatoire' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _lastNameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nom de famille',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.badge_outlined),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Nom obligatoire' : null,
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(color: AppColors.error, fontSize: 12),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _loading ? null : _save,
                child: _loading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Enregistrer'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final err = await widget.ref
        .read(authProvider.notifier)
        .updateProfile(
          firstName: _firstNameCtrl.text,
          lastName: _lastNameCtrl.text,
        );
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _loading = false;
        _error = err;
      });
    } else {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profil mis à jour'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }
}

// ─── Password Reset Dialog ────────────────────────────────────────────────────

void _showPasswordResetDialog(BuildContext context, WidgetRef ref) {
  final email = SupabaseService.client.auth.currentUser?.email ?? '';
  showDialog(
    context: context,
    builder: (ctx) => _PasswordResetDialog(email: email, ref: ref),
  );
}

class _PasswordResetDialog extends StatefulWidget {
  final String email;
  final WidgetRef ref;

  const _PasswordResetDialog({required this.email, required this.ref});

  @override
  State<_PasswordResetDialog> createState() => _PasswordResetDialogState();
}

class _PasswordResetDialogState extends State<_PasswordResetDialog> {
  bool _loading = false;
  bool _sent = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    if (_sent) {
      return AlertDialog(
        title: const Text(
          'Email envoyé',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Un lien de réinitialisation a été envoyé à ${widget.email}.\n\nVérifiez votre boite mail.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      );
    }

    return AlertDialog(
      title: const Text(
        'Changer le mot de passe',
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Un lien de réinitialisation sera envoyé à :',
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            widget.email.isNotEmpty ? widget.email : '(email inconnu)',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: const TextStyle(color: AppColors.error, fontSize: 12),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _loading || widget.email.isEmpty ? null : _send,
          child: _loading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Envoyer le lien'),
        ),
      ],
    );
  }

  Future<void> _send() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final err = await widget.ref
        .read(authProvider.notifier)
        .sendPasswordReset(widget.email);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _loading = false;
        _error = err;
      });
    } else {
      setState(() {
        _loading = false;
        _sent = true;
      });
    }
  }
}

// ─── Logout / Delete ──────────────────────────────────────────────────────────

void _confirmLogout(BuildContext context, WidgetRef ref) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text(
        'Déconnexion',
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      content: const Text('Voulez-vous vraiment vous déconnecter ?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () async {
            Navigator.pop(ctx);
            await ref.read(authProvider.notifier).logout();
            if (context.mounted) context.go(AppRoutes.login);
          },
          style: FilledButton.styleFrom(backgroundColor: AppColors.error),
          child: const Text('Déconnecter'),
        ),
      ],
    ),
  );
}

void _confirmDeleteAccount(BuildContext context, WidgetRef ref) {
  showDialog(
    context: context,
    builder: (_) =>
        _DeleteAccountDialog(parentRef: ref, parentContext: context),
  );
}

class _DeleteAccountDialog extends StatefulWidget {
  final WidgetRef parentRef;
  final BuildContext parentContext;
  const _DeleteAccountDialog({
    required this.parentRef,
    required this.parentContext,
  });

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _reasonCtrl = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Supprimer le compte',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppColors.error,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Cette action est irréversible. Votre compte sera désactivé et une demande de suppression sera soumise à notre équipe.',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _reasonCtrl,
            decoration: const InputDecoration(
              hintText: 'Raison (optionnel)',
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.all(12),
            ),
            maxLines: 2,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _loading
              ? null
              : () async {
                  setState(() => _loading = true);
                  final err = await widget.parentRef
                      .read(authProvider.notifier)
                      .requestAccountDeletion(_reasonCtrl.text.trim());
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  if (err == null) {
                    if (widget.parentContext.mounted) {
                      widget.parentContext.go(AppRoutes.login);
                    }
                  } else {
                    ScaffoldMessenger.of(
                      widget.parentContext,
                    ).showSnackBar(SnackBar(content: Text(err)));
                  }
                },
          style: FilledButton.styleFrom(backgroundColor: AppColors.error),
          child: const Text('Supprimer mon compte'),
        ),
      ],
    );
  }
}

// ─── Legal Sheets ─────────────────────────────────────────────────────────────

void _showLegalSheet(
  BuildContext context, {
  required String title,
  required String content,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _LegalSheet(title: title, content: content),
  );
}

class _LegalSheet extends StatelessWidget {
  final String title;
  final String content;

  const _LegalSheet({required this.title, required this.content});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (_, scrollCtrl) => Column(
        children: [
          // Handle
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 10),
            child: Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: SingleChildScrollView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
              child: Text(
                content,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  height: 1.7,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void _showAboutSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _AboutSheet(),
  );
}

class _AboutSheet extends StatefulWidget {
  const _AboutSheet();

  @override
  State<_AboutSheet> createState() => _AboutSheetState();
}

class _AboutSheetState extends State<_AboutSheet> {
  String _version = '—';
  String _build = '—';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) {
        setState(() {
          _version = info.version;
          _build = info.buildNumber;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.divider,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.walletGradientStart, Color(0xFF0D47A1)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.account_balance_wallet_rounded,
              color: Colors.white,
              size: 36,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'DiakMoney',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Version $_version (build $_build)',
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Application de paiement mobile\nRépublique du Congo',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: AppColors.textHint,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 12),
          const Text(
            'Pour toute assistance : support@sendmoney.cg',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

// ─── Legal Content Placeholders ───────────────────────────────────────────────

const _kCguContent = '''
CONDITIONS GÉNÉRALES D'UTILISATION

[Placeholder — à remplacer par le texte officiel]

1. Objet
Les présentes conditions régissent l'utilisation de l'application DiakMoney, service de paiement mobile disponible en République du Congo.

2. Accès au service
L'accès au service est réservé aux personnes physiques majeures ayant effectué les vérifications d'identité requises (KYC).

3. Responsabilités
L'utilisateur est responsable de la confidentialité de son PIN et de ses identifiants de connexion.

4. Transactions
Toute transaction confirmée est définitive. En cas d'erreur, contactez notre support dans les 24 heures.

5. Suspension
DiakMoney se réserve le droit de suspendre tout compte en cas d'activité suspecte ou de non-respect des présentes CGU.

6. Modification
Les présentes CGU peuvent être modifiées à tout moment. Les utilisateurs en seront informés par notification.

— Dernière mise à jour : à compléter
''';

const _kPrivacyContent = '''
POLITIQUE DE CONFIDENTIALITÉ

[Placeholder — à remplacer par le texte officiel]

1. Données collectées
Nous collectons les informations suivantes : nom et prénom, numéro de téléphone, adresse email, documents d'identité (KYC), et historique des transactions.

2. Finalité du traitement
Ces données sont utilisées pour : l'identification et la vérification des utilisateurs, le traitement des transactions, la prévention de la fraude et le respect des obligations légales.

3. Conservation
Vos données sont conservées pendant la durée de votre relation contractuelle avec DiakMoney, puis 5 ans conformément aux obligations légales applicables.

4. Partage
Vos données ne sont pas vendues à des tiers. Elles peuvent être partagées avec les autorités compétentes sur demande légale.

5. Vos droits
Vous disposez d'un droit d'accès, de rectification et de suppression de vos données. Pour exercer ces droits, contactez : privacy@sendmoney.cg

6. Sécurité
Vos données sont chiffrées et stockées sur des serveurs sécurisés.

— Dernière mise à jour : à compléter
''';

const _kLegalContent = '''
MENTIONS LÉGALES

[Placeholder — à remplacer par les informations officielles]

Éditeur de l'application
Raison sociale : [À compléter]
Forme juridique : [À compléter]
Siège social : [Adresse — Brazzaville, République du Congo]
Capital social : [À compléter]
RCCM : [À compléter]
Email : contact@sendmoney.cg

Responsable de la publication
[Nom du responsable — À compléter]

Hébergement
Supabase Inc.
970 Toa Payoh North, Singapour

Agrément
[Numéro d'agrément BEAC / autorité compétente — À compléter]

Propriété intellectuelle
L'ensemble du contenu de l'application (logo, design, code) est la propriété exclusive de DiakMoney. Toute reproduction est interdite sans autorisation écrite.
''';

// ─── Helpers ──────────────────────────────────────────────────────────────────

class _MenuItem {
  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;
  final Color? color;

  const _MenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.color,
  });
}

String _kycLabel(KycTier? tier) {
  if (tier == KycTier.tier1) return 'Tier 1 — Basique';
  if (tier == KycTier.tier2) return 'Tier 2 — Vérifié';
  if (tier == KycTier.tier3) return 'Tier 3 — Premium';
  return 'Non vérifié';
}

IconData _kycIcon(KycTier? tier) {
  if (tier == KycTier.tier2 || tier == KycTier.tier3) {
    return Icons.verified_rounded;
  }
  return Icons.verified_user_outlined;
}

String _roleLabel(UserRole? role) {
  switch (role) {
    case UserRole.admin:
      return 'Administrateur';
    case UserRole.support:
      return 'Support';
    case UserRole.agent:
      return 'Agent';
    case UserRole.merchant:
      return 'Marchand';
    default:
      return 'Client';
  }
}

String _formatDate(DateTime dt) {
  const months = [
    'janv',
    'févr',
    'mars',
    'avr',
    'mai',
    'juin',
    'juil',
    'août',
    'sept',
    'oct',
    'nov',
    'déc',
  ];
  return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
}
