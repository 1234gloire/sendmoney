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

class CreatePinScreen extends ConsumerStatefulWidget {
  final bool showKycOnboarding;

  const CreatePinScreen({super.key, this.showKycOnboarding = false});

  @override
  ConsumerState<CreatePinScreen> createState() => _CreatePinScreenState();
}

class _CreatePinScreenState extends ConsumerState<CreatePinScreen> {
  String _pin = '';
  bool _isConfirming = false;

  final defaultPinTheme = PinTheme(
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

  void _onPinComplete(String value) {
    if (!_isConfirming) {
      setState(() {
        _pin = value;
        _isConfirming = true;
      });
    } else {
      if (_pin == value) {
        _savePin();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Les PIN ne correspondent pas'),
            backgroundColor: AppColors.error,
          ),
        );
        setState(() {
          _isConfirming = false;
          _pin = '';
        });
      }
    }
  }

  Future<void> _savePin() async {
    final ok = await ref.read(authProvider.notifier).savePin(_pin);
    if (!mounted) return;
    if (!ok) {
      final error =
          ref.read(authProvider).error ?? 'Impossible de configurer le PIN';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AppColors.error),
      );
      return;
    }

    final userId = ref.read(authProvider).user?.id;
    if (!mounted) return;

    // Proposer la biométrie si disponible
    final availability = await BiometricService.getAvailability();
    if (!mounted) return;

    if (availability.isAvailable && userId != null) {
      final enabled = await _showBiometricPrompt(availability.displayLabel);
      if (!mounted) return;
      if (enabled) {
        final authenticated = await BiometricService.authenticate(
          reason:
              'Activez le déverrouillage ${availability.displayLabel} pour SendMoney',
        );
        if (authenticated) {
          await StorageService.saveBiometricUnlockPreference(
            userId: userId,
            enabled: true,
          );
        }
      }
    }

    if (!mounted) return;
    final authState = ref.read(authProvider);
    context.go(
      defaultRouteForResolvedAuth(
        authState.user,
        requiresKycSubmission:
            authState.requiresKycSubmission || widget.showKycOnboarding,
      ),
    );
  }

  Future<bool> _showBiometricPrompt(String label) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      isDismissible: false,
      enableDrag: false,
      builder: (_) => _BiometricPromptSheet(label: label),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 40),
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.pin_outlined,
                  size: 36,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                _isConfirming ? 'Confirmer le PIN' : 'Créer votre PIN',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _isConfirming
                    ? 'Saisissez à nouveau votre PIN pour confirmer'
                    : 'Ce PIN sécurise vos transactions. Ne le partagez jamais.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 48),
              Pinput(
                key: ValueKey(_isConfirming),
                length: 4,
                obscureText: true,
                defaultPinTheme: defaultPinTheme,
                focusedPinTheme: defaultPinTheme.copyDecorationWith(
                  border: Border.all(color: AppColors.primary, width: 2),
                ),
                onCompleted: _onPinComplete,
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 40),
              if (_isConfirming)
                TextButton(
                  onPressed: () => setState(() {
                    _isConfirming = false;
                    _pin = '';
                  }),
                  child: const Text(
                    'Modifier le PIN',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _isConfirming
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 10,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    _isConfirming
                        ? Icons.radio_button_unchecked
                        : Icons.radio_button_checked,
                    size: 10,
                    color: AppColors.border,
                  ),
                ],
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Biometric Onboarding Prompt ─────────────────────────────────────────────

class _BiometricPromptSheet extends StatelessWidget {
  final String label;
  const _BiometricPromptSheet({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 28),
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.fingerprint_rounded,
              size: 38,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Activer le déverrouillage\n$label ?',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Ouvrez SendMoney plus vite sans saisir votre PIN à chaque fois.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.fingerprint_rounded),
              label: Text('Activer $label'),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text(
                'Pas maintenant',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
