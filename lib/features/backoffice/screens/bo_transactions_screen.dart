import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/backoffice_provider.dart';
import 'backoffice_shell.dart';

class BoTransactionsScreen extends ConsumerStatefulWidget {
  const BoTransactionsScreen({super.key});

  @override
  ConsumerState<BoTransactionsScreen> createState() =>
      _BoTransactionsScreenState();
}

class _BoTransactionsScreenState extends ConsumerState<BoTransactionsScreen> {
  String? _type;
  String? _status;
  String? _period;

  void _apply() {
    final range = _dateRangeFor(_period);
    ref
        .read(boTransactionsProvider.notifier)
        .setFilters(
          type: _type,
          status: _status,
          dateFrom: range?.start,
          dateTo: range?.end,
        );
  }

  DateTimeRange? _dateRangeFor(String? period) {
    if (period == null) return null;

    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);

    switch (period) {
      case 'today':
        return DateTimeRange(start: todayStart, end: todayEnd);
      case '7d':
        return DateTimeRange(
          start: todayStart.subtract(const Duration(days: 6)),
          end: todayEnd,
        );
      case '30d':
        return DateTimeRange(
          start: todayStart.subtract(const Duration(days: 29)),
          end: todayEnd,
        );
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(boTransactionsProvider);

    return Column(
      children: [
        // Filter bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          color: Colors.white,
          child: Row(
            children: [
              _FilterDrop(
                value: _type,
                hint: 'Type',
                items: const {
                  'transfer': 'Transfert',
                  'cashin': 'Dépôt',
                  'cashout': 'Retrait',
                  'payment': 'Paiement',
                  'adjustment_credit': 'Ajust. crédit',
                  'adjustment_debit': 'Ajust. débit',
                },
                onChanged: (v) {
                  setState(() => _type = v);
                  _apply();
                },
              ),
              const SizedBox(width: 12),
              _FilterDrop(
                value: _status,
                hint: 'Statut',
                items: const {
                  'completed': 'Complété',
                  'pending': 'En attente',
                  'failed': 'Échoué',
                },
                onChanged: (v) {
                  setState(() => _status = v);
                  _apply();
                },
              ),
              const SizedBox(width: 12),
              _FilterDrop(
                value: _period,
                hint: 'Période',
                items: const {
                  'today': 'Aujourd’hui',
                  '7d': '7 derniers jours',
                  '30d': '30 derniers jours',
                },
                onChanged: (v) {
                  setState(() => _period = v);
                  _apply();
                },
              ),
              const SizedBox(width: 12),
              if (_type != null || _status != null || _period != null)
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _type = null;
                      _status = null;
                      _period = null;
                    });
                    _apply();
                  },
                  icon: const Icon(Icons.clear_rounded, size: 16),
                  label: const Text('Effacer'),
                ),
              const Spacer(),
              IconButton(
                onPressed: () => _exportCsv(context, state.items),
                icon: const Icon(Icons.download_rounded, size: 20),
                tooltip: 'Exporter CSV',
              ),
              IconButton(
                onPressed: () =>
                    ref.read(boTransactionsProvider.notifier).load(),
                icon: const Icon(Icons.refresh_rounded, size: 20),
                tooltip: 'Actualiser',
              ),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          color: const Color(0xFFF8F9FC),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _SummaryPill(
                icon: Icons.receipt_long_outlined,
                label: '${state.total} transaction(s)',
              ),
              if (_type != null)
                _SummaryPill(
                  icon: Icons.category_outlined,
                  label: 'Type: ${_typeLabel(_type!)}',
                ),
              if (_status != null)
                _SummaryPill(
                  icon: Icons.task_alt_outlined,
                  label: 'Statut: ${_statusLabel(_status!)}',
                ),
              if (_period != null)
                _SummaryPill(
                  icon: Icons.date_range_outlined,
                  label: 'Période: ${_periodLabel(_period!)}',
                ),
            ],
          ),
        ),
        // Header row
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          color: const Color(0xFFF8F9FC),
          child: Row(
            children: [
              _H('Référence', 160),
              _H('Type', 120),
              _H('Expéditeur', 160),
              _H('Destinataire', 160),
              _H('Montant', 110),
              _H('Frais', 80),
              _H('Statut', 90),
              _H('Date', 130),
            ],
          ),
        ),
        // Rows
        Expanded(
          child: state.isLoading
              ? const Center(child: CircularProgressIndicator())
              : state.error != null
              ? Center(
                  child: Text(
                    state.error!,
                    style: const TextStyle(color: AppColors.error),
                  ),
                )
              : state.items.isEmpty
              ? const Center(
                  child: Text(
                    'Aucune transaction',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  itemCount: state.items.length,
                  itemBuilder: (_, i) => _TxRow(
                    entry: state.items[i],
                    onTap: () => _showTxDetailDialog(context, state.items[i]),
                  ),
                ),
        ),
        Container(
          color: Colors.white,
          child: BoPagination(
            page: state.page,
            totalPages: state.totalPages,
            total: state.total,
            onPrev: state.hasPrev
                ? () => ref
                      .read(boTransactionsProvider.notifier)
                      .load(page: state.page - 1)
                : null,
            onNext: state.hasNext
                ? () => ref
                      .read(boTransactionsProvider.notifier)
                      .load(page: state.page + 1)
                : null,
          ),
        ),
      ],
    );
  }

  Future<void> _exportCsv(BuildContext ctx, List<BoTxEntry> items) async {
    if (items.isEmpty) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        const SnackBar(content: Text('Aucune transaction à exporter')),
      );
      return;
    }

    // Build CSV
    final buf = StringBuffer();
    buf.writeln(
      'Référence,Type,Statut,Montant,Frais,Devise,'
      'Expéditeur,Tél expéditeur,Destinataire,Tél destinataire,'
      'Description,Date',
    );
    for (final t in items) {
      buf.writeln([
        _csvField(t.reference),
        _csvField(_typeLabel(t.type)),
        _csvField(_statusLabel(t.status)),
        t.amount.toStringAsFixed(2),
        t.fees.toStringAsFixed(2),
        t.currency,
        _csvField(t.senderName ?? ''),
        _csvField(t.senderPhone ?? ''),
        _csvField(t.receiverName ?? ''),
        _csvField(t.receiverPhone ?? ''),
        _csvField(t.description ?? ''),
        t.createdAt.toIso8601String(),
      ].join(','));
    }

    try {
      final dir = await getTemporaryDirectory();
      final now = DateTime.now();
      final filename =
          'transactions_${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}.csv';
      final file = File('${dir.path}/$filename');
      await file.writeAsString(buf.toString(), flush: true);

      await Share.shareXFiles(
        [XFile(file.path, mimeType: 'text/csv')],
        subject: 'Export transactions SendMoney',
      );
    } catch (e) {
      if (!ctx.mounted) return;
      ScaffoldMessenger.of(ctx).showSnackBar(
        SnackBar(
          content: Text('Erreur export : $e'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  String _csvField(String value) {
    final escaped = value.replaceAll('"', '""');
    return '"$escaped"';
  }
}

class _TxRow extends StatelessWidget {
  final BoTxEntry entry;
  final VoidCallback onTap;

  const _TxRow({required this.entry, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = _typeColor(entry.type);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: AppColors.divider, width: 1),
            ),
          ),
          child: Row(
            children: [
              _Cell(
                entry.reference,
                160,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              _Cell(
                _typeLabel(entry.type),
                120,
                style: TextStyle(
                  fontSize: 11,
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
              _Cell(entry.senderName ?? '—', 160),
              _Cell(entry.receiverName ?? '—', 160),
              _Cell(
                '${entry.amount.toStringAsFixed(0)} FCFA',
                110,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
              _Cell(entry.fees > 0 ? entry.fees.toStringAsFixed(0) : '—', 80),
              SizedBox(
                width: 90,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: _statusColor(entry.status).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    _statusLabel(entry.status),
                    style: TextStyle(
                      fontSize: 11,
                      color: _statusColor(entry.status),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              _Cell(_fmtDate(entry.createdAt), 130),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _showTxDetailDialog(BuildContext context, BoTxEntry entry) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _TxDetailDialog(entry: entry),
        ),
      ),
    ),
  );
}

class _TxDetailDialog extends StatelessWidget {
  final BoTxEntry entry;

  const _TxDetailDialog({required this.entry});

  @override
  Widget build(BuildContext context) {
    final typeColor = _typeColor(entry.type);
    final statusColor = _statusColor(entry.status);
    final totalDebit = entry.amount + entry.fees;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Détail transaction',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _txNarrative(entry),
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            _Badge(label: _typeLabel(entry.type), color: typeColor),
            const SizedBox(width: 8),
            _Badge(label: _statusLabel(entry.status), color: statusColor),
          ],
        ),
        const SizedBox(height: 18),
        BoCard(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Expanded(
                child: _ValueBlock(
                  label: 'Montant',
                  value: '${entry.amount.toStringAsFixed(0)} ${entry.currency}',
                  color: typeColor,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _ValueBlock(
                  label: 'Frais',
                  value: '${entry.fees.toStringAsFixed(0)} ${entry.currency}',
                  color: AppColors.warning,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _ValueBlock(
                  label: 'Total débité',
                  value: '${totalDebit.toStringAsFixed(0)} ${entry.currency}',
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        BoCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DetailRow(
                label: 'Référence',
                value: entry.reference.isEmpty ? '—' : entry.reference,
                copyValue: entry.reference.isEmpty ? null : entry.reference,
              ),
              _DetailRow(
                label: 'Expéditeur',
                value: _partyValue(entry.senderName, entry.senderPhone),
              ),
              _DetailRow(
                label: 'Destinataire',
                value: _partyValue(entry.receiverName, entry.receiverPhone),
              ),
              _DetailRow(label: 'Date', value: _fmtDate(entry.createdAt)),
              if ((entry.description ?? '').trim().isNotEmpty)
                _DetailRow(
                  label: 'Description',
                  value: entry.description!.trim(),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
            label: const Text('Fermer'),
          ),
        ),
      ],
    );
  }
}

class _ValueBlock extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _ValueBlock({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final String? copyValue;

  const _DetailRow({required this.label, required this.value, this.copyValue});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          if (copyValue != null) ...[
            const SizedBox(width: 8),
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: copyValue!));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Valeur copiée')),
                  );
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(
                  Icons.copy_rounded,
                  size: 14,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _H extends StatelessWidget {
  final String label;
  final double width;
  const _H(this.label, this.width);
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  final String text;
  final double width;
  final TextStyle? style;
  const _Cell(this.text, this.width, {this.style});
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Text(
        text,
        style:
            style ??
            const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _FilterDrop extends StatelessWidget {
  final String? value;
  final String hint;
  final Map<String, String> items;
  final ValueChanged<String?> onChanged;
  const _FilterDrop({
    required this.value,
    required this.hint,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: value,
        hint: Text(hint, style: const TextStyle(fontSize: 13)),
        isDense: true,
        borderRadius: BorderRadius.circular(8),
        items: [
          DropdownMenuItem<String>(
            value: null,
            child: Text('Tous ($hint)', style: const TextStyle(fontSize: 13)),
          ),
          ...items.entries.map(
            (e) => DropdownMenuItem<String>(
              value: e.key,
              child: Text(e.value, style: const TextStyle(fontSize: 13)),
            ),
          ),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

class _SummaryPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _SummaryPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.textSecondary),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;

  const _Badge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

String _typeLabel(String type) {
  const labels = {
    'transfer': 'Transfert',
    'cashin': 'Dépôt',
    'cashout': 'Retrait',
    'payment': 'Paiement',
    'adjustment_credit': 'Ajust.+',
    'adjustment_debit': 'Ajust.-',
  };
  return labels[type] ?? type;
}

Color _typeColor(String type) {
  switch (type) {
    case 'transfer':
      return AppColors.transferColor;
    case 'cashin':
      return AppColors.depositColor;
    case 'cashout':
      return AppColors.withdrawColor;
    case 'payment':
      return AppColors.paymentColor;
    case 'adjustment_credit':
      return AppColors.success;
    case 'adjustment_debit':
      return AppColors.error;
    default:
      return AppColors.textSecondary;
  }
}

Color _statusColor(String s) {
  switch (s) {
    case 'completed':
      return AppColors.success;
    case 'failed':
      return AppColors.error;
    default:
      return AppColors.warning;
  }
}

String _statusLabel(String s) {
  switch (s) {
    case 'completed':
      return 'Complété';
    case 'failed':
      return 'Échoué';
    default:
      return 'En attente';
  }
}

String _periodLabel(String period) {
  switch (period) {
    case 'today':
      return 'Aujourd’hui';
    case '7d':
      return '7 derniers jours';
    case '30d':
      return '30 derniers jours';
    default:
      return period;
  }
}

String _partyValue(String? name, String? phone) {
  final normalizedName = (name ?? '').trim();
  final normalizedPhone = (phone ?? '').trim();
  if (normalizedName.isEmpty && normalizedPhone.isEmpty) return '—';
  if (normalizedName.isEmpty) return normalizedPhone;
  if (normalizedPhone.isEmpty) return normalizedName;
  return '$normalizedName • $normalizedPhone';
}

String _txNarrative(BoTxEntry entry) {
  switch (entry.type) {
    case 'transfer':
      return 'Transfert entre comptes wallet';
    case 'cashin':
      return 'Dépôt traité par un agent';
    case 'cashout':
      return 'Retrait traité par un agent';
    case 'payment':
      return 'Paiement marchand';
    case 'adjustment_credit':
      return 'Ajustement manuel créditeur';
    case 'adjustment_debit':
      return 'Ajustement manuel débiteur';
    default:
      return 'Mouvement financier';
  }
}

String _fmtDate(DateTime dt) {
  final l = dt.toLocal();
  return '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')} ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}
