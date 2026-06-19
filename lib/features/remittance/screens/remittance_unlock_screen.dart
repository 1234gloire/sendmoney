import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinput/pinput.dart';

import '../../../app/routes.dart';
import '../../../core/services/biometric_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../auth/providers/auth_provider.dart';
import '../data/remittance_auth_store.dart';
import '../theme/remittance_theme.dart';

/// Déverrouillage rapide à l'ouverture de l'app (session déjà valide).
/// Biométrie en priorité, PIN en repli. Le PIN est vérifié contre le serveur.
class RemittanceUnlockScreen extends ConsumerStatefulWidget {
  const RemittanceUnlockScreen({super.key});

  @override
  ConsumerState<RemittanceUnlockScreen> createState() =>
      _RemittanceUnlockScreenState();
}

class _RemittanceUnlockScreenState
    extends ConsumerState<RemittanceUnlockScreen> {
  final _pinCtrl = TextEditingController();
  BiometricAvailability? _bio;
  bool _bioReady = false;
  bool _bioAttempted = false;
  bool _loading = false;
  String? _error;

  String? get _userId => SupabaseService.client.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final uid = _userId;
    final bio = await BiometricService.getAvailability();
    final hasPin = uid != null && await RemittanceAuthStore.hasPin(uid);
    final enabled =
        uid != null && await RemittanceAuthStore.isBiometricEnabled(uid);
    if (!mounted) return;
    setState(() {
      _bio = bio;
      _bioReady = bio.isAvailable && hasPin && enabled;
    });
    if (_bioReady) _tryBiometric();
  }

  Future<void> _tryBiometric() async {
    final uid = _userId;
    if (uid == null || _bioAttempted) return;
    setState(() => _bioAttempted = true);

    final ok = await BiometricService.authenticate(
      reason: 'Déverrouillez DiakMoney avec ${_bio?.displayLabel ?? 'la biométrie'}',
    );
    if (!ok || !mounted) return;

    final pin = await RemittanceAuthStore.getPin(uid);
    if (pin == null || pin.length != 4) return;
    await _verify(pin);
  }

  Future<void> _verify(String pin) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final ok = await ref.read(authProvider.notifier).trustCurrentDeviceWithPin(pin);
    if (!mounted) return;
    if (ok) {
      context.go(AppRoutes.remittanceHome);
      return;
    }
    setState(() {
      _loading = false;
      _pinCtrl.clear();
      _error = 'Code PIN incorrect';
    });
  }

  Future<void> _switchAccount() async {
    await ref.read(authProvider.notifier).logout();
    if (mounted) context.go(AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final firstName = user?.firstName ?? '';
    final pinTheme = PinTheme(
      width: 56,
      height: 60,
      textStyle: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: RemitColors.textPrimary),
      decoration: BoxDecoration(
        color: RemitColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: RemitColors.border),
      ),
    );

    return Scaffold(
      backgroundColor: RemitColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              // Bloc principal centré verticalement
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 84,
                        height: 84,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              RemitColors.gradientStart,
                              RemitColors.gradientEnd
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.lock_rounded,
                            color: Colors.white, size: 38),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        firstName.isEmpty
                            ? 'Bon retour 👋'
                            : 'Bon retour $firstName 👋',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: RemitColors.textPrimary),
                      ),
                      const SizedBox(height: 6),
                      const Text('Entrez votre code PIN pour continuer',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 13,
                              color: RemitColors.textSecondary)),
                      const SizedBox(height: 36),
                      Pinput(
                        controller: _pinCtrl,
                        length: 4,
                        obscureText: true,
                        defaultPinTheme: pinTheme,
                        focusedPinTheme: pinTheme.copyDecorationWith(
                          border:
                              Border.all(color: RemitColors.accent, width: 2),
                        ),
                        onChanged: (_) {
                          if (_error != null) setState(() => _error = null);
                        },
                        onCompleted: _verify,
                      ),
                      // Zone d'état (hauteur réservée pour éviter les sauts)
                      SizedBox(
                        height: 40,
                        child: Center(
                          child: _loading
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: RemitColors.accent),
                                )
                              : (_error != null
                                  ? Text(_error!,
                                      style: const TextStyle(
                                          color: RemitColors.error,
                                          fontSize: 13))
                                  : const SizedBox.shrink()),
                        ),
                      ),
                      if (_bioReady)
                        TextButton.icon(
                          onPressed: _tryBiometric,
                          icon: const Icon(Icons.fingerprint_rounded,
                              color: RemitColors.accent),
                          label: Text(
                            'Utiliser ${_bio?.displayLabel ?? 'la biométrie'}',
                            style: const TextStyle(
                                color: RemitColors.accent,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              // Changement de compte ancré en bas
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextButton(
                  onPressed: _switchAccount,
                  child: const Text('Changer de compte',
                      style: TextStyle(color: RemitColors.textSecondary)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
