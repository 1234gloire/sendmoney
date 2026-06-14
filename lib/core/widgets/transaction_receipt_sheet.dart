import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../features/history/providers/my_disputes_provider.dart';
import '../models/transaction_model.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'app_widgets.dart';

Future<T?> showTransactionReceiptSheet<T>(
  BuildContext context,
  TransactionModel transaction,
) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => TransactionReceiptSheet(transaction: transaction),
  );
}

class TransactionReceiptSheet extends ConsumerWidget {
  final TransactionModel transaction;

  const TransactionReceiptSheet({super.key, required this.transaction});

  /// Types éligibles au signalement d'incident (côté client expéditeur)
  static bool canReportDispute(TransactionModel tx) {
    if (tx.status != TransactionStatus.success) return false;
    if (tx.direction != TransactionDirection.sent) return false;
    return tx.type == TransactionType.transfer ||
        tx.type == TransactionType.merchantPayment ||
        tx.type == TransactionType.withdrawal;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tx = transaction;
    final disputeMap = ref.watch(
      myDisputesProvider.select((s) => s.byTransactionId),
    );
    final existingDispute = disputeMap[tx.id];
    final isPositive = tx.direction == TransactionDirection.received;
    final color = _receiptColor(tx.type);
    final icon = _receiptIcon(tx.type);
    final title = _receiptTitle(tx);
    final counterpartLabel = _counterpartLabel(tx);
    final counterpartValue = _counterpartValue(tx);
    final reference = tx.reference?.trim();
    final hasReference = reference?.isNotEmpty == true;

    return SafeArea(
      top: false,
      child: Container(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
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
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isPositive
                          ? Icons.south_west_rounded
                          : Icons.north_east_rounded,
                      size: 16,
                      color: color,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isPositive ? 'Entree d argent' : 'Sortie d argent',
                      style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 30),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${isPositive ? '+' : '-'}${CurrencyFormatter.format(tx.amount)}',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: isPositive ? AppColors.success : color,
                ),
              ),
              const SizedBox(height: 6),
              _ReceiptStatusBadge(status: tx.status),
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    if (counterpartValue != null) ...[
                      _ReceiptDetailRow(counterpartLabel, counterpartValue),
                      const Divider(height: 22, thickness: 0.5),
                    ],
                    _ReceiptDetailRow(
                      'Montant',
                      CurrencyFormatter.format(tx.amount),
                    ),
                    if (tx.fee > 0) ...[
                      const Divider(height: 22, thickness: 0.5),
                      _ReceiptDetailRow(
                        'Frais',
                        CurrencyFormatter.format(tx.fee),
                        valueColor: AppColors.textSecondary,
                      ),
                    ],
                    if (!isPositive && tx.fee > 0) ...[
                      const Divider(height: 22, thickness: 0.5),
                      _ReceiptDetailRow(
                        'Total debite',
                        CurrencyFormatter.format(tx.amount + tx.fee),
                        bold: true,
                      ),
                    ],
                    if (tx.description?.trim().isNotEmpty == true) ...[
                      const Divider(height: 22, thickness: 0.5),
                      _ReceiptDetailRow('Note', tx.description!.trim()),
                    ],
                    const Divider(height: 22, thickness: 0.5),
                    hasReference
                        ? _CopyableReceiptRow(
                            label: 'Reference',
                            value: reference!,
                          )
                        : const _ReceiptDetailRow(
                            'Reference',
                            '—',
                            valueColor: AppColors.textHint,
                          ),
                    const Divider(height: 22, thickness: 0.5),
                    _ReceiptDetailRow(
                      'Date',
                      DateFormatter.formatDateTime(tx.createdAt),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              // Badge dossier existant
              if (existingDispute != null) ...[
                _DisputeBadge(dispute: existingDispute),
                const SizedBox(height: 12),
              ],
              // Bouton signaler (si éligible et pas déjà un dossier actif)
              if (canReportDispute(tx) &&
                  (existingDispute == null || existingDispute.isTerminal)) ...[
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    context.push(
                      AppRoutes.reportDispute,
                      extra: {
                        'transactionId': tx.id,
                        'transactionType': tx.type,
                        'transactionAmount': tx.amount,
                        'transactionReference': tx.reference,
                      },
                    );
                  },
                  icon: const Icon(Icons.flag_outlined, size: 16),
                  label: const Text('Signaler un problème'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 44),
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.error),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              AppButton(
                label: 'Fermer',
                onPressed: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  static Color _receiptColor(TransactionType type) {
    switch (type) {
      case TransactionType.transfer:
        return AppColors.transferColor;
      case TransactionType.deposit:
        return AppColors.depositColor;
      case TransactionType.withdrawal:
        return AppColors.withdrawColor;
      case TransactionType.merchantPayment:
        return AppColors.paymentColor;
      case TransactionType.reversal:
        return AppColors.primary;
      default:
        return AppColors.textSecondary;
    }
  }

  static IconData _receiptIcon(TransactionType type) {
    switch (type) {
      case TransactionType.transfer:
        return Icons.swap_horiz_rounded;
      case TransactionType.deposit:
        return Icons.add_circle_outline_rounded;
      case TransactionType.withdrawal:
        return Icons.arrow_circle_down_rounded;
      case TransactionType.merchantPayment:
        return Icons.store_outlined;
      case TransactionType.reversal:
        return Icons.undo_rounded;
      default:
        return Icons.receipt_outlined;
    }
  }

  static String _receiptTitle(TransactionModel tx) {
    switch (tx.type) {
      case TransactionType.transfer:
        return tx.direction == TransactionDirection.sent
            ? 'Transfert envoye'
            : 'Transfert recu';
      case TransactionType.deposit:
        // sent = agent a fait un cash-in pour un client
        // received = client a recu un depot especes
        return tx.direction == TransactionDirection.sent
            ? 'Depot traite'
            : 'Depot recu';
      case TransactionType.withdrawal:
        // sent = client a effectue un retrait QR
        // received = agent a traite un retrait QR client
        return tx.direction == TransactionDirection.sent
            ? 'Retrait effectue'
            : 'Retrait traite';
      case TransactionType.merchantPayment:
        return tx.direction == TransactionDirection.sent
            ? 'Paiement marchand'
            : 'Paiement recu';
      case TransactionType.reversal:
        return tx.direction == TransactionDirection.sent
            ? 'Reversal emis'
            : 'Reversal recu';
      default:
        return 'Transaction';
    }
  }

  static String _counterpartLabel(TransactionModel tx) {
    switch (tx.type) {
      case TransactionType.transfer:
        return tx.direction == TransactionDirection.sent
            ? 'Destinataire'
            : 'Expediteur';
      case TransactionType.deposit:
        return tx.direction == TransactionDirection.sent ? 'Client' : 'Agent';
      case TransactionType.withdrawal:
        return tx.direction == TransactionDirection.sent ? 'Agent' : 'Client';
      case TransactionType.merchantPayment:
        return tx.direction == TransactionDirection.sent
            ? 'Marchand'
            : 'Client';
      case TransactionType.reversal:
        return tx.direction == TransactionDirection.sent
            ? 'Beneficiaire rembourse'
            : 'Expediteur rembourse';
      default:
        return 'Interlocuteur';
    }
  }

  static String? _counterpartValue(TransactionModel tx) {
    switch (tx.type) {
      case TransactionType.transfer:
        if (tx.direction == TransactionDirection.sent) {
          return tx.receiverName ?? tx.receiverPhone;
        }
        return tx.senderName ?? tx.senderPhone;
      case TransactionType.deposit:
        if (tx.direction == TransactionDirection.sent) {
          return tx.receiverName ?? tx.receiverPhone;
        }
        return tx.agentName ?? tx.senderName ?? tx.senderPhone;
      case TransactionType.withdrawal:
        if (tx.direction == TransactionDirection.sent) {
          return tx.agentName ?? tx.receiverName ?? tx.receiverPhone;
        }
        return tx.senderName ?? tx.senderPhone;
      case TransactionType.merchantPayment:
        if (tx.direction == TransactionDirection.sent) {
          return tx.merchantName ?? tx.receiverName ?? tx.receiverPhone;
        }
        return tx.senderName ?? tx.senderPhone;
      case TransactionType.reversal:
        if (tx.direction == TransactionDirection.sent) {
          return tx.receiverName ?? tx.receiverPhone;
        }
        return tx.senderName ?? tx.senderPhone;
      default:
        return null;
    }
  }
}

class _ReceiptStatusBadge extends StatelessWidget {
  final TransactionStatus status;

