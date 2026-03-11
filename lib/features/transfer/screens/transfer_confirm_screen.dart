import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinput/pinput.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/utils/formatters.dart';
import '../../../app/routes.dart';
import '../../wallet/providers/wallet_provider.dart';

class TransferConfirmScreen extends ConsumerStatefulWidget {
  final String phone;
  final double amount;
  final double fee;
  final String? description;

  const TransferConfirmScreen({
    super.key,
    required this.phone,
    required this.amount,
    required this.fee,
    this.description,
  });

  @override
  ConsumerState<TransferConfirmScreen> createState() => _TransferConfirmScreenState();
}

class _TransferConfirmScreenState extends ConsumerState<TransferConfirmScreen> {
  bool _isProcessing = false;
  String _pin = '';

  Future<void> _confirm() async {
    if (_pin.length < 4) return;
    setState(() => _isProcessing = true);
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) {
      setState(() => _isProcessing = false);
      _showSuccessSheet();
    }
  }

  void _showSuccessSheet() {
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => _SuccessSheet(
        amount: widget.amount,
        phone: widget.phone,
        onDone: () {
          ref.read(walletProvider.notifier).loadWallet();
          context.go(AppRoutes.home);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.amount + widget.fee;
    final pinTheme = PinTheme(
      width: 52, height: 56,
      textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border)),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Confirmer le transfert')),
      body: Stack(
        children: [
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.divider)),
                    child: Column(
                      children: [
                        const CircleAvatar(radius: 30, backgroundColor: AppColors.transferColor, child: Icon(Icons.person, color: Colors.white, size: 30)),
                        const SizedBox(height: 12),
                        Text(widget.phone, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        const Text('Bénéficiaire', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.divider)),
                    child: Column(
                      children: [
                        _row('Montant', CurrencyFormatter.format(widget.amount)),
                        const Divider(height: 20),
                        _row('Frais', CurrencyFormatter.format(widget.fee), valueColor: AppColors.textSecondary),
                        const Divider(height: 20),
                        _row('Total débité', CurrencyFormatter.format(total), bold: true),
                        if (widget.description != null && widget.description!.isNotEmpty) ...[
                          const Divider(height: 20),
                          _row('Motif', widget.description!),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  const Text('Entrez votre PIN pour confirmer', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  const Text('Votre code PIN à 4 chiffres', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                  const SizedBox(height: 20),
                  Pinput(
                    length: 4,
                    obscureText: true,
                    defaultPinTheme: pinTheme,
                    focusedPinTheme: pinTheme.copyDecorationWith(border: Border.all(color: AppColors.primary, width: 2)),
                    onChanged: (v) => setState(() => _pin = v),
                    onCompleted: (_) => _confirm(),
                  ),
                  const SizedBox(height: 32),
                  AppButton(
                    label: 'Confirmer le transfert',
                    onPressed: _pin.length == 4 ? _confirm : null,
                    isLoading: _isProcessing,
                    icon: Icons.check_circle_outline_rounded,
                  ),
                ],
              ),
            ),
          ),
          if (_isProcessing) const LoadingOverlay(message: 'Transfert en cours...'),
        ],
      ),
    );
  }

  Widget _row(String label, String value, {Color? valueColor, bool bold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 14, color: AppColors.textSecondary)),
        Text(value, style: TextStyle(fontSize: 14, fontWeight: bold ? FontWeight.w700 : FontWeight.w600, color: valueColor ?? AppColors.textPrimary)),
      ],
    );
  }
}

class _SuccessSheet extends StatelessWidget {
  final double amount;
  final String phone;
  final VoidCallback onDone;

  const _SuccessSheet({required this.amount, required this.phone, required this.onDone});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72, height: 72,
            decoration: const BoxDecoration(color: AppColors.success, shape: BoxShape.circle),
            child: const Icon(Icons.check_rounded, color: Colors.white, size: 40),
          ),
          const SizedBox(height: 20),
          const Text('Transfert réussi !', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            '${CurrencyFormatter.format(amount)} envoyé à\n$phone',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 32),
          AppButton(label: 'Retour à l\'accueil', onPressed: onDone),
          const SizedBox(height: 12),
          AppButton(label: 'Voir le reçu', onPressed: onDone, isOutlined: true),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
