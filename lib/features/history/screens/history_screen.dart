import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/models/transaction_model.dart';
import '../../../core/utils/formatters.dart';
import '../../wallet/providers/wallet_provider.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  TransactionType? _filterType;
  TransactionStatus? _filterStatus;

  @override
  Widget build(BuildContext context) {
    final walletState = ref.watch(walletProvider);
    final allTx = walletState.recentTransactions;

    final filtered = allTx.where((tx) {
      if (_filterType != null && tx.type != _filterType!) return false;
      if (_filterStatus != null && tx.status != _filterStatus!) return false;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Historique'),
        actions: [
          IconButton(
            onPressed: _showFilterSheet,
            icon: Badge(
              isLabelVisible: _filterType != null || _filterStatus != null,
              child: const Icon(Icons.filter_list_rounded),
            ),
          ),
        ],
      ),
      body: filtered.isEmpty
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.receipt_long_outlined, size: 64, color: AppColors.textHint),
                  SizedBox(height: 16),
                  Text('Aucune transaction trouvée', style: TextStyle(fontSize: 16, color: AppColors.textSecondary)),
                ],
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: filtered.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) => _TransactionTile(transaction: filtered[i]),
            ),
    );
  }

  void _showFilterSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _FilterSheet(
        selectedType: _filterType,
        selectedStatus: _filterStatus,
        onApply: (type, status) {
          setState(() { _filterType = type; _filterStatus = status; });
          Navigator.pop(context);
        },
        onClear: () {
          setState(() { _filterType = null; _filterStatus = null; });
          Navigator.pop(context);
        },
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  final TransactionModel transaction;

  const _TransactionTile({required this.transaction});

  @override
  Widget build(BuildContext context) {
    final tx = transaction;
    final isReceived = tx.direction == TransactionDirection.received;
    final color = _getColor(tx.type);
    final icon = _getIcon(tx.type);
    final title = _getTitle(tx);
    final subtitle = _getSubtitle(tx);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          Container(
            width: 48, height: 48,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                const SizedBox(height: 4),
                Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                const SizedBox(height: 4),
                Text(DateFormatter.formatDateTime(tx.createdAt), style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${isReceived ? '+' : '-'}${CurrencyFormatter.format(tx.amount)}',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: isReceived ? AppColors.success : AppColors.textPrimary),
              ),
              const SizedBox(height: 4),
              _StatusBadge(status: tx.status),
              if (tx.fee > 0) ...[
                const SizedBox(height: 2),
                Text('Frais: ${CurrencyFormatter.format(tx.fee)}', style: const TextStyle(fontSize: 10, color: AppColors.textHint)),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Color _getColor(TransactionType type) {
    switch (type) {
      case TransactionType.transfer: return AppColors.transferColor;
      case TransactionType.deposit: return AppColors.depositColor;
      case TransactionType.withdrawal: return AppColors.withdrawColor;
      case TransactionType.merchantPayment: return AppColors.paymentColor;
      default: return AppColors.textSecondary;
    }
  }

  IconData _getIcon(TransactionType type) {
    switch (type) {
      case TransactionType.transfer: return Icons.swap_horiz_rounded;
      case TransactionType.deposit: return Icons.add_circle_outline_rounded;
      case TransactionType.withdrawal: return Icons.arrow_circle_down_rounded;
      case TransactionType.merchantPayment: return Icons.store_outlined;
      default: return Icons.receipt_outlined;
    }
  }

  String _getTitle(TransactionModel tx) {
    switch (tx.type) {
      case TransactionType.transfer:
        return tx.direction == TransactionDirection.sent
            ? (tx.receiverName ?? tx.receiverPhone ?? 'Transfert envoyé')
            : (tx.senderName ?? tx.senderPhone ?? 'Transfert reçu');
      case TransactionType.deposit: return tx.agentName ?? 'Dépôt agent';
      case TransactionType.withdrawal: return tx.agentName ?? 'Retrait agent';
      case TransactionType.merchantPayment: return tx.merchantName ?? 'Paiement marchand';
      default: return 'Transaction';
    }
  }

  String _getSubtitle(TransactionModel tx) {
    switch (tx.type) {
      case TransactionType.transfer: return tx.direction == TransactionDirection.sent ? 'Transfert envoyé' : 'Transfert reçu';
      case TransactionType.deposit: return 'Dépôt espèces';
      case TransactionType.withdrawal: return 'Retrait espèces';
      case TransactionType.merchantPayment: return tx.description ?? 'Paiement QR';
      default: return '';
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
      case TransactionStatus.success: color = AppColors.success; label = 'Réussi'; break;
      case TransactionStatus.pending: color = AppColors.warning; label = 'En attente'; break;
      case TransactionStatus.failed: color = AppColors.error; label = 'Échoué'; break;
      case TransactionStatus.cancelled: color = AppColors.textHint; label = 'Annulé'; break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w600)),
    );
  }
}

class _FilterSheet extends StatefulWidget {
  final TransactionType? selectedType;
  final TransactionStatus? selectedStatus;
  final Function(TransactionType?, TransactionStatus?) onApply;
  final VoidCallback onClear;

  const _FilterSheet({required this.selectedType, required this.selectedStatus, required this.onApply, required this.onClear});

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
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Filtrer les transactions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 20),
          const Text('Type', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              _chip('Transfert', TransactionType.transfer, _type == TransactionType.transfer),
              _chip('Dépôt', TransactionType.deposit, _type == TransactionType.deposit),
              _chip('Retrait', TransactionType.withdrawal, _type == TransactionType.withdrawal),
              _chip('Paiement QR', TransactionType.merchantPayment, _type == TransactionType.merchantPayment),
            ],
          ),
          const SizedBox(height: 20),
          const Text('Statut', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              _statusChip('Réussi', TransactionStatus.success, _status == TransactionStatus.success),
              _statusChip('En attente', TransactionStatus.pending, _status == TransactionStatus.pending),
              _statusChip('Échoué', TransactionStatus.failed, _status == TransactionStatus.failed),
            ],
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(child: OutlinedButton(onPressed: widget.onClear, child: const Text('Réinitialiser'))),
              const SizedBox(width: 12),
              Expanded(child: ElevatedButton(onPressed: () => widget.onApply(_type, _status), child: const Text('Appliquer'))),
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
          border: Border.all(color: selected ? AppColors.primary : AppColors.border),
        ),
        child: Text(label, style: TextStyle(fontSize: 13, color: selected ? Colors.white : AppColors.textPrimary, fontWeight: FontWeight.w500)),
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
          border: Border.all(color: selected ? AppColors.secondary : AppColors.border),
        ),
        child: Text(label, style: TextStyle(fontSize: 13, color: selected ? Colors.white : AppColors.textPrimary, fontWeight: FontWeight.w500)),
      ),
    );
  }
}
