import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinput/pinput.dart';

import '../../../core/services/biometric_service.dart';
import '../../../core/services/supabase_service.dart';
import '../data/remittance_auth_store.dart';
import '../theme/remittance_theme.dart';

/// Réglage de la méthode de confirmation des envois (biométrie + PIN).
class RemittanceSecurityScreen extends ConsumerStatefulWidget {
  const RemittanceSecurityScreen({super.key});

  @override
  ConsumerState<RemittanceSecurityScreen> createState() =>
      _RemittanceSecurityScreenState();
}

class _RemittanceSecurityScreenState
    extends ConsumerState<RemittanceSecurityScreen> {
  BiometricAvailability? _bio;
  bool _bioEnabled = false;
  bool _hasStoredPin = false;
  bool _loading = true;

  String? get _userId => SupabaseService.client.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = _userId;
    final bio = await BiometricService.getAvailability();
    final enabled =
        uid != null && await RemittanceAuthStore.isBiometricEnabled(uid);
    final hasPin = uid != null && await RemittanceAuthStore.hasPin(uid);
    if (!mounted) return;
    setState(() {
      _bio = bio;
      _bioEnabled = enabled;
      _hasStoredPin = hasPin;
      _loading = false;
    });
  }

  Future<void> _toggleBiometric(bool value) async {
    final uid = _userId;
    if (uid == null) return;

    if (!value) {
      // Désactivation : on efface le PIN mémorisé.
      await RemittanceAuthStore.clear(uid);
      await _load();
      return;
    }

    // Activation : vérifier la biométrie, puis demander le PIN à mémoriser.
    final bio = _bio;
    if (bio == null || !bio.isAvailable) {
      _snack('Biométrie non disponible sur cet appareil');
      return;
    }
    final ok = await BiometricService.authenticate(
      reason: 'Activer ${bio.displayLabel} pour vos envois',
    );
    if (!ok || !mounted) return;

    final pin = await _askPin();
    if (pin == null || pin.length != 4 || !mounted) return;

    await RemittanceAuthStore.savePin(userId: uid, pin: pin);
    await RemittanceAuthStore.setBiometricEnabled(userId: uid, enabled: true);
    await _load();
    if (mounted) _snack('${bio.displayLabel} activé');
  }

  /// Demande le PIN à mémoriser pour la biométrie.
  Future<String?> _askPin() async {
    String pin = '';
    return showDialog<String>(
      context: context,
      builder: (ctx) {
        final theme = PinTheme(
          width: 48,
          height: 54,
          textStyle: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: RemitColors.textPrimary),
          decoration: BoxDecoration(
            color: RemitColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: RemitColors.border),
          ),
        );
        return AlertDialog(
          title: const Text('Confirmez votre PIN'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Saisissez votre PIN de transfert. Il sera mémorisé de façon '
                'sécurisée et déverrouillé par votre biométrie.',
                style: TextStyle(fontSize: 13, color: RemitColors.textSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Pinput(
                length: 4,
                obscureText: true,
                defaultPinTheme: theme,
                onChanged: (v) => pin = v,
                onCompleted: (v) => Navigator.of(ctx).pop(v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Annuler'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(pin),
              child: const Text('Valider'),
            ),
          ],
        );
      },
    );
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bio = _bio;
    final bioLabel = bio?.displayLabel ?? 'Biométrie';
    final bioAvailable = bio?.isAvailable ?? false;

    return Scaffold(
      backgroundColor: RemitColors.background,
      appBar: AppBar(
        backgroundColor: RemitColors.background,
        foregroundColor: RemitColors.textPrimary,
        elevation: 0,
        title: const Text('Méthode de confirmation'),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: RemitColors.accent))
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: RemitColors.accentSoft,
                    borderRadius: RemitStyle.br,
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline_rounded,
                          color: RemitColors.accent, size: 20),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Le PIN reste toujours utilisable pour confirmer un '
                          'envoi, même si la biométrie est activée.',
                          style: TextStyle(
                              fontSize: 12.5,
                              color: RemitColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  decoration: BoxDecoration(
                    color: RemitColors.surface,
                    borderRadius: RemitStyle.br,
                    border: Border.all(color: RemitColors.border),
                  ),
                  child: SwitchListTile(
                    activeThumbColor: RemitColors.accent,
                    secondary: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: RemitColors.accent.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(Icons.fingerprint_rounded,
                          color: RemitColors.accent, size: 20),
                    ),
                    title: Text('Confirmer avec $bioLabel'),
                    subtitle: Text(
                      bioAvailable
                          ? (_bioEnabled && _hasStoredPin
                              ? 'Activé'
                              : 'Désactivé')
                          : 'Non disponible sur cet appareil',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    value: _bioEnabled && _hasStoredPin,
                    onChanged: bioAvailable ? _toggleBiometric : null,
                  ),
                ),
              ],
            ),
    );
  }
}
