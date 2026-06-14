import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/routes.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/models/user_model.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/providers/auth_provider.dart';

class BackofficeWebAccessScreen extends ConsumerStatefulWidget {
  final String? webPath;

  const BackofficeWebAccessScreen({super.key, this.webPath});

  @override
  ConsumerState<BackofficeWebAccessScreen> createState() =>
      _BackofficeWebAccessScreenState();
}

class _BackofficeWebAccessScreenState
    extends ConsumerState<BackofficeWebAccessScreen> {
  bool _isOpening = false;

  Future<void> _openBackoffice() async {
    final uri = _resolvedBackofficeUri();
    if (uri == null) {
      _showMessage(
        'Aucune URL backoffice n est configuree. Ajoutez --dart-define=BACKOFFICE_WEB_URL=...',
      );
      return;
    }

    setState(() => _isOpening = true);
    try {
      final opened = await launchUrl(
        uri,
        mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        _showMessage('Impossible d ouvrir le backoffice web.');
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Impossible d ouvrir le backoffice web.');
      }
    } finally {
      if (mounted) {
        setState(() => _isOpening = false);
      }
    }
  }

  Future<void> _copyUrl() async {
    final uri = _resolvedBackofficeUri();
    if (uri == null) {
      _showMessage('Aucune URL backoffice a copier.');
      return;
    }

    await Clipboard.setData(ClipboardData(text: uri.toString()));
    if (!mounted) return;
    _showMessage('URL du backoffice copiee.');
  }

  Future<void> _logout() async {
    await ref.read(authProvider.notifier).logout();
    if (!mounted) return;
    context.go(AppRoutes.login);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final user = authState.user;
    final uri = _resolvedBackofficeUri();
    final hasUrl = uri != null;
    final roleLabel = _roleLabel(user?.role);
    final destinationLabel = _destinationLabel(user?.role);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Backoffice web')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    AppColors.walletGradientStart,
                    AppColors.walletGradientEnd,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      roleLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Le backoffice React est maintenant la surface officielle pour les comptes support et admin.',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'L app mobile reste dediee aux parcours client, agent et marchand. Depuis ce compte, ouvrez le backoffice web puis connectez-vous dans le navigateur${destinationLabel == null ? '' : ' pour rejoindre $destinationLabel'}.' ,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        hasUrl ? Icons.language_rounded : Icons.warning_amber_rounded,
                        color: hasUrl ? AppColors.primary : AppColors.warning,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        hasUrl ? 'URL configuree' : 'Configuration requise',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    hasUrl
                        ? uri.toString()
                        : 'Ajoutez BACKOFFICE_WEB_URL au lancement Flutter pour ouvrir automatiquement le backoffice React.',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      height: 1.45,
                    ),
                  ),
                  if (!hasUrl) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.divider),
                      ),
                      child: const SelectableText(
                        'flutter run --dart-define=BACKOFFICE_WEB_URL=https://votre-backoffice',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            AppButton(
              label: 'Ouvrir le backoffice web',
              icon: Icons.open_in_new_rounded,
              onPressed: hasUrl ? _openBackoffice : null,
              isLoading: _isOpening,
            ),
            const SizedBox(height: 12),
            AppButton(
              label: 'Copier l URL',
              icon: Icons.copy_rounded,
              onPressed: hasUrl ? _copyUrl : null,
              isOutlined: true,
            ),
            const SizedBox(height: 12),
            AppButton(
              label: 'Se deconnecter',
              icon: Icons.logout_rounded,
              onPressed: _logout,
              isOutlined: true,
            ),
          ],
        ),
      ),
    );
  }

  String _roleLabel(UserRole? role) {
    switch (role) {
      case UserRole.admin:
        return 'Compte administrateur';
      case UserRole.support:
        return 'Compte support';
      case UserRole.client:
      case UserRole.agent:
      case UserRole.merchant:
      case null:
        return 'Compte backoffice';
    }
  }

  Uri? _resolvedBackofficeUri() {
    final rawUrl = AppConstants.backofficeWebUrl.trim();
    if (rawUrl.isEmpty) return null;

    final baseUri = Uri.tryParse(rawUrl);
    if (baseUri == null || !baseUri.hasScheme || !baseUri.hasAuthority) {
      return null;
    }

    final targetPath = _targetWebPath();
    if (targetPath == null || targetPath.isEmpty) {
      return baseUri;
    }

    final normalizedBase = rawUrl.endsWith('/') ? rawUrl : '$rawUrl/';
    final relativePath = targetPath.startsWith('/')
        ? targetPath.substring(1)
        : targetPath;
    return Uri.parse(normalizedBase).resolve(relativePath);
  }

  String? _targetWebPath() {
    final customPath = widget.webPath?.trim();
    if (customPath != null && customPath.isNotEmpty) {
      return customPath;
    }

    final role = ref.read(authProvider).user?.role;
    switch (role) {
      case UserRole.admin:
        return '/dashboard';
      case UserRole.support:
        return '/users';
      case UserRole.client:
      case UserRole.agent:
      case UserRole.merchant:
      case null:
        return null;
    }
  }

  String? _destinationLabel(UserRole? role) {
    final targetPath = _targetWebPath();
    if (targetPath == null || targetPath.isEmpty) {
      return null;
    }
    switch (targetPath) {
      case '/dashboard':
        return 'au dashboard';
      case '/users':
        return 'a la liste utilisateurs';
      case '/transactions':
        return 'aux transactions';
      case '/agents':
        return 'aux agents';
      case '/merchants':
        return 'aux marchands';
      case '/kyc':
        return 'au suivi KYC';
      case '/audit':
        return 'aux logs d audit';
      case '/disputes':
        return 'aux incidents';
      default:
        if (targetPath.startsWith('/users/')) {
          return 'a la fiche utilisateur';
        }
        if (targetPath.startsWith('/disputes/')) {
          return 'au detail incident';
        }
        return role == UserRole.admin ? 'au dashboard' : 'au backoffice';
    }
  }
}
