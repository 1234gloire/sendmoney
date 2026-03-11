import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/constants/app_constants.dart';
import '../../wallet/providers/wallet_provider.dart';

class CashOutScreen extends ConsumerStatefulWidget {
  const CashOutScreen({super.key});

  @override
  ConsumerState<CashOutScreen> createState() => _CashOutScreenState();
}

class _CashOutScreenState extends ConsumerState<CashOutScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  bool _isProcessing = false;
  bool _codeGenerated = false;
  String _withdrawalCode = '';
  int _secondsLeft = AppConstants.withdrawalCodeExpiryMinutes * 60;
  bool _codeExpired = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _generateCode() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isProcessing = true);
    await Future.delayed(const Duration(seconds: 1));
    if (mounted) {
      setState(() {
        _isProcessing = false;
        _codeGenerated = true;
        _withdrawalCode = '483921';
        _secondsLeft = AppConstants.withdrawalCodeExpiryMinutes * 60;
        _codeExpired = false;
      });
      _startCountdown();
    }
  }

  void _startCountdown() {
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 1));
      if (!mounted) return false;
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) {
        setState(() => _codeExpired = true);
        return false;
      }
      return true;
    });
  }

  String get _formattedTime {
    final m = (_secondsLeft ~/ 60).toString().padLeft(2, '0');
    final s = (_secondsLeft % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final walletState = ref.watch(walletProvider);
    final balance = walletState.wallet?.availableBalance ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Retrait (Cash-out)')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: _codeGenerated ? _buildCodeView() : _buildForm(balance),
        ),
      ),
    );
  }

  Widget _buildForm(double balance) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.withdrawColor.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.withdrawColor.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.account_balance_wallet_outlined, color: AppColors.withdrawColor, size: 20),
                const SizedBox(width: 10),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Solde disponible', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  Text(CurrencyFormatter.format(balance), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 28),
          const Text('Montant à retirer', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          AppTextField(
            label: 'Montant (FCFA)',
            hint: 'Ex: 20000',
            controller: _amountCtrl,
            keyboardType: TextInputType.number,
            prefixIcon: const Icon(Icons.attach_money_rounded, color: AppColors.textHint),
            validator: (v) => Validators.amount(v, min: 500, max: balance),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(10)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Frais de retrait (1.5%)', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                Text(
                  _amountCtrl.text.isNotEmpty
                      ? CurrencyFormatter.format((double.tryParse(_amountCtrl.text) ?? 0) * AppConstants.withdrawalFeePercent / 100)
                      : '- FCFA',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Un code de retrait valable ${AppConstants.withdrawalCodeExpiryMinutes} minutes sera généré. Présentez-le à l\'agent.',
            style: TextStyle(fontSize: 12, color: AppColors.textHint),
          ),
          const SizedBox(height: 32),
          AppButton(
            label: 'Générer le code de retrait',
            onPressed: _generateCode,
            isLoading: _isProcessing,
            color: AppColors.withdrawColor,
            icon: Icons.generating_tokens_rounded,
          ),
        ],
      ),
    );
  }

  Widget _buildCodeView() {
    return Column(
      children: [
        const SizedBox(height: 20),
        Container(
          width: 72, height: 72,
          decoration: BoxDecoration(color: AppColors.withdrawColor.withValues(alpha: 0.1), shape: BoxShape.circle),
          child: Icon(_codeExpired ? Icons.timer_off_outlined : Icons.lock_open_outlined, size: 36, color: AppColors.withdrawColor),
        ),
        const SizedBox(height: 20),
        Text(_codeExpired ? 'Code expiré' : 'Code de retrait', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(
          _codeExpired ? 'Veuillez générer un nouveau code' : 'Présentez ce code à l\'agent',
          style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 32),
        if (!_codeExpired) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            decoration: BoxDecoration(
              color: AppColors.withdrawColor.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.withdrawColor.withValues(alpha: 0.3), width: 2),
            ),
            child: Text(
              _withdrawalCode.split('').join('  '),
              style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, letterSpacing: 4, color: AppColors.textPrimary),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.timer_outlined, size: 18, color: AppColors.warning),
              const SizedBox(width: 6),
              Text('Expire dans $_formattedTime', style: const TextStyle(fontSize: 14, color: AppColors.warning, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 12),
          Text('Montant : ${CurrencyFormatter.format(double.tryParse(_amountCtrl.text) ?? 0)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 40),
        ],
        AppButton(
          label: _codeExpired ? 'Générer un nouveau code' : 'Annuler',
          onPressed: () => setState(() { _codeGenerated = false; _codeExpired = false; }),
          isOutlined: !_codeExpired,
          color: _codeExpired ? AppColors.withdrawColor : null,
        ),
      ],
    );
  }
}
