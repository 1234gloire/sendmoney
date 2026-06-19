import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../auth/providers/auth_provider.dart';
import '../theme/remittance_theme.dart';
import '../widgets/remittance_widgets.dart';

/// Profil simplifié de l'app remittance : identité + paramètres + déconnexion.
class RemittanceProfileScreen extends ConsumerWidget {
  const RemittanceProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final fullName = user?.fullName.trim().isNotEmpty == true
        ? user!.fullName
        : 'Utilisateur';
    final phone = user?.phone ?? '';
    final initials = _initials(fullName);

    return Scaffold(
      backgroundColor: RemitColors.background,
      appBar: AppBar(
        backgroundColor: RemitColors.background,
        foregroundColor: RemitColors.textPrimary,
        elevation: 0,
        title: const Text('Profil'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // Carte identité (cliquable → édition)
            GestureDetector(
              onTap: () => context.push(AppRoutes.remittanceEditProfile),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      RemitColors.gradientStart,
                      RemitColors.gradientEnd
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: RemitStyle.brLg,
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                      child: Text(
                        initials,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(fullName,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text(phone,
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 13)),
                          const SizedBox(height: 6),
                          Row(
                            children: const [
                              Text('Modifier mon profil',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600)),
                              SizedBox(width: 4),
                              Icon(Icons.arrow_forward_rounded,
                                  color: Colors.white, size: 14),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            _SectionLabel('Sécurité'),
            _SettingTile(
              icon: Icons.fingerprint_rounded,
              title: 'Méthode de confirmation',
              subtitle: 'Biométrie puis PIN',
              onTap: () => context.push(AppRoutes.remittanceSecurity),
            ),
            _SettingTile(
              icon: Icons.lock_outline_rounded,
              title: 'Modifier mon code PIN',
              onTap: () => context.push(AppRoutes.createPin),
            ),
            _SettingTile(
              icon: Icons.key_outlined,
              title: 'Réinitialiser le mot de passe',
              onTap: () => _resetPassword(context, ref, user?.email),
            ),

            const SizedBox(height: 16),
            _SectionLabel('Conformité'),
            _SettingTile(
              icon: Icons.badge_outlined,
              title: 'Vérification d\'identité (KYC)',
              onTap: () => context.push(AppRoutes.kyc),
            ),

            const SizedBox(height: 16),
            _SectionLabel('Support'),
            _SettingTile(
              icon: Icons.help_outline_rounded,
              title: 'Aide & contact',
              onTap: () => context.push(AppRoutes.remittanceHelp),
            ),
            _SettingTile(
              icon: Icons.description_outlined,
              title: 'Conditions d\'utilisation',
              onTap: () => context.push(AppRoutes.legalTerms),
            ),
            _SettingTile(
              icon: Icons.privacy_tip_outlined,
              title: 'Politique de confidentialité',
              onTap: () => context.push(AppRoutes.legalPrivacy),
            ),
            _SettingTile(
              icon: Icons.info_outline_rounded,
              title: 'Mentions légales',
              onTap: () => context.push(AppRoutes.legalMentions),
            ),
            _SettingTile(
              icon: Icons.delete_outline_rounded,
              title: 'Supprimer mon compte',
              danger: true,
              onTap: () => _confirmDeleteAccount(context, ref),
            ),

            const SizedBox(height: 28),
            RemitButton(
              label: 'Verrouiller l’application',
              isOutlined: true,
              icon: Icons.lock_outline_rounded,
              onPressed: () => _confirmLogout(context, ref),
            ),
            const SizedBox(height: 12),
            const Center(
              child: Text('DiakMoney · v1.0',
                  style:
                      TextStyle(fontSize: 12, color: RemitColors.textHint)),
            ),
          ],
        ),
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.characters.take(2).toString().toUpperCase();
    }
    return (parts.first.characters.first + parts[1].characters.first)
        .toUpperCase();
  }

  Future<void> _resetPassword(
      BuildContext context, WidgetRef ref, String? email) async {
    if (email == null || email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aucun email associé au compte'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Réinitialiser le mot de passe ?'),
        content: Text('Un email de réinitialisation sera envoyé à $email.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Envoyer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final error = await ref.read(authProvider.notifier).sendPasswordReset(email);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error ?? 'Email de réinitialisation envoyé'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _confirmDeleteAccount(
      BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded,
            color: RemitColors.error, size: 36),
        title: const Text('Supprimer mon compte ?'),
        content: const Text(
          'Cette action désactive votre compte. Vos transferts en cours seront '
          'traités, mais vous ne pourrez plus vous connecter. Action irréversible.',
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Supprimer',
                style: TextStyle(color: RemitColors.error)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final error =
        await ref.read(authProvider.notifier).requestAccountDeletion(null);
    if (!context.mounted) return;
    if (error == null) {
      await ref.read(authProvider.notifier).logout();
      if (context.mounted) context.go(AppRoutes.login);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Verrouiller l’application ?'),
        content: const Text(
          'Votre session restera active. Vous utiliserez ensuite votre PIN, Face ID ou votre empreinte pour revenir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Verrouiller'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (context.mounted) context.go(AppRoutes.unlock);
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 4),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
            color: RemitColors.textSecondary),
      ),
    );
  }
}

class _SettingTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool danger;
  final VoidCallback onTap;

  const _SettingTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.danger = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = danger ? RemitColors.error : RemitColors.accent;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: RemitColors.surface,
        borderRadius: RemitStyle.br,
        border: Border.all(color: RemitColors.border),
      ),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: RemitStyle.br),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, color: accent, size: 20),
        ),
        title: Text(title,
            style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: danger ? RemitColors.error : RemitColors.textPrimary)),
        subtitle: subtitle != null
            ? Text(subtitle!,
                style: const TextStyle(
                    fontSize: 12.5, color: RemitColors.textSecondary))
            : null,
        trailing: const Icon(Icons.arrow_forward_ios_rounded,
            size: 14, color: RemitColors.textSecondary),
        onTap: onTap,
      ),
    );
  }
}
