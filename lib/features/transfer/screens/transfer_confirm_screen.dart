import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinput/pinput.dart';

import '../../../app/routes.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/services/transaction_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/security_utils.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../wallet/providers/wallet_provider.dart';

class TransferConfirmScreen extends ConsumerStatefulWidget {
  final String phone;
  final String? recipientName;
  final double amount;
  final double fee;
  final String? description;

  const TransferConfirmScreen({
    super.key,
    required this.phone,
    required this.amount,
    required this.fee,
    this.recipientName,
    this.description,
  });

  @override
  ConsumerState<TransferConfirmScreen> createState() =>
      _TransferConfirmScreenState();
}

class _TransferConfirmScreenState extends ConsumerState<TransferConfirmScreen> {
  bool _isProcessing = false;
  String _pin = '';
  String? _error;
  String? _reference;
  late final String _idempotencyKey;

  @override
  void initState() {
    super.initState();
    _idempotencyKey = SecurityUtils.generateIdempotencyKey(scope: 'transfer');
  }

  Future<void> _confirm() async {
    if (_isProcessing || _pin.length < 4) return;

    setState(() {
      _isProcessing = true;
      _error = null;
    });

    try {
      final userId = SupabaseService.client.auth.currentUser?.id;
      if (userId == null) {
        setState(() {
          _isProcessing = false;
          _error = 'Session expiree, reconnectez-vous';
        });
        return;
      }

      final result = await TransactionService.transfer(
        senderUserId: userId,
        receiverPhone: widget.phone,
        amount: widget.amount,
        transactionPin: _pin,
        idempotencyKey: _idempotencyKey,
        description: widget.description,
      );

      if (!mounted) return;

      if (result['success'] == true) {
        _reference = result['reference'] as String?;
        setState(() => _isProcessing = false);
        _showSuccessSheet();
        return;
      }

      setState(() {
        _isProcessing = false;
        _error = result['error'] as String? ?? 'Erreur lors du transfert';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _error = 'Erreur lors du transfert';
      });
    }
  }

  void _showSuccessSheet() {
    final completedAt = DateTime.now();

    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => _SuccessSheet(
        amount: widget.amount,
        fee: widget.fee,
        total: widget.amount + widget.fee,
        phone: widget.phone,
        recipientName: widget.recipientName,
        description: widget.description,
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
    final total = widget.amount + widget.fee;
    final recipientLabel = widget.recipientName?.trim().isNotEmpty == true
        ? widget.recipientName!.trim()
        : widget.phone;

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
      appBar: AppBar(title: const Text('Verifier avant envoi')),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: AppButton(
            label: 'Confirmer le transfert',
            icon: Icons.check_circle_outline_rounded,
            onPressed: _pin.length == 4 && !_isProcessing ? _confirm : null,
            isLoading: _isProcessing,
          ),
        ),
      ),
      body: Stack(
        children: [
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              children: [
                _AmountHeroCard(amount: widget.amount, total: total),
                const SizedBox(height: 20),
                _RecipientReviewCard(
                  recipientLabel: recipientLabel,
                  phone: widget.phone,
                ),
                const SizedBox(height: 14),
                _BreakdownCard(
                  amount: widget.amount,
                  fee: widget.fee,
                  total: total,
                  description: widget.description,
                ),
                const SizedBox(height: 14),
                const _TrustCard(),
                const SizedBox(height: 24),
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
                  'Le transfert sera envoye immediatement apres verification.',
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
                      border: Border.all(color: AppColors.primary, width: 2),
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
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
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
            const LoadingOverlay(message: 'Transfert en cours...'),
        ],
      ),
    );
  }
}

class _AmountHeroCard extends StatelessWidget {
  final double amount;
  final double total;

  const _AmountHeroCard({required this.amount, required this.total});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.walletGradientStart, AppColors.walletGradientEnd],
        ),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        children: [
          const Text(
            'Vous envoyez',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Text(
            CurrencyFormatter.format(amount),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 34,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white24),
            ),
            child: Text(
              'Total debite: ${CurrencyFormatter.format(total)}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecipientReviewCard extends StatelessWidget {
  final String recipientLabel;
  final String phone;

  const _RecipientReviewCard({
    required this.recipientLabel,
    required this.phone,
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
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.person_outline_rounded,
              color: AppColors.primary,
              size: 26,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  recipientLabel,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  phone,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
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

class _BreakdownCard extends StatelessWidget {
  final double amount;
  final double fee;
  final double total;
  final String? description;

  const _BreakdownCard({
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
          _ReceiptRow('Montant', CurrencyFormatter.format(amount)),
          const SizedBox(height: 10),
          _ReceiptRow(
            'Frais',
            CurrencyFormatter.format(fee),
            valueColor: AppColors.textSecondary,
          ),
          if (description?.trim().isNotEmpty == true) ...[
            const Divider(height: 24),
            _ReceiptRow('Motif', description!.trim()),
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

class _TrustCard extends StatelessWidget {
  const _TrustCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.divider),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline_rounded, color: AppColors.primary, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Verifiez bien le numero avant de confirmer. Une fois envoye, le transfert est traite immediatement.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                height: 1.35,
              ),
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

class _SuccessSheet extends StatelessWidget {
  final double amount;
  final double fee;
  final double total;
  final String phone;
  final String? recipientName;
  final String? description;
  final String? reference;
  final DateTime completedAt;
  final VoidCallback onDone;
  final VoidCallback onHistory;

  const _SuccessSheet({
    required this.amount,
    required this.fee,
    required this.total,
    required this.phone,
    required this.recipientName,
    required this.description,
    required this.reference,
    required this.completedAt,
    required this.onDone,
    required this.onHistory,
  });

  @override
  Widget build(BuildContext context) {
    final recipientLabel = recipientName?.trim().isNotEmpty == true
        ? recipientName!.trim()
        : phone;
    final normalizedReference = reference?.trim();
    final hasReference = normalizedReference?.isNotEmpty == true;

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              color: AppColors.success,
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
            'Transfert envoye',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            '${CurrencyFormatter.format(amount)} envoye a $recipientLabel',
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
                _ReceiptRow('Beneficiaire', recipientLabel),
                const SizedBox(height: 10),
                _ReceiptRow('Numero', phone),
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
                  _ReceiptRow('Motif', description!.trim()),
                ],
                const SizedBox(height: 10),
                if (hasReference)
                  _CopyableRow(label: 'Reference', value: normalizedReference!)
                else
                  const _ReceiptRow(
                    'Reference',
                    'Reference indisponible',
                    valueColor: AppColors.textHint,
                  ),
                const SizedBox(height: 10),
                _ReceiptRow('Date', DateFormatter.formatDateTime(completedAt)),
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
