import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinput/pinput.dart';

import '../../../app/routes.dart';
import '../../../core/models/transaction_model.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/services/transaction_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/security_utils.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/transaction_receipt_sheet.dart';
import '../providers/agent_provider.dart';
import '../../wallet/providers/wallet_provider.dart';

enum _CashInStep { form, verify, pin }

class _CustomerInfo {
  final String fullName;
  final String phone;
  final String status;

  const _CustomerInfo({
    required this.fullName,
    required this.phone,
    required this.status,
  });

  bool get isFrozen => status == 'frozen' || status == 'suspended';

  String get initials {
    final parts = fullName.trim().split(' ');
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    return fullName.isNotEmpty ? fullName[0].toUpperCase() : '?';
  }
}

class CashInScreen extends ConsumerStatefulWidget {
  const CashInScreen({super.key});

  @override
  ConsumerState<CashInScreen> createState() => _CashInScreenState();
}

class _CashInScreenState extends ConsumerState<CashInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();

  _CashInStep _step = _CashInStep.form;
  bool _isProcessing = false;
  bool _isLookingUp = false;
  String _pin = '';
  String? _error;
  String? _idempotencyKey;
  _CustomerInfo? _customer;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanClientQr() async {
    final result = await context.push<String>(AppRoutes.agentCashInScan);
    if (!mounted) return;

    final phone = (result ?? '').trim();
    if (phone.isEmpty) return;

    setState(() {
      _phoneCtrl.text = phone;
      _customer = null;
      _error = null;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('QR client détecté: $phone'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _lookupCustomer() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isLookingUp = true;
      _error = null;
    });
    try {
      final agentId = SupabaseService.client.auth.currentUser?.id;
      if (agentId == null) {
        setState(() {
          _isLookingUp = false;
          _error = 'Session expirée';
        });
        return;
      }

      final result = await TransactionService.lookupCashInCustomer(
        agentUserId: agentId,
        customerPhone: _phoneCtrl.text.trim(),
      );

      if (!mounted) return;

      if (result['success'] != true) {
        setState(() {
          _isLookingUp = false;
          _error =
              result['error'] as String? ??
              'Impossible de vérifier ce numéro. Réessayez.';
        });
        return;
      }

      setState(() {
        _isLookingUp = false;
        _customer = _CustomerInfo(
          fullName: result['full_name'] as String? ?? _phoneCtrl.text.trim(),
          phone: result['phone'] as String? ?? _phoneCtrl.text.trim(),
          status: result['status'] as String? ?? 'active',
        );
        _step = _CashInStep.verify;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLookingUp = false;
        _error = 'Impossible de vérifier ce numéro. Réessayez.';
      });
    }
  }

  void _goToPin() {
    setState(() {
      _step = _CashInStep.pin;
      _pin = '';
      _error = null;
      _idempotencyKey = SecurityUtils.generateIdempotencyKey(scope: 'cash-in');
    });
  }

  Future<void> _confirm() async {
    if (_isProcessing) return;
    if (_pin.length < 4) return;
    setState(() {
      _isProcessing = true;
      _error = null;
    });
    try {
      final agentId = SupabaseService.client.auth.currentUser?.id;
      if (agentId == null) {
        setState(() {
          _isProcessing = false;
          _error = 'Session expirée';
        });
        return;
      }
      final result = await TransactionService.cashIn(
        agentUserId: agentId,
        customerPhone: _phoneCtrl.text.trim(),
        amount: double.parse(_amountCtrl.text.replaceAll(' ', '')),
        transactionPin: _pin,
        idempotencyKey:
            _idempotencyKey ??
            SecurityUtils.generateIdempotencyKey(scope: 'cash-in'),
      );
      if (!mounted) return;
      setState(() => _isProcessing = false);
      if (result['success'] == true) {
        _showSuccess(result);
      } else {
        setState(() => _error = result['error'] ?? 'Erreur lors du dépôt');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _error = 'Erreur lors du dépôt';
      });
    }
  }

  void _showSuccess(Map<String, dynamic> result) {
    final amount = double.tryParse(_amountCtrl.text.replaceAll(' ', '')) ?? 0;
    final tx = TransactionModel(
      id: result['transaction_id'] as String? ?? '',
      walletId: SupabaseService.client.auth.currentUser?.id ?? '',
      type: TransactionType.deposit,
      status: TransactionStatus.success,
      direction: TransactionDirection.sent,
      amount: amount,
      fee: 0,
      currency: 'XAF',
      createdAt: DateTime.now(),
      receiverPhone: _phoneCtrl.text.trim(),
      receiverName: _customer?.fullName,
      reference: result['reference'] as String?,
    );

    showTransactionReceiptSheet(context, tx).then((_) {
      if (!mounted) return;
      ref.read(walletProvider.notifier).loadWallet();
      ref.read(agentProvider.notifier).refresh();
      context.go(AppRoutes.home);
    });
  }

  @override
  Widget build(BuildContext context) {
    final pinTheme = PinTheme(
      width: 52,
      height: 56,
      textStyle: const TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dépôt (Cash-in)'),
        leading: _step != _CashInStep.form
            ? IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded),
                onPressed: () => setState(() {
                  if (_step == _CashInStep.pin) {
                    _step = _CashInStep.verify;
                  } else {
                    _step = _CashInStep.form;
                    _customer = null;
                  }
                  _pin = '';
                  _error = null;
                  _idempotencyKey = null;
                }),
              )
            : null,
      ),
      body: Stack(
        children: [
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: switch (_step) {
                _CashInStep.form => _buildFormStep(),
                _CashInStep.verify => _buildVerifyStep(),
                _CashInStep.pin => _buildPinStep(pinTheme),
              },
            ),
          ),
          if (_isProcessing) const LoadingOverlay(message: 'Dépôt en cours...'),
          if (_isLookingUp)
            const LoadingOverlay(message: 'Recherche du client...'),
        ],
      ),
    );
  }

  // ── Étape 1 : Formulaire ────────────────────────────────────────────────────

  Widget _buildFormStep() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _InfoBanner(
            color: AppColors.depositColor,
            message:
                'Le wallet du client sera crédité immédiatement après confirmation. Vous pouvez saisir son numéro ou scanner son QR client.',
          ),
          const SizedBox(height: 28),
          const Text(
            'Informations du client',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _scanClientQr,
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text('Scanner le QR client'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.depositColor,
              side: const BorderSide(color: AppColors.depositColor),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: 'Numéro de téléphone du client',
            hint: '+242 XX XXX XXXX',
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            prefixIcon: const Icon(
              Icons.person_outline,
              color: AppColors.textHint,
            ),
            validator: Validators.phone,
          ),
          const SizedBox(height: 16),
          AppTextField(
            label: 'Montant à déposer (FCFA)',
            hint: 'Ex: 25 000',
            controller: _amountCtrl,
            keyboardType: TextInputType.number,
            prefixIcon: const Icon(
              Icons.attach_money_rounded,
              color: AppColors.textHint,
            ),
            validator: (v) => Validators.amount(v, min: 500),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _ErrorBox(message: _error!),
          ],
          const SizedBox(height: 32),
          AppButton(
            label: 'Vérifier le client',
            onPressed: _lookupCustomer,
            color: AppColors.depositColor,
            icon: Icons.search_rounded,
          ),
        ],
      ),
    );
  }

  // ── Étape 2 : Vérification visuelle ────────────────────────────────────────

  Widget _buildVerifyStep() {
    final customer = _customer!;
    final amount = double.tryParse(_amountCtrl.text.replaceAll(' ', '')) ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Vérifiez l\'identité',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        const Text(
          'Confirmez que cette personne est bien devant vous avant de créditer.',
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 28),

        // Carte client
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.06),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              // Avatar + nom
              Row(
                children: [
                  _Avatar(
                    initials: customer.initials,
                    frozen: customer.isFrozen,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          customer.fullName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          customer.phone,
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _StatusBadge(frozen: customer.isFrozen),
                ],
              ),
              const SizedBox(height: 20),
              const Divider(height: 1, color: AppColors.divider),
              const SizedBox(height: 16),
              // Montant à déposer
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Montant à déposer',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    CurrencyFormatter.format(amount),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.depositColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Avertissement compte gelé
        if (customer.isFrozen) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.error.withValues(alpha: 0.25),
              ),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.error,
                  size: 18,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Ce compte est suspendu. Le dépôt sera probablement refusé par le serveur.',
                    style: TextStyle(fontSize: 13, color: AppColors.error),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 32),
        AppButton(
          label: 'C\'est bien lui — Continuer',
          onPressed: _goToPin,
          color: AppColors.depositColor,
          icon: Icons.check_circle_outline_rounded,
        ),
        const SizedBox(height: 12),
        AppButton(
          label: 'Ce n\'est pas lui — Annuler',
          onPressed: () => setState(() {
            _step = _CashInStep.form;
            _customer = null;
            _error = null;
          }),
          isOutlined: true,
        ),
      ],
    );
  }

  // ── Étape 3 : PIN agent ─────────────────────────────────────────────────────

  Widget _buildPinStep(PinTheme pinTheme) {
    final amount = double.tryParse(_amountCtrl.text.replaceAll(' ', '')) ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 32),
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: AppColors.depositColor.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.lock_outline,
            size: 36,
            color: AppColors.depositColor,
          ),
        ),
        const SizedBox(height: 20),
        const Text(
          'Confirmer avec votre PIN',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          'Dépôt de ${CurrencyFormatter.format(amount)} pour ${_customer?.fullName ?? _phoneCtrl.text}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 36),
        Pinput(
          length: 4,
          obscureText: true,
          defaultPinTheme: pinTheme,
          focusedPinTheme: pinTheme.copyDecorationWith(
            border: Border.all(color: AppColors.depositColor, width: 2),
          ),
          errorPinTheme: pinTheme.copyDecorationWith(
            border: Border.all(color: AppColors.error, width: 2),
          ),
          onChanged: (value) => setState(() {
            _pin = value;
            _error = null;
          }),
          onCompleted: (_) {
            if (!_isProcessing) _confirm();
          },
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          _ErrorBox(message: _error!),
        ],
        const SizedBox(height: 32),
        AppButton(
          label: 'Effectuer le dépôt',
          onPressed: _pin.length == 4 && !_isProcessing ? _confirm : null,
          isLoading: _isProcessing,
          color: AppColors.depositColor,
        ),
        const SizedBox(height: 12),
        AppButton(
          label: 'Modifier',
          onPressed: () => setState(() {
            _step = _CashInStep.verify;
            _pin = '';
            _error = null;
            _idempotencyKey = null;
          }),
          isOutlined: true,
        ),
      ],
    );
  }
}

// ── Widgets locaux ─────────────────────────────────────────────────────────────

class _InfoBanner extends StatelessWidget {
  final Color color;
  final String message;

  const _InfoBanner({required this.color, required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String initials;
  final bool frozen;

  const _Avatar({required this.initials, required this.frozen});

  @override
  Widget build(BuildContext context) {
    final color = frozen ? AppColors.textHint : AppColors.depositColor;
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        shape: BoxShape.circle,
        border: Border.all(color: color.withValues(alpha: 0.3), width: 2),
      ),
      child: Center(
        child: Text(
          initials,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final bool frozen;

  const _StatusBadge({required this.frozen});

  @override
  Widget build(BuildContext context) {
    final color = frozen ? AppColors.error : AppColors.success;
    final label = frozen ? 'Suspendu' : 'Actif';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  final String message;

  const _ErrorBox({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppColors.error, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
