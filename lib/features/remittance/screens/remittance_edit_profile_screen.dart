import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../auth/providers/auth_provider.dart';
import '../../../core/widgets/app_widgets.dart';
import '../theme/remittance_theme.dart';
import '../widgets/remittance_widgets.dart';

/// Édition des informations personnelles (nom, prénom).
/// L'email et le téléphone sont en lecture seule (identité KYC / auth).
class RemittanceEditProfileScreen extends ConsumerStatefulWidget {
  const RemittanceEditProfileScreen({super.key});

  @override
  ConsumerState<RemittanceEditProfileScreen> createState() =>
      _RemittanceEditProfileScreenState();
}

class _RemittanceEditProfileScreenState
    extends ConsumerState<RemittanceEditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _firstNameCtrl;
  late final TextEditingController _lastNameCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authProvider).user;
    _firstNameCtrl = TextEditingController(text: user?.firstName ?? '');
    _lastNameCtrl = TextEditingController(text: user?.lastName ?? '');
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final error = await ref.read(authProvider.notifier).updateProfile(
          firstName: _firstNameCtrl.text.trim(),
          lastName: _lastNameCtrl.text.trim(),
        );

    if (!mounted) return;
    setState(() => _saving = false);

    if (error == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profil mis à jour'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      context.pop();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), behavior: SnackBarBehavior.floating),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;

    return Scaffold(
      backgroundColor: RemitColors.background,
      appBar: AppBar(
        backgroundColor: RemitColors.background,
        foregroundColor: RemitColors.textPrimary,
        elevation: 0,
        title: const Text('Modifier mon profil'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppTextField(
                  label: 'Prénom',
                  controller: _firstNameCtrl,
                  prefixIcon: const Icon(Icons.person_outline),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Prénom requis' : null,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'Nom',
                  controller: _lastNameCtrl,
                  prefixIcon: const Icon(Icons.person_outline),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Nom requis' : null,
                ),
                const SizedBox(height: 14),
                // Lecture seule : identité vérifiée / auth
                _ReadOnlyField(
                  label: 'Téléphone',
                  value: user?.phone ?? '—',
                  icon: Icons.phone_outlined,
                ),
                const SizedBox(height: 14),
                _ReadOnlyField(
                  label: 'Email',
                  value: user?.email ?? '—',
                  icon: Icons.email_outlined,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Le téléphone et l\'email ne peuvent pas être modifiés ici. '
                  'Contactez le support si nécessaire.',
                  style:
                      TextStyle(fontSize: 12, color: RemitColors.textSecondary),
                ),
                const SizedBox(height: 28),
                RemitButton(
                  label: 'Enregistrer',
                  icon: Icons.check_rounded,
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

class _ReadOnlyField extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  const _ReadOnlyField(
      {required this.label, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: RemitColors.accentSoft,
        borderRadius: RemitStyle.br,
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: RemitColors.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 11.5, color: RemitColors.textSecondary)),
                const SizedBox(height: 2),
                Text(value,
                    style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: RemitColors.textPrimary)),
              ],
            ),
          ),
          const Icon(Icons.lock_outline_rounded,
              size: 16, color: RemitColors.textHint),
        ],
      ),
    );
  }
}
