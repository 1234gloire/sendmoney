import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinput/pinput.dart';

import '../../../app/routes.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/services/transaction_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/security_utils.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../wallet/providers/wallet_provider.dart';

class MerchantPayScreen extends ConsumerStatefulWidget {
  final String qrData;

  const MerchantPayScreen({super.key, required this.qrData});

  @override
  ConsumerState<MerchantPayScreen> createState() => _MerchantPayScreenState();
}

class _MerchantPayScreenState extends ConsumerState<MerchantPayScreen> {
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  bool _pinStep = false;
  bool _isProcessing = false;
  bool _isLoadingMerchant = true;
  String _pin = '';
  String? _error;
  String? _reference;
  String? _idempotencyKey;
  _MerchantPreview? _merchant;

  String get _rawQrCode => widget.qrData.trim();

  @override
  void initState() {
    super.initState();
    _loadMerchant();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  double _parseAmount() {
    return double.tryParse(
          _amountCtrl.text.replaceAll(' ', '').replaceAll(',', '.'),
        ) ??
        0;
  }

  double _calculateFee(double amount) {
    if (amount <= 0) return 0;
    return (amount * AppConstants.merchantPayFeePercent / 100).clamp(
      AppConstants.minimumFee,
      double.infinity,
    );
  }

  List<double> _suggestedAmounts(double balance) {
    const seeds = <double>[500, 1000, 2000, 5000, 10000];
    return seeds.where((amount) => amount <= balance && amount > 0).toList();
  }

  Future<void> _loadMerchant() async {
    if (_rawQrCode.isEmpty) {
      if (!mounted) return;
      setState(() {
        _isLoadingMerchant = false;
        _merchant = null;
      });
      return;
    }

    setState(() {
      _isLoadingMerchant = true;
      _merchant = null;
    });

    final preview = await _fetchMerchantPreview();

    if (!mounted) return;

    setState(() {
      _isLoadingMerchant = false;
      _merchant = preview;
    });
  }

  Future<_MerchantPreview?> _fetchMerchantPreview() async {
    try {
      final exact = await SupabaseService.client
          .from('merchants')
          .select(
            'user_id, business_name, phone, public_code, qr_code, category, status, is_active',
          )
          .eq('qr_code', _rawQrCode)
          .maybeSingle();

      if (exact != null) {
        return _MerchantPreview.fromJson(exact, isVerified: true);
      }
    } catch (_) {
      return null;
    }

    return null;
  }

  void _applySuggestedAmount(double amount) {
    _amountCtrl.text = amount.toInt().toString();
    setState(() {});
  }

  void _goToPin(double balance) {
    final amount = _parseAmount();
    final fee = _calculateFee(amount);
    final customerId = SupabaseService.client.auth.currentUser?.id;

    if (_merchant == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('QR marchand invalide ou non reconnu'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_merchant!.status != 'approved') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_merchantAvailabilityMessage(_merchant!)),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (!_merchant!.isActive) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ce marchand est actuellement inactif'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_merchant!.userId != null &&
        customerId != null &&
        _merchant!.userId == customerId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Vous ne pouvez pas payer votre propre compte marchand',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez saisir un montant valide'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (amount + fee > balance) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Solde insuffisant pour couvrir le paiement et les frais',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      _pinStep = true;
      _error = null;
      _idempotencyKey = SecurityUtils.generateIdempotencyKey(
        scope: 'merchant-payment',
      );
    });
  }

  Future<void> _pay() async {
    if (_isProcessing || _pin.length < 4 || _merchant == null) return;

    setState(() {
      _isProcessing = true;
      _error = null;
    });

    try {
      final customerId = SupabaseService.client.auth.currentUser?.id;
      if (customerId == null) {
        setState(() {
          _isProcessing = false;
          _error = 'Session expiree';
        });
        return;
      }

      final amount = _parseAmount();
      final result = await TransactionService.merchantPayment(
        customerUserId: customerId,
        qrCode: _rawQrCode,
        amount: amount,
        transactionPin: _pin,
        idempotencyKey:
            _idempotencyKey ??
            SecurityUtils.generateIdempotencyKey(scope: 'merchant-payment'),
        description: _descCtrl.text.trim().isEmpty
            ? null
            : _descCtrl.text.trim(),
      );

      if (!mounted) return;

      if (result['success'] == true) {
        _reference = result['reference'] as String?;
        setState(() => _isProcessing = false);
        _showSuccess();
        return;
      }

      setState(() {
        _isProcessing = false;
        _error = result['error'] as String? ?? 'Erreur lors du paiement';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _error = 'Erreur lors du paiement';
      });
    }
  }

  void _showSuccess() {
    final amount = _parseAmount();
    final fee = _calculateFee(amount);
    final completedAt = DateTime.now();

    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _PaymentSuccessSheet(
        merchantName: _merchant?.displayName ?? 'Marchand',
        amount: amount,
        fee: fee,
        total: amount + fee,
        description: _descCtrl.text.trim().isEmpty
            ? null
            : _descCtrl.text.trim(),
        reference: _reference,
        completedAt: completedAt,
        onDone: () {
          Navigator.of(context).pop();
          ref.read(walletProvider.notifier).loadWallet();
          context.go(AppRoutes.home);
        },
        onHistory: () {
          Navigator.of(context).pop();
          ref.read(walletProvider.notifier).loadWallet();
          context.go(AppRoutes.history);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final walletState = ref.watch(walletProvider);
    final balance = walletState.wallet?.availableBalance ?? 0;
    final amount = _parseAmount();
    final fee = _calculateFee(amount);
    final total = amount + fee;
    final suggestedAmounts = _suggestedAmounts(balance);

    final pinTheme = PinTheme(
      width: 56,
      height: 60,
      textStyle: const TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Payer marchand')),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: AppButton(
            label: _pinStep ? 'Confirmer le paiement' : 'Continuer',
            icon: _pinStep
                ? Icons.check_circle_outline_rounded
                : Icons.arrow_forward_rounded,
            onPressed: _pinStep
                ? (_pin.length == 4 && !_isProcessing ? _pay : null)
                : (_isLoadingMerchant ||
                          walletState.isLoading ||
                          walletState.wallet == null
                      ? null
                      : () => _goToPin(balance)),
            isLoading: _isProcessing,
            color: AppColors.warning,
          ),
        ),
      ),
      body: Stack(
        children: [
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              children: [
                _PaymentHeroCard(
                  balance: balance,
                  isLoadingBalance: walletState.isLoading,
                ),
                const SizedBox(height: 20),
                _MerchantPreviewCard(
                  merchant: _merchant,
                  isLoading: _isLoadingMerchant,
                  onRescan: () => context.go(AppRoutes.scanQr),
                ),
                const SizedBox(height: 20),
                if (!_pinStep) ...[
                  const _SectionTitle(
                    title: '1. Choisir le montant',
                    subtitle:
                        'Scannez le marchand, saisissez le montant, puis confirmez avec votre PIN.',
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    label: 'Montant (FCFA)',
                    hint: 'Ex: 5000',
                    controller: _amountCtrl,
                    keyboardType: TextInputType.number,
                    prefixIcon: const Icon(
                      Icons.wallet_outlined,
                      color: AppColors.textHint,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  if (suggestedAmounts.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: suggestedAmounts
                          .map(
                            (value) => _AmountChip(
                              label: CurrencyFormatter.formatCompact(value),
                              onTap: () => _applySuggestedAmount(value),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                  const SizedBox(height: 16),
                  AppTextField(
                    label: 'Note (optionnel)',
                    hint: 'Ex: achat boisson, repas, transport',
                    controller: _descCtrl,
                    prefixIcon: const Icon(
                      Icons.edit_note_rounded,
                      color: AppColors.textHint,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _PaymentSummaryCard(amount: amount, fee: fee, total: total),
                  const SizedBox(height: 16),
                  const _PaymentNoteCard(),
                ] else ...[
                  const _SectionTitle(
                    title: '2. Confirmer le paiement',
                    subtitle:
                        'Verifiez le marchand et le total debite avant de saisir votre PIN.',
                  ),
                  const SizedBox(height: 12),
                  _PaymentReviewCard(
                    merchant: _merchant,
                    amount: amount,
                    fee: fee,
                    total: total,
                    description: _descCtrl.text.trim().isEmpty
                        ? null
                        : _descCtrl.text.trim(),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Entrez votre PIN',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Le paiement part immediatement apres verification.',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Center(
                    child: Pinput(
                      length: 4,
                      obscureText: true,
                      defaultPinTheme: pinTheme,
                      focusedPinTheme: pinTheme.copyDecorationWith(
                        border: Border.all(color: AppColors.warning, width: 2),
                      ),
                      errorPinTheme: pinTheme.copyDecorationWith(
                        border: Border.all(color: AppColors.error, width: 2),
                      ),
                      onChanged: (value) => setState(() {
                        _pin = value;
                        _error = null;
                      }),
                      onCompleted: (_) {
                        if (!_isProcessing) _pay();
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextButton(
                    onPressed: () => setState(() {
                      _pinStep = false;
                      _pin = '';
                      _error = null;
                      _idempotencyKey = null;
                    }),
                    child: const Text('Modifier le montant'),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: AppColors.error,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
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
                const SizedBox(height: 12),
              ],
            ),
          ),
          if (_isProcessing)
            const LoadingOverlay(message: 'Paiement en cours...'),
        ],
      ),
    );
  }
}

class _PaymentHeroCard extends StatelessWidget {
  final double balance;
  final bool isLoadingBalance;

  const _PaymentHeroCard({
    required this.balance,
    required this.isLoadingBalance,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFB300), Color(0xFFFF8F00)],
        ),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Paiement marchand',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Scannez un QR, verifiez le marchand, puis payez en toute simplicite.',
            style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white24),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: Colors.white,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Solde disponible',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isLoadingBalance
                            ? 'Chargement...'
                            : CurrencyFormatter.format(balance),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final String subtitle;

  const _SectionTitle({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.textSecondary,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}

class _MerchantPreviewCard extends StatelessWidget {
  final _MerchantPreview? merchant;
  final bool isLoading;
  final VoidCallback onRescan;

  const _MerchantPreviewCard({
    required this.merchant,
    required this.isLoading,
    required this.onRescan,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const _InfoCard(
        icon: Icons.sync_rounded,
        color: AppColors.warning,
        title: 'Verification du marchand',
        message: 'Nous validons le QR avant le paiement.',
      );
    }

    if (merchant == null) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.divider),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _InfoCard(
              icon: Icons.error_outline_rounded,
              color: AppColors.error,
              title: 'Marchand introuvable',
              message:
                  'Le code scanne ne correspond pas a un marchand reconnu.',
            ),
            const SizedBox(height: 14),
            AppButton(
              label: 'Scanner a nouveau',
              onPressed: onRescan,
              isOutlined: true,
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.storefront_rounded,
                  color: AppColors.warning,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      merchant!.displayName,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (merchant!.category?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 4),
                      Text(
                        merchant!.category!.trim(),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ] else if (merchant!.phone?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 4),
                      Text(
                        merchant!.phone!.trim(),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                    if (merchant!.displayCode.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        merchant!.displayCode,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _MerchantStatusBadge(merchant: merchant!),
        ],
      ),
    );
  }
}

class _MerchantStatusBadge extends StatelessWidget {
  final _MerchantPreview merchant;

  const _MerchantStatusBadge({required this.merchant});

  @override
  Widget build(BuildContext context) {
    final Color color;
    final String label;

    if (merchant.status == 'pending') {
      color = AppColors.warning;
      label = 'Validation admin en attente';
    } else if (merchant.status == 'rejected') {
      color = AppColors.error;
      label = 'Marchand rejeté';
    } else if (merchant.status == 'suspended') {
      color = AppColors.warning;
      label = 'Marchand suspendu';
    } else if (!merchant.isActive) {
      color = AppColors.error;
      label = 'Marchand inactif';
    } else if (merchant.isVerified) {
      color = AppColors.success;
      label = 'Marchand verifie';
    } else {
      color = AppColors.warning;
      label = 'Verification au paiement';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _AmountChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _AmountChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.divider),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _PaymentSummaryCard extends StatelessWidget {
  final double amount;
  final double fee;
  final double total;

  const _PaymentSummaryCard({
    required this.amount,
    required this.fee,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    if (amount <= 0) {
      return const _InfoCard(
        icon: Icons.receipt_long_outlined,
        color: AppColors.textSecondary,
        title: 'Resume du paiement',
        message: 'Montant, frais et total s afficheront ici.',
      );
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        children: [
          _ReceiptRow('Montant', CurrencyFormatter.format(amount)),
          const SizedBox(height: 10),
          _ReceiptRow(
            'Frais',
            CurrencyFormatter.format(fee),
            valueColor: AppColors.textSecondary,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1),
          ),
          _ReceiptRow(
            'Total debite',
            CurrencyFormatter.format(total),
            bold: true,
          ),
        ],
      ),
    );
  }
}

class _PaymentNoteCard extends StatelessWidget {
  const _PaymentNoteCard();

  @override
  Widget build(BuildContext context) {
    return const _InfoCard(
      icon: Icons.lock_outline_rounded,
      color: AppColors.warning,
      title: 'Paiement protege',
      message:
          'Le paiement ne partira qu apres verification de votre PIN. Verifiez toujours le marchand.',
    );
  }
}

class _PaymentReviewCard extends StatelessWidget {
  final _MerchantPreview? merchant;
  final double amount;
  final double fee;
  final double total;
  final String? description;

  const _PaymentReviewCard({
    required this.merchant,
    required this.amount,
    required this.fee,
    required this.total,
    this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        children: [
          _ReceiptRow('Marchand', merchant?.displayName ?? 'Marchand'),
          const SizedBox(height: 10),
          _ReceiptRow('Montant', CurrencyFormatter.format(amount)),
          const SizedBox(height: 10),
          _ReceiptRow(
            'Frais',
            CurrencyFormatter.format(fee),
            valueColor: AppColors.textSecondary,
          ),
          if (description?.trim().isNotEmpty == true) ...[
            const SizedBox(height: 10),
            _ReceiptRow('Note', description!.trim()),
          ],
          const Divider(height: 24),
          _ReceiptRow(
            'Total debite',
            CurrencyFormatter.format(total),
            bold: true,
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String message;

  const _InfoCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;

  const _ReceiptRow(
    this.label,
    this.value, {
    this.bold = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _PaymentSuccessSheet extends StatelessWidget {
  final String merchantName;
  final double amount;
  final double fee;
  final double total;
  final String? description;
  final String? reference;
  final DateTime completedAt;
  final VoidCallback onDone;
  final VoidCallback onHistory;

  const _PaymentSuccessSheet({
    required this.merchantName,
    required this.amount,
    required this.fee,
    required this.total,
    required this.description,
    required this.reference,
    required this.completedAt,
    required this.onDone,
    required this.onHistory,
  });

  @override
  Widget build(BuildContext context) {
    final normalizedReference = reference?.trim();
    final hasReference = normalizedReference?.isNotEmpty == true;

    return SafeArea(
      top: false,
      child: Container(
        padding: EdgeInsets.only(
          left: 28,
          right: 28,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 28,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: AppColors.warning,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 40,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Paiement envoye',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                '${CurrencyFormatter.format(amount)} paye a $merchantName',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 22),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    _ReceiptRow('Marchand', merchantName),
                    const SizedBox(height: 10),
                    _ReceiptRow('Montant', CurrencyFormatter.format(amount)),
                    const SizedBox(height: 10),
                    _ReceiptRow(
                      'Frais',
                      CurrencyFormatter.format(fee),
                      valueColor: AppColors.textSecondary,
                    ),
                    const SizedBox(height: 10),
                    _ReceiptRow(
                      'Total debite',
                      CurrencyFormatter.format(total),
                      bold: true,
                    ),
                    if (description?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 10),
                      _ReceiptRow('Note', description!.trim()),
                    ],
                    const SizedBox(height: 10),
                    if (hasReference)
                      _CopyableRow(
                        label: 'Reference',
                        value: normalizedReference!,
                      )
                    else
                      const _ReceiptRow(
                        'Reference',
                        'Reference indisponible',
                        valueColor: AppColors.textHint,
                      ),
                    const SizedBox(height: 10),
                    _ReceiptRow(
                      'Date',
                      DateFormatter.formatDateTime(completedAt),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              AppButton(label: "Retour a l'accueil", onPressed: onDone),
              const SizedBox(height: 12),
              AppButton(
                label: 'Voir historique',
                onPressed: onHistory,
                isOutlined: true,
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _CopyableRow extends StatelessWidget {
  final String label;
  final String value;

  const _CopyableRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: value));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Reference copitee'),
                      behavior: SnackBarBehavior.floating,
                      duration: Duration(seconds: 1),
                    ),
                  );
                },
                child: const Icon(
                  Icons.copy_rounded,
                  size: 16,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MerchantPreview {
  final String? userId;
  final String displayName;
  final String publicCode;
  final String qrCode;
  final String? category;
  final String? phone;
  final String status;
  final bool isVerified;
  final bool isActive;

  const _MerchantPreview({
    required this.userId,
    required this.displayName,
    required this.publicCode,
    required this.qrCode,
    required this.category,
    required this.phone,
    required this.status,
    required this.isVerified,
    required this.isActive,
  });

  String get displayCode => publicCode.trim().isNotEmpty ? publicCode : qrCode;

  factory _MerchantPreview.fromJson(
    Map<String, dynamic> json, {
    required bool isVerified,
  }) {
    return _MerchantPreview(
      userId: json['user_id'] as String?,
      displayName: (json['business_name'] as String?)?.trim().isNotEmpty == true
          ? (json['business_name'] as String).trim()
          : 'Marchand',
      publicCode: (json['public_code'] as String?)?.trim() ?? '',
      qrCode: (json['qr_code'] as String?)?.trim() ?? '',
      category: (json['category'] as String?)?.trim(),
      phone: (json['phone'] as String?)?.trim(),
      status: (json['status'] as String?)?.trim().isNotEmpty == true
          ? (json['status'] as String).trim()
          : ((json['is_active'] as bool? ?? true) ? 'approved' : 'pending'),
      isVerified: isVerified,
      isActive: json['is_active'] as bool? ?? true,
    );
  }
}

String _merchantAvailabilityMessage(_MerchantPreview merchant) {
  switch (merchant.status) {
    case 'pending':
      return 'Ce marchand est en attente de validation admin';
    case 'rejected':
      return 'Ce marchand n est pas autorisé à encaisser';
    case 'suspended':
      return 'Ce marchand est temporairement suspendu';
    case 'approved':
    default:
      return 'Ce marchand est actuellement inactif';
  }
}
