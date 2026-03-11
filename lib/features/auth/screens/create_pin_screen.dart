import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pinput/pinput.dart';
import '../../../core/theme/app_colors.dart';
import '../../../app/routes.dart';
import '../providers/auth_provider.dart';

class CreatePinScreen extends ConsumerStatefulWidget {
  const CreatePinScreen({super.key});

  @override
  ConsumerState<CreatePinScreen> createState() => _CreatePinScreenState();
}

class _CreatePinScreenState extends ConsumerState<CreatePinScreen> {
  String _pin = '';
  // ignore: unused_field
  String _confirmPin = '';
  bool _isConfirming = false;

  final defaultPinTheme = PinTheme(
    width: 56,
    height: 60,
    textStyle: GoogleFonts.poppins(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.border),
    ),
  );

  void _onPinComplete(String value) {
    if (!_isConfirming) {
      setState(() { _pin = value; _isConfirming = true; });
    } else {
      setState(() => _confirmPin = value);
      if (_pin == value) {
        _savePin();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Les PIN ne correspondent pas'), backgroundColor: AppColors.error),
        );
        setState(() { _isConfirming = false; _pin = ''; _confirmPin = ''; });
      }
    }
  }

  Future<void> _savePin() async {
    await ref.read(authProvider.notifier).savePin(_pin);
    if (mounted) context.go(AppRoutes.home);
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
                width: 72, height: 72,
                decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), shape: BoxShape.circle),
                child: const Icon(Icons.pin_outlined, size: 36, color: AppColors.primary),
              ),
              const SizedBox(height: 24),
              Text(
                _isConfirming ? 'Confirmer le PIN' : 'Créer votre PIN',
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                _isConfirming
                    ? 'Saisissez à nouveau votre PIN pour confirmer'
                    : 'Ce PIN sécurise vos transactions. Ne le partagez jamais.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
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
                  onPressed: () => setState(() { _isConfirming = false; _pin = ''; }),
                  child: const Text('Modifier le PIN', style: TextStyle(color: AppColors.textSecondary)),
                ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(_isConfirming ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 10, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Icon(_isConfirming ? Icons.radio_button_unchecked : Icons.radio_button_checked, size: 10, color: AppColors.border),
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
