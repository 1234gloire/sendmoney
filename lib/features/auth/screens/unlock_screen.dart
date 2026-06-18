import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pinput/pinput.dart';

import '../../../app/routes.dart';
import '../../../core/services/biometric_service.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/auth_provider.dart';

class UnlockScreen extends ConsumerStatefulWidget {
  const UnlockScreen({super.key});

  @override
  ConsumerState<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends ConsumerState<UnlockScreen> {
  String _pin = '';
  bool _isUnlocking = false;
  bool _isBiometricEnabled = false;
  bool _isBiometricAvailable = false;
  String _biometricLabel = 'Biométrie';
  bool _didAutoPromptBiometric = false;
  String? _error;

  late final PinTheme _pinTheme = PinTheme(
    width: 56,
    height: 60,
    textStyle: GoogleFonts.poppins(
      fontSize: 24,
      fontWeight: FontWeight.w700,
      color: AppColors.textPrimary,
    ),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.border),
    ),
  );

  @override
  void initState() {
    super.initState();
    unawaited(_loadBiometricState());
  }

  Future<void> _loadBiometricState() async {
    final user = ref.read(authProvider).user;
    if (user == null) return;

    final availability = await BiometricService.getAvailability();
    final enabled =
        availability.isAvailable &&
        await StorageService.isBiometricUnlockEnabled(user.id);

    if (!mounted) return;
    setState(() {
      _isBiometricAvailable = availability.isAvailable;
      _isBiometricEnabled = enabled;
      _biometricLabel = availability.displayLabel;
    });

    if (enabled && !_didAutoPromptBiometric) {
      _didAutoPromptBiometric = true;
      unawaited(_unlockWithBiometric());
    }
  }

  Future<void> _unlock() async {
    final authState = ref.read(authProvider);
    final user = authState.user;
    if (user == null) {
      if (!mounted) return;
      context.go(AppRoutes.login);
      return;
    }

    if (_pin.length < 4 || _isUnlocking) return;

    setState(() {
      _isUnlocking = true;
      _error = null;
    });

    final isValid = await StorageService.verifyTrustedDevicePin(
      userId: user.id,
      pin: _pin,
    );

    if (!mounted) return;

    if (!isValid) {
      setState(() {
        _isUnlocking = false;
        _pin = '';
        _error = 'PIN incorrect';
      });
      return;
    }

    context.go(
      defaultRouteForResolvedAuth(
        user,
        requiresKycSubmission: authState.requiresKycSubmission,
      ),
    );
  }

  Future<void> _unlockWithBiometric() async {
    if (_isUnlocking || !_isBiometricEnabled) return;

    final authState = ref.read(authProvider);
    final user = authState.user;
    if (user == null) {
      if (!mounted) return;
      context.go(AppRoutes.login);
      return;
    }

    setState(() {
      _isUnlocking = true;
      _error = null;
    });

    final success = await BiometricService.authenticate(
      reason: 'Déverrouillez DiakMoney avec $_biometricLabel',
    );

    if (!mounted) return;

    if (!success) {
      setState(() => _isUnlocking = false);
      return;
    }

    context.go(
      defaultRouteForResolvedAuth(
        user,
        requiresKycSubmission: authState.requiresKycSubmission,
      ),
    );
  }

  Future<void> _switchAccount() async {
    await ref.read(authProvider.notifier).logout();
    if (!mounted) return;
    context.go(AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final user = authState.user;

    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final firstName = user.firstName.trim().isNotEmpty
        ? user.firstName.trim()
        : 'Utilisateur';

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  firstName[0].toUpperCase(),
                  style: GoogleFonts.poppins(
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Bon retour, $firstName',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Déverrouillez l’application avec votre code PIN.',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 36),
              Pinput(
                length: 4,
                obscureText: true,
                defaultPinTheme: _pinTheme,
                focusedPinTheme: _pinTheme.copyDecorationWith(
                  border: Border.all(color: AppColors.primary, width: 2),
                ),
                errorPinTheme: _pinTheme.copyDecorationWith(
                  border: Border.all(color: AppColors.error, width: 2),
                ),
                keyboardType: TextInputType.number,
                onChanged: (value) {
                  if (_error != null) {
                    setState(() => _error = null);
                  }
                  _pin = value;
                },
                onCompleted: (_) => _unlock(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(
                  _error!,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: AppColors.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _pin.length == 4 && !_isUnlocking ? _unlock : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  child: _isUnlocking
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Déverrouiller',
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
              if (_isBiometricAvailable && _isBiometricEnabled) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _isUnlocking ? null : _unlockWithBiometric,
                    icon: const Icon(Icons.fingerprint_rounded),
                    label: Text('Utiliser $_biometricLabel'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(color: AppColors.primary),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TextButton(
                onPressed: _isUnlocking ? null : _switchAccount,
                child: Text(
                  'Se connecter avec un autre compte',
                  style: GoogleFonts.poppins(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}
