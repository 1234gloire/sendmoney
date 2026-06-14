import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/services/transaction_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../../wallet/providers/wallet_provider.dart';
import '../providers/agent_provider.dart';

class AgentCommissionScreen extends ConsumerWidget {
  const AgentCommissionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final agentState = ref.watch(agentProvider);
    final agent = agentState.agent;

    return Scaffold(
      appBar: AppBar(title: const Text('Mes commissions')),
      body: agentState.isLoading
          ? const Center(child: CircularProgressIndicator())
          : agent == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  agentState.error ?? 'Fiche agent introuvable',
                  style:
                      const TextStyle(color: AppColors.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : _CommissionBody(agent: agent),
    );
  }
}

class _CommissionBody extends ConsumerWidget {
  final AgentModel agent;
  const _CommissionBody({required this.agent});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // ── Balance card ──────────────────────────────────────────────────
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.walletGradientStart,
                AppColors.walletGradientEnd,
              ],
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.18),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.account_balance_wallet_outlined,
                    color: Colors.white70,
                    size: 18,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Commission cumulee',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                CurrencyFormatter.format(agent.commissionBalance),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Taux : ${agent.commissionRate.toStringAsFixed(1)}% par operation',
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // ── Withdraw button ───────────────────────────────────────────────
        AppButton(
          label: 'Retirer vers mon wallet',
          icon: Icons.arrow_downward_rounded,
          onPressed: agent.commissionBalance < AppConstants.minimumFee
              ? null
              : () => _showWithdrawSheet(context, ref, agent),
        ),

        if (agent.commissionBalance < AppConstants.minimumFee) ...[
          const SizedBox(height: 10),
          Text(
            'Minimum de retrait : ${CurrencyFormatter.format(AppConstants.minimumFee)}',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textHint,
            ),
            textAlign: TextAlign.center,
          ),
        ],

        const SizedBox(height: 32),

        // ── Info card ─────────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.15),
            ),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline_rounded, color: AppColors.primary, size: 20),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Les commissions sont creditees apres chaque operation de depot ou retrait effectuee par vos clients. Le retrait transfere le montant vers votre wallet principal.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showWithdrawSheet(
    BuildContext context,
    WidgetRef ref,
    AgentModel agent,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _WithdrawSheet(agent: agent),
    );
  }
}

// ─── Withdraw Bottom Sheet ────────────────────────────────────────────────────

class _WithdrawSheet extends ConsumerStatefulWidget {
  final AgentModel agent;
  const _WithdrawSheet({required this.agent});

  @override
  ConsumerState<_WithdrawSheet> createState() => _WithdrawSheetState();
}

class _WithdrawSheetState extends ConsumerState<_WithdrawSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _pinController = TextEditingController();
  bool _isLoading = false;
  String? _error;

  @override
  void dispose() {
    _amountController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final amount = double.tryParse(
      _amountController.text.replaceAll(' ', '').replaceAll(',', '.'),
    );
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Montant invalide');
      return;
    }
    if (amount > widget.agent.commissionBalance) {
      setState(() => _error = 'Solde commission insuffisant');
      return;
    }

    final userId = ref.read(authProvider).user?.id;
    if (userId == null) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    final result = await TransactionService.withdrawCommission(
      agentUserId: userId,
      amount: amount,
      transactionPin: _pinController.text.trim(),
    );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (result['success'] == true) {
      ref.read(agentProvider.notifier).refresh();
      ref.read(walletProvider.notifier).loadWallet();
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${CurrencyFormatter.format(amount)} transferes vers votre wallet',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    } else {
      setState(() => _error = result['error'] as String? ?? 'Erreur inattendue');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Retirer des commissions',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Disponible : ${CurrencyFormatter.format(widget.agent.commissionBalance)}',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              AppTextField(
                label: 'Montant (FCFA)',
                controller: _amountController,
                keyboardType: TextInputType.number,
                prefixIcon: const Icon(Icons.payments_outlined),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Champ requis';
                  final n = double.tryParse(v.replaceAll(' ', '').replaceAll(',', '.'));
                  if (n == null || n <= 0) return 'Montant invalide';
                  if (n > widget.agent.commissionBalance) {
                    return 'Solde insuffisant';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              AppTextField(
                label: 'PIN de confirmation',
                controller: _pinController,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: AppConstants.pinLength,
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                validator: (v) {
                  if (v == null || v.trim().length != AppConstants.pinLength) {
                    return 'PIN à ${AppConstants.pinLength} chiffres requis';
                  }
                  return null;
                },
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.error.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: AppColors.error,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: AppColors.error,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              AppButton(
                label: 'Confirmer le retrait',
                isLoading: _isLoading,
                onPressed: _isLoading ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
