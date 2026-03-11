import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/utils/formatters.dart';
import '../../../app/routes.dart';
import '../../wallet/providers/wallet_provider.dart';

class CashInScreen extends ConsumerStatefulWidget {
  const CashInScreen({super.key});

  @override
  ConsumerState<CashInScreen> createState() => _CashInScreenState();
}

class _CashInScreenState extends ConsumerState<CashInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  bool _isProcessing = false;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isProcessing = true);
    await Future.delayed(const Duration(seconds: 2));
    if (mounted) {
      setState(() => _isProcessing = false);
      _showSuccess();
    }
  }

  void _showSuccess() {
    final amount = double.parse(_amountCtrl.text);
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => _buildSuccessSheet(amount),
    );
  }

  Widget _buildSuccessSheet(double amount) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 72, height: 72, decoration: const BoxDecoration(color: AppColors.depositColor, shape: BoxShape.circle), child: const Icon(Icons.check_rounded, color: Colors.white, size: 40)),
          const SizedBox(height: 20),
          const Text('Dépôt effectué !', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('${CurrencyFormatter.format(amount)} crédité sur le compte\n${_phoneCtrl.text}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: AppColors.textSecondary)),
          const SizedBox(height: 32),
          AppButton(label: 'Retour à l\'accueil', onPressed: () {
            ref.read(walletProvider.notifier).loadWallet();
            context.go(AppRoutes.home);
          }),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dépôt (Cash-in)')),
      body: Stack(
        children: [
          SafeArea(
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
                        color: AppColors.depositColor.withValues(alpha: 0.07),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.depositColor.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline_rounded, color: AppColors.depositColor, size: 20),
                          const SizedBox(width: 10),
                          const Expanded(child: Text('Le wallet du client sera crédité immédiatement après confirmation.', style: TextStyle(fontSize: 13, color: AppColors.textSecondary))),
                        ],
                      ),
                    ),
                    const SizedBox(height: 28),
                    const Text('Informations du client', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 12),
                    AppTextField(
                      label: 'Numéro de téléphone du client',
                      hint: '+242 XX XXX XXXX',
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      prefixIcon: const Icon(Icons.person_outline, color: AppColors.textHint),
                      validator: Validators.phone,
                    ),
                    const SizedBox(height: 16),
                    AppTextField(
                      label: 'Montant à déposer (FCFA)',
                      hint: 'Ex: 25000',
                      controller: _amountCtrl,
                      keyboardType: TextInputType.number,
                      prefixIcon: const Icon(Icons.attach_money_rounded, color: AppColors.textHint),
                      validator: (v) => Validators.amount(v, min: 500),
                    ),
                    const SizedBox(height: 32),
                    AppButton(
                      label: 'Effectuer le dépôt',
                      onPressed: _confirm,
                      isLoading: _isProcessing,
                      color: AppColors.depositColor,
                      icon: Icons.add_circle_outline_rounded,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_isProcessing) const LoadingOverlay(message: 'Dépôt en cours...'),
        ],
      ),
    );
  }
}
