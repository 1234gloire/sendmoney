import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinput/pinput.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/constants/app_constants.dart';
import '../../../app/routes.dart';
import '../../wallet/providers/wallet_provider.dart';

class MerchantPayScreen extends ConsumerStatefulWidget {
  final String qrData;

  const MerchantPayScreen({super.key, required this.qrData});

  @override
  ConsumerState<MerchantPayScreen> createState() => _MerchantPayScreenState();
}

class _MerchantPayScreenState extends ConsumerState<MerchantPayScreen> {
  final _amountCtrl = TextEditingController();
  String _pin = '';
  bool _isProcessing = false;
  bool _pinStep = false;

  String get _merchantName {
    final parts = widget.qrData.split(':');
    return parts.length >= 3 ? parts[2] : 'Marchand inconnu';
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  void _goToPin() {
    if (_amountCtrl.text.isEmpty || (double.tryParse(_amountCtrl.text) ?? 0) <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Veuillez saisir un montant valide')));
      return;
    }
    setState(() => _pinStep = true);
  }

  Future<void> _pay() async {
    if (_pin.length < 4) return;
    setState(() => _isProcessing = true);
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) {
      setState(() => _isProcessing = false);
      _showSuccess();
    }
  }

  void _showSuccess() {
    final amount = double.tryParse(_amountCtrl.text) ?? 0;
    // ignore: unused_local_variable
    final fee = (amount * AppConstants.merchantPayFeePercent / 100).clamp(AppConstants.minimumFee, double.infinity);
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        padding: const EdgeInsets.all(32),
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 72, height: 72, decoration: const BoxDecoration(color: AppColors.paymentColor, shape: BoxShape.circle), child: const Icon(Icons.check_rounded, color: Colors.white, size: 40)),
            const SizedBox(height: 20),
            const Text('Paiement réussi !', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text('${CurrencyFormatter.format(amount)} payé à\n$_merchantName', textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: AppColors.textSecondary)),
            const SizedBox(height: 32),
            AppButton(label: 'Retour à l\'accueil', onPressed: () {
              ref.read(walletProvider.notifier).loadWallet();
              context.go(AppRoutes.home);
            }),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final walletState = ref.watch(walletProvider);
    final balance = walletState.wallet?.availableBalance ?? 0;
    final amount = double.tryParse(_amountCtrl.text) ?? 0;
    final fee = amount > 0 ? (amount * AppConstants.merchantPayFeePercent / 100).clamp(AppConstants.minimumFee, double.infinity) : 0.0;

    final pinTheme = PinTheme(
      width: 52, height: 56,
      textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border)),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Paiement QR')),
      body: Stack(
        children: [
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.divider)),
                    child: Row(
                      children: [
                        Container(
                          width: 52, height: 52,
                          decoration: BoxDecoration(color: AppColors.paymentColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
                          child: const Icon(Icons.store_outlined, color: AppColors.paymentColor, size: 28),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_merchantName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                              const Text('Marchand vérifié', style: TextStyle(fontSize: 12, color: AppColors.success)),
                            ],
                          ),
                        ),
                        const Icon(Icons.verified_rounded, color: AppColors.success, size: 22),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(12)),
                    child: Row(
                      children: [
                        const Icon(Icons.account_balance_wallet_outlined, color: AppColors.textSecondary, size: 18),
                        const SizedBox(width: 8),
                        const Text('Solde : ', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                        Text(CurrencyFormatter.format(balance), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (!_pinStep) ...[
                    const Text('Montant à payer', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 12),
                    AppTextField(
                      label: 'Montant (FCFA)',
                      hint: 'Ex: 5000',
                      controller: _amountCtrl,
                      keyboardType: TextInputType.number,
                      prefixIcon: const Icon(Icons.attach_money_rounded, color: AppColors.textHint),
                      onChanged: (_) => setState(() {}),
                    ),
                    if (amount > 0) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(10)),
                        child: Column(
                          children: [
                            _feeRow('Montant', CurrencyFormatter.format(amount)),
                            const SizedBox(height: 4),
                            _feeRow('Frais (${AppConstants.merchantPayFeePercent}%)', CurrencyFormatter.format(fee), color: AppColors.textSecondary),
                            const Divider(height: 14),
                            _feeRow('Total', CurrencyFormatter.format(amount + fee), bold: true),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 32),
                    AppButton(label: 'Payer', onPressed: _goToPin, color: AppColors.paymentColor, icon: Icons.payment_rounded),
                  ] else ...[
                    const Text('Confirmez avec votre PIN', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text('Paiement de ${CurrencyFormatter.format(amount)} à $_merchantName', style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                    const SizedBox(height: 32),
                    Center(
                      child: Pinput(
                        length: 4,
                        obscureText: true,
                        defaultPinTheme: pinTheme,
                        focusedPinTheme: pinTheme.copyDecorationWith(border: Border.all(color: AppColors.primary, width: 2)),
                        onChanged: (v) => setState(() => _pin = v),
                        onCompleted: (_) => _pay(),
                      ),
                    ),
                    const SizedBox(height: 32),
                    AppButton(label: 'Confirmer le paiement', onPressed: _pin.length == 4 ? _pay : null, isLoading: _isProcessing, color: AppColors.paymentColor),
                    const SizedBox(height: 12),
                    AppButton(label: 'Modifier le montant', onPressed: () => setState(() { _pinStep = false; _pin = ''; }), isOutlined: true),
                  ],
                ],
              ),
            ),
          ),
          if (_isProcessing) const LoadingOverlay(message: 'Paiement en cours...'),
        ],
      ),
    );
  }

  Widget _feeRow(String label, String value, {Color? color, bool bold = false}) {
    final style = TextStyle(fontSize: 13, color: color ?? AppColors.textPrimary, fontWeight: bold ? FontWeight.w700 : FontWeight.w400);
    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(label, style: style), Text(value, style: style)]);
  }
}