  const _ReceiptStatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    Color color;
    String label;

    switch (status) {
      case TransactionStatus.success:
        color = AppColors.success;
        label = 'Reussi';
        break;
      case TransactionStatus.pending:
        color = AppColors.warning;
        label = 'En attente';
        break;
      case TransactionStatus.failed:
        color = AppColors.error;
        label = 'Echoue';
        break;
      case TransactionStatus.cancelled:
        color = AppColors.textHint;
        label = 'Annule';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _ReceiptDetailRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;

  const _ReceiptDetailRow(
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

class _DisputeBadge extends StatelessWidget {
  final MyDisputeEntry dispute;
  const _DisputeBadge({required this.dispute});

  @override
  Widget build(BuildContext context) {
    final color = _disputeStatusColor(dispute.status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.report_problem_outlined, color: color, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Dossier ${dispute.statusLabel}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                Text(
                  dispute.typeLabel,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _disputeStatusColor(String status) {
    switch (status) {
      case 'open':
        return AppColors.error;
      case 'investigating':
        return AppColors.warning;
      case 'resolved':
        return AppColors.success;
      case 'reversed':
        return AppColors.primary;
      default:
        return AppColors.textSecondary;
    }
  }
}

class _CopyableReceiptRow extends StatelessWidget {
  final String label;
  final String value;

  const _CopyableReceiptRow({required this.label, required this.value});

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
                      content: Text('Reference copiee'),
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
