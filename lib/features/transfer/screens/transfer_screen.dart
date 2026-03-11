import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/constants/app_constants.dart';
import '../../../app/routes.dart';
import '../../wallet/providers/wallet_provider.dart';

class TransferScreen extends ConsumerStatefulWidget {
  const TransferScreen({super.key});

  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _next() {
    if (!_formKey.currentState!.validate()) return;
    final amount = double.parse(_amountCtrl.text.replaceAll(' ', ''));
    final fee = (amount * AppConstants.transferFeePercent / 100).clamp(AppConstants.minimumFee, double.infinity);
    context.push(AppRoutes.transferConfirm, extra: {
      'phone': _phoneCtrl.text.trim(),
      'amount': amount,
      'fee': fee,
      'description': _descCtrl.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final walletState = ref.watch(walletProvider);
    final balance = walletState.wallet?.availableBalance ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Envoyer de l\'argent')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.transferColor.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.transferColor.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.account_balance_wallet_outlined, color: AppColors.transferColor, size: 20),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Solde disponible', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                          Text(CurrencyFormatter.format(balance), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                const Text('Destinataire', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                AppTextField(
                  label: 'Numéro de téléphone',
                  hint: '+242 XX XXX XXXX',
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  prefixIcon: const Icon(Icons.person_outline, color: AppColors.textHint),
                  validator: Validators.phone,
                ),
                const SizedBox(height: 24),
                const Text('Montant', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                AppTextField(
                  label: 'Montant (FCFA)',
                  hint: 'Ex: 10000',
                  controller: _amountCtrl,
                  keyboardType: TextInputType.number,
                  prefixIcon: const Icon(Icons.attach_money_rounded, color: AppColors.textHint),
                  validator: (v) => Validators.amount(v, min: 100, max: AppConstants.tier1MaxTransaction),
                  onChanged: (_) => setState(() {}),
                ),
                if (_amountCtrl.text.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _buildFeePreview(),
                ],
                const SizedBox(height: 24),
                AppTextField(
                  label: 'Motif (optionnel)',
                  hint: 'Ex: Remboursement, cadeau...',
                  controller: _descCtrl,
                  prefixIcon: const Icon(Icons.notes_outlined, color: AppColors.textHint),
                ),
                const SizedBox(height: 32),
                AppButton(label: 'Continuer', onPressed: _next, icon: Icons.arrow_forward_rounded),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFeePreview() {
    final amount = double.tryParse(_amountCtrl.text.replaceAll(' ', '')) ?? 0;
    if (amount <= 0) return const SizedBox.shrink();
    final fee = (amount * AppConstants.transferFeePercent / 100).clamp(AppConstants.minimumFee, double.infinity);
    final total = amount + fee;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(10)),
      child: Column(
        children: [
          _feeRow('Montant', CurrencyFormatter.format(amount)),
          const SizedBox(height: 4),
          _feeRow('Frais (${AppConstants.transferFeePercent}%)', CurrencyFormatter.format(fee), color: AppColors.textSecondary),
          const Divider(height: 16),
          _feeRow('Total débité', CurrencyFormatter.format(total), bold: true),
        ],
      ),
    );
  }

  Widget _feeRow(String label, String value, {Color? color, bool bold = false}) {
    final style = TextStyle(fontSize: 13, color: color ?? AppColors.textPrimary, fontWeight: bold ? FontWeight.w700 : FontWeight.w400);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [Text(label, style: style), Text(value, style: style)],
    );
  }
}
