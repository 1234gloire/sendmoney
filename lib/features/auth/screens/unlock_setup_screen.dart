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

class UnlockSetupScreen extends ConsumerStatefulWidget {
  const UnlockSetupScreen({super.key});

  @override
  ConsumerState<UnlockSetupScreen> createState() => _UnlockSetupScreenState();
}

class _UnlockSetupScreenState extends ConsumerState<UnlockSetupScreen> {
  String _pin = '';
  bool _isSubmitting = false;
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

  Future<void> _activate() async {
    final authState = ref.read(authProvider);
    final user = authState.user;
    if (user == null) {
      if (!mounted) return;
      context.go(AppRoutes.login);
      return;
    }

    if (_pin.length < 4 || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    final success = await ref
        .read(authProvider.notifier)
        .trustCurrentDeviceWithPin(_pin);

    if (!mounted) return;

    if (!success) {
      setState(() {
        _isSubmitting = false;
        _pin = '';
        _error = ref.read(authProvider).error ?? 'PIN incorrect';
      });
      return;
    }

    await _maybeEnableBiometric(user.id);
    if (!mounted) return;

    context.go(
      defaultRouteForResolvedAuth(
        user,
        requiresKycSubmission: authState.requiresKycSubmission,
      ),
    );
  }

  Future<void> _maybeEnableBiometric(String userId) async {
    final availability = await BiometricService.getAvailability();
    if (!mounted || !availability.isAvailable) return;

    final enabled = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Activer ${availability.displayLabel} ?'),
        content: Text(
          'Vous pourrez ouvrir DiakMoney avec ${availability.displayLabel} au lieu de saisir votre PIN.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Plus tard'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Activer'),
          ),
        ],
      ),
    );
    if (enabled != true || !mounted) return;

    final authenticated = await BiometricService.authenticate(
      reason:
          'Activez le déverrouillage ${availability.displayLabel} pour DiakMoney',
    );
    if (!authenticated) return;

    await StorageService.saveBiometricUnlockPreference(
      userId: userId,
      enabled: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final user = authState.user;

    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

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
                child: const Icon(
                  Icons.lock_clock_outlined,
                  color: AppColors.primary,
                  size: 36,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Activez le déverrouillage PIN',
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Saisissez votre PIN actuel une seule fois pour activer le déverrouillage rapide sur ce téléphone.',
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
                onCompleted: (_) => _activate(),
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
                  onPressed: _pin.length == 4 && !_isSubmitting
                      ? _activate
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Activer maintenant',
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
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
