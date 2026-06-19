import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../providers/auth_provider.dart';

/// Complétion de profil après une connexion Google (téléphone manquant).
/// Le numéro est requis pour les transferts (mobile money + KYC).
class CompleteProfileScreen extends ConsumerStatefulWidget {
  const CompleteProfileScreen({super.key});

  @override
  ConsumerState<CompleteProfileScreen> createState() =>
      _CompleteProfileScreenState();
}

class _CompleteProfileScreenState
    extends ConsumerState<CompleteProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    final userId = SupabaseService.client.auth.currentUser?.id;
    if (userId == null) {
      setState(() {
        _saving = false;
        _error = 'Session expirée';
      });
      return;
    }

    try {
      await SupabaseService.client
          .from('profiles')
          .update({'phone': _phoneCtrl.text.trim()})
          .eq('id', userId);
      await ref.read(authProvider.notifier).refreshAuthenticatedProfile();
      if (!mounted) return;
      // Enchaîne sur la création du PIN.
      context.go(AppRoutes.createPin);
    } catch (_) {
      setState(() {
        _saving = false;
        _error = 'Impossible d\'enregistrer le numéro. Réessayez.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: const Text('Finaliser votre compte'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                const Text(
                  'Encore une étape',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Ajoutez votre numéro de téléphone pour pouvoir envoyer '
                  'et recevoir de l\'argent. Il est requis pour le mobile money '
                  'et la vérification de votre identité.',
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 28),
                AppTextField(
                  label: 'Numéro de téléphone (avec indicatif)',
                  hint: 'Ex: 221770000000',
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  prefixIcon: const Icon(Icons.phone_outlined,
                      color: AppColors.textHint),
                  validator: (v) {
                    final cleaned = (v ?? '').replaceAll(RegExp(r'\s+'), '');
                    if (cleaned.isEmpty) return 'Numéro requis';
                    if (!RegExp(r'^\d{8,15}$').hasMatch(cleaned)) {
                      return 'Numéro invalide (chiffres, indicatif inclus)';
                    }
                    return null;
                  },
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Text(_error!,
                      style: const TextStyle(
                          color: AppColors.error, fontSize: 13)),
                ],
                const SizedBox(height: 28),
                AppButton(
                  label: 'Continuer',
                  icon: Icons.arrow_forward_rounded,
                  isLoading: _saving,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
