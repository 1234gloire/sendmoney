import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/transaction_model.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/transaction_receipt_sheet.dart';
import '../providers/history_provider.dart';
import '../providers/my_disputes_provider.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      ref.read(historyProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(historyProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Historique'),
        actions: [
          IconButton(
            onPressed: _showFilterSheet,
            icon: Badge(
              isLabelVisible: state.hasActiveFilter,
              child: const Icon(Icons.filter_list_rounded),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref
            .read(historyProvider.notifier)
            .load(
              filterType: state.filterType,
              filterStatus: state.filterStatus,
            ),
        child: _buildBody(state),
      ),
    );
  }

  Widget _buildBody(HistoryState state) {
    final disputeMap = ref.watch(
      myDisputesProvider.select((s) => s.byTransactionId),
    );
    if (state.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.wifi_off_rounded,
              size: 48,
              color: AppColors.textHint,
            ),
            const SizedBox(height: 12),
            Text(
              state.error!,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => ref.read(historyProvider.notifier).load(),
              child: const Text('Réessayer'),
            ),
          ],
        ),
      );
    }

    if (state.transactions.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 64,
              color: AppColors.textHint,
            ),
            SizedBox(height: 16),
            Text(
              'Aucune transaction trouvée',
              style: TextStyle(fontSize: 16, color: AppColors.textSecondary),
            ),
          ],
        ),
      );
    }

    final grouped = _groupByDate(state.transactions);

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      itemCount:
          grouped.length +
          (state.isLoadingMore ? 1 : 0) +
          (!state.hasMore && state.transactions.isNotEmpty ? 1 : 0),
      itemBuilder: (_, i) {
        if (i == grouped.length) {
          if (state.isLoadingMore) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            );
          }
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(
              child: Text(
                'Toutes les transactions chargées',
                style: TextStyle(fontSize: 12, color: AppColors.textHint),
              ),
            ),
          );
        }

        final item = grouped[i];
        if (item is String) {
          return Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 8, left: 4),
            child: Text(
              item,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          );
        }
        final tx = item as TransactionModel;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _TransactionTile(
            transaction: tx,
            dispute: disputeMap[tx.id],
            onTap: () => _showReceiptSheet(tx),
          ),
        );
      },
    );
  }

  /// Grouper les transactions par période (Aujourd'hui, Hier, Cette semaine, Ce mois, Plus ancien)
  List<dynamic> _groupByDate(List<TransactionModel> transactions) {
    final result = <dynamic>[];
    String? lastLabel;

    for (final tx in transactions) {
      final label = _dateLabel(tx.createdAt);
      if (label != lastLabel) {
        result.add(label);
        lastLabel = label;
      }
      result.add(tx);
    }
    return result;
  }

  String _dateLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final txDay = DateTime(date.year, date.month, date.day);
    final diff = today.difference(txDay).inDays;

    if (diff == 0) return 'Aujourd\'hui';
    if (diff == 1) return 'Hier';
    if (diff <= 7) return 'Cette semaine';
    if (diff <= 30) return 'Ce mois';
    return 'Plus ancien';
  }

  void _showReceiptSheet(TransactionModel tx) {
    showTransactionReceiptSheet(context, tx);
  }

  void _showFilterSheet() {
    final state = ref.read(historyProvider);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _FilterSheet(
        selectedType: state.filterType,
        selectedStatus: state.filterStatus,
        onApply: (type, status) {
          Navigator.pop(context);
          ref
              .read(historyProvider.notifier)
              .load(filterType: type, filterStatus: status);
        },
        onClear: () {
          Navigator.pop(context);
          ref.read(historyProvider.notifier).load();
        },
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  final TransactionModel transaction;
  final MyDisputeEntry? dispute;
  final VoidCallback? onTap;
  const _TransactionTile({required this.transaction, this.dispute, this.onTap});

  @override
  Widget build(BuildContext context) {
    final tx = transaction;
    final isReceived = tx.direction == TransactionDirection.received;
    final color = _getColor(tx.type);
    final icon = _getIcon(tx.type);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Ink(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.divider),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _getTitle(tx),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _getSubtitle(tx),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    DateFormatter.formatTime(tx.createdAt),
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textHint,
                    ),
                  ),
                  if (dispute != null) ...[
                    const SizedBox(height: 5),
                    _DisputeChip(status: dispute!.status),
                  ],
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${isReceived ? '+' : '-'}${CurrencyFormatter.format(tx.amount)}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isReceived
                        ? AppColors.success
                        : AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                _StatusBadge(status: tx.status),
                if (tx.fee > 0) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Frais: ${CurrencyFormatter.format(tx.fee)}',
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppColors.textHint,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Color _getColor(TransactionType type) {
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

  IconData _getIcon(TransactionType type) {
    switch (type) {
      case TransactionType.transfer:
        return Icons.swap_horiz_rounded;
      case TransactionType.deposit:
        return transaction.direction == TransactionDirection.sent
            ? Icons.arrow_circle_up_rounded
            : Icons.add_circle_outline_rounded;
      case TransactionType.withdrawal:
        return transaction.direction == TransactionDirection.received
            ? Icons.qr_code_scanner_rounded
            : Icons.arrow_circle_down_rounded;
      case TransactionType.merchantPayment:
        return Icons.store_outlined;
      case TransactionType.reversal:
        return Icons.undo_rounded;
      default:
        return Icons.receipt_outlined;
    }
  }

  String _getTitle(TransactionModel tx) {
    switch (tx.type) {
      case TransactionType.transfer:
        return tx.direction == TransactionDirection.sent
            ? (tx.receiverName ?? tx.receiverPhone ?? 'Transfert envoyé')
            : (tx.senderName ?? tx.senderPhone ?? 'Transfert reçu');
      case TransactionType.deposit:
        // sent = agent → affiche le client servi
        // received = client → affiche l'agent source
        return tx.direction == TransactionDirection.sent
            ? (tx.receiverName ?? tx.receiverPhone ?? 'Client')
            : (tx.agentName ?? tx.senderName ?? tx.senderPhone ?? 'Agent');
      case TransactionType.withdrawal:
        // sent = client → affiche l'agent chez qui le retrait a eu lieu
        // received = agent → affiche le client qui a retiré
        return tx.direction == TransactionDirection.sent
            ? (tx.agentName ?? tx.receiverName ?? tx.receiverPhone ?? 'Agent')
            : (tx.senderName ?? tx.senderPhone ?? 'Client');
      case TransactionType.merchantPayment:
        return tx.direction == TransactionDirection.sent
            ? (tx.merchantName ??
                  tx.receiverName ??
                  tx.receiverPhone ??
                  'Marchand')
            : (tx.senderName ?? tx.senderPhone ?? 'Client');
      case TransactionType.reversal:
        return tx.direction == TransactionDirection.sent
            ? (tx.receiverName ?? tx.receiverPhone ?? 'Remboursement envoye')
            : (tx.senderName ?? tx.senderPhone ?? 'Remboursement recu');
      default:
        return 'Transaction';
    }
  }

  String _getSubtitle(TransactionModel tx) {
    switch (tx.type) {
      case TransactionType.transfer:
        return tx.direction == TransactionDirection.sent
            ? 'Transfert envoyé'
            : 'Transfert reçu';
      case TransactionType.deposit:
        return tx.direction == TransactionDirection.sent
            ? 'Cash-in · Dépôt traité'
            : 'Dépôt espèces reçu';
      case TransactionType.withdrawal:
        return tx.direction == TransactionDirection.sent
            ? 'Retrait effectué'
            : 'Retrait traité';
      case TransactionType.merchantPayment:
        return tx.direction == TransactionDirection.sent
            ? (tx.description ?? 'Paiement QR')
            : 'Paiement reçu';
      case TransactionType.reversal:
        return 'Correction backoffice';
      default:
        return '';
    }
  }
}

class _DisputeChip extends StatelessWidget {
  final String status;
  const _DisputeChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = _color();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.flag_rounded, size: 10, color: color),
          const SizedBox(width: 3),
          Text(
            _label(),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Color _color() {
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

  String _label() {
    switch (status) {
      case 'open':
        return 'Incident ouvert';
      case 'investigating':
        return 'En cours';
      case 'resolved':
        return 'Résolu';
      case 'rejected':
        return 'Rejeté';
      case 'reversed':
        return 'Reversé';
      default:
        return 'Incident';
    }
  }
}

class _StatusBadge extends StatelessWidget {
  final TransactionStatus status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    Color color;
    String label;
    switch (status) {
      case TransactionStatus.success:
        color = AppColors.success;
        label = 'Réussi';
        break;
      case TransactionStatus.pending:
        color = AppColors.warning;
        label = 'En attente';
        break;
      case TransactionStatus.failed:
        color = AppColors.error;
        label = 'Échoué';
        break;
      case TransactionStatus.cancelled:
        color = AppColors.textHint;
        label = 'Annulé';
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

class _FilterSheet extends StatefulWidget {
  final TransactionType? selectedType;
  final TransactionStatus? selectedStatus;
  final Function(TransactionType?, TransactionStatus?) onApply;
  final VoidCallback onClear;

  const _FilterSheet({
    required this.selectedType,
    required this.selectedStatus,
    required this.onApply,
    required this.onClear,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  TransactionType? _type;
  TransactionStatus? _status;

  @override
  void initState() {
    super.initState();
    _type = widget.selectedType;
    _status = widget.selectedStatus;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Filtrer les transactions',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 20),
          const Text(
            'Type',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chip(
                'Transfert',
                TransactionType.transfer,
                _type == TransactionType.transfer,
              ),
              _chip(
                'Dépôt',
                TransactionType.deposit,
                _type == TransactionType.deposit,
              ),
              _chip(
                'Retrait',
                TransactionType.withdrawal,
                _type == TransactionType.withdrawal,
              ),
              _chip(
                'Paiement QR',
                TransactionType.merchantPayment,
                _type == TransactionType.merchantPayment,
              ),
              _chip(
                'Reversal',
                TransactionType.reversal,
                _type == TransactionType.reversal,
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Text(
            'Statut',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              _statusChip(
                'Réussi',
                TransactionStatus.success,
                _status == TransactionStatus.success,
              ),
              _statusChip(
                'En attente',
                TransactionStatus.pending,
                _status == TransactionStatus.pending,
              ),
              _statusChip(
                'Échoué',
                TransactionStatus.failed,
                _status == TransactionStatus.failed,
              ),
            ],
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: widget.onClear,
                  child: const Text('Réinitialiser'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => widget.onApply(_type, _status),
                  child: const Text('Appliquer'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _chip(String label, TransactionType type, bool selected) {
    return GestureDetector(
      onTap: () => setState(() => _type = selected ? null : type),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.background,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: selected ? Colors.white : AppColors.textPrimary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _statusChip(String label, TransactionStatus status, bool selected) {
    return GestureDetector(
      onTap: () => setState(() => _status = selected ? null : status),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.secondary : AppColors.background,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.secondary : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: selected ? Colors.white : AppColors.textPrimary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
