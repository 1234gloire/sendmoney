import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../providers/dispute_provider.dart';

class BoDisputeDetailScreen extends ConsumerWidget {
  final String disputeId;
  const BoDisputeDetailScreen({super.key, required this.disputeId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(boDisputeDetailProvider(disputeId));

    if (state.isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (state.error != null || state.detail == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Dossier')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: AppColors.error, size: 48),
              const SizedBox(height: 12),
              Text(
                state.error ?? 'Dossier introuvable',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.error),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => ref
                    .read(boDisputeDetailProvider(disputeId).notifier)
                    .load(),
                child: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }

    final detail = state.detail!;
    final dispute = detail.dispute;
    final isTerminal = dispute.status.isTerminal;

    return Scaffold(
      appBar: AppBar(
        title: Text('Dossier #${dispute.id.substring(0, 8).toUpperCase()}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref
                .read(boDisputeDetailProvider(disputeId).notifier)
                .load(),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Status + type header
          _StatusHeader(dispute: dispute),
          const SizedBox(height: 16),

          // Transaction info
          _TxCard(dispute: dispute, receiverName: detail.txReceiverName),
          const SizedBox(height: 12),

          // Reporter info
          _ReporterCard(dispute: dispute),
          const SizedBox(height: 12),

          // Description
          _InfoCard(
            title: 'Description du problème',
            child: Text(
              dispute.description,
              style: const TextStyle(fontSize: 13, height: 1.5),
            ),
          ),
          const SizedBox(height: 12),

          // Reversal info (if done)
          if (detail.reversalId != null) ...[
            _ReversalCard(detail: detail),
            const SizedBox(height: 12),
          ],

          // Resolution note
          if (dispute.resolutionNote != null &&
              dispute.resolutionNote!.isNotEmpty) ...[
            _InfoCard(
              title: 'Note de résolution',
              child: Text(
                dispute.resolutionNote!,
                style: const TextStyle(fontSize: 13, height: 1.5),
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Notes thread
          _NotesSection(notes: detail.notes),
          const SizedBox(height: 16),

          // Actions
          if (!isTerminal) ...[
            _ActionsSection(disputeId: disputeId, dispute: dispute),
            const SizedBox(height: 32),
          ],
        ],
      ),
    );
  }
}

// ─── Status Header ────────────────────────────────────────────────────────────

class _StatusHeader extends StatelessWidget {
  final DisputeModel dispute;
  const _StatusHeader({required this.dispute});

  @override
  Widget build(BuildContext context) {
    final statusColor = _statusColor(dispute.status);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: statusColor.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(_statusIcon(dispute.status), color: statusColor, size: 28),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dispute.status.label,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: statusColor,
                  ),
                ),
                Text(
                  dispute.type.label,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Text(
            _formatDate(dispute.createdAt),
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textHint,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Transaction Card ─────────────────────────────────────────────────────────

class _TxCard extends StatelessWidget {
  final DisputeModel dispute;
  final String? receiverName;
  const _TxCard({required this.dispute, this.receiverName});

  @override
  Widget build(BuildContext context) {
    return _InfoCard(
      title: 'Transaction concernée',
      child: Column(
        children: [
          _Row('Référence', dispute.txReference ?? '—', mono: true),
          _Row('Montant', CurrencyFormatter.format(dispute.txAmount)),
          _Row('Type', _txTypeLabel(dispute.txType)),
          if (receiverName != null) _Row('Destinataire', receiverName!),
          _Row('Date', _formatDate(dispute.txDate)),
        ],
      ),
    );
  }
}

// ─── Reporter Card ────────────────────────────────────────────────────────────

class _ReporterCard extends StatelessWidget {
  final DisputeModel dispute;
  const _ReporterCard({required this.dispute});

  @override
  Widget build(BuildContext context) {
    return _InfoCard(
      title: 'Client',
      child: Column(
        children: [
          _Row('Nom', dispute.reporterName ?? '—'),
          if (dispute.reporterPhone != null)
            _Row('Téléphone', dispute.reporterPhone!),
          if (dispute.assignedName != null)
            _Row('Assigné à', dispute.assignedName!),
        ],
      ),
    );
  }
}

// ─── Reversal Card ────────────────────────────────────────────────────────────

class _ReversalCard extends StatelessWidget {
  final DisputeDetail detail;
  const _ReversalCard({required this.detail});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.undo_rounded,
                color: AppColors.primary,
                size: 18,
              ),
              const SizedBox(width: 8),
              const Text(
                'Reversal exécuté',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              if (detail.reversalDate != null)
                Text(
                  _formatDate(detail.reversalDate!),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textHint,
                  ),
                ),
            ],
          ),
          if (detail.reversalReason != null) ...[
            const SizedBox(height: 6),
            Text(
              detail.reversalReason!,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (detail.reversalExecutedBy != null) ...[
            const SizedBox(height: 4),
            Text(
              'Par : ${detail.reversalExecutedBy}',
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textHint,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Notes Section ────────────────────────────────────────────────────────────

class _NotesSection extends StatelessWidget {
  final List<DisputeNote> notes;
  const _NotesSection({required this.notes});

  @override
  Widget build(BuildContext context) {
    if (notes.isEmpty) return const SizedBox.shrink();
    return _InfoCard(
      title: 'Notes internes (${notes.length})',
      child: Column(
        children: notes.map((n) => _NoteItem(note: n)).toList(),
      ),
    );
  }
}

class _NoteItem extends StatelessWidget {
  final DisputeNote note;
  const _NoteItem({required this.note});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: note.isInternal
              ? AppColors.warning.withValues(alpha: 0.06)
              : AppColors.background,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: note.isInternal
                ? AppColors.warning.withValues(alpha: 0.25)
                : AppColors.divider,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  note.authorName,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 8),
                if (note.isInternal)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'interne',
                      style: TextStyle(
                        fontSize: 10,
                        color: AppColors.warning,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const Spacer(),
                Text(
                  _formatDate(note.createdAt),
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.textHint,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              note.content,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Actions Section ──────────────────────────────────────────────────────────

class _ActionsSection extends ConsumerWidget {
  final String disputeId;
  final DisputeModel dispute;
  const _ActionsSection({
    required this.disputeId,
    required this.dispute,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Actions',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        // Add note
        OutlinedButton.icon(
          onPressed: () => _showAddNoteDialog(context, ref),
          icon: const Icon(Icons.edit_note_rounded, size: 18),
          label: const Text('Ajouter une note'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 44),
          ),
        ),
        const SizedBox(height: 8),
        // Change status
        if (dispute.status == DisputeStatus.open) ...[
          OutlinedButton.icon(
            onPressed: () => _changeStatus(
              context, ref, DisputeStatus.investigating,
            ),
            icon: const Icon(Icons.search_rounded, size: 18),
            label: const Text('Passer en cours d\'investigation'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 44),
              foregroundColor: AppColors.warning,
            ),
          ),
          const SizedBox(height: 8),
        ],
        OutlinedButton.icon(
          onPressed: () => _changeStatus(
            context, ref, DisputeStatus.resolved,
          ),
          icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
          label: const Text('Marquer comme résolu'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 44),
            foregroundColor: AppColors.success,
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _changeStatus(
            context, ref, DisputeStatus.rejected,
          ),
          icon: const Icon(Icons.cancel_outlined, size: 18),
          label: const Text('Rejeter le dossier'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(double.infinity, 44),
            foregroundColor: AppColors.textSecondary,
          ),
        ),
        // Reversal (only for reversible types)
        if (dispute.type.canReverse) ...[
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () => _showReverseDialog(context, ref),
            icon: const Icon(Icons.undo_rounded, size: 18),
            label: const Text('Exécuter un reversal'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 44),
              backgroundColor: AppColors.error,
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _changeStatus(
    BuildContext context,
    WidgetRef ref,
    DisputeStatus newStatus,
  ) async {
    final err = await ref
        .read(boDisputeDetailProvider(disputeId).notifier)
        .updateStatus(newStatus);
    if (!context.mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: AppColors.error),
      );
    }
  }

  void _showAddNoteDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (_) => _AddNoteDialog(disputeId: disputeId, ref: ref),
    );
  }

  void _showReverseDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (_) => _ReverseDialog(
        disputeId: disputeId,
        ref: ref,
        txAmount: dispute.txAmount,
        txFees: dispute.txFees,
      ),
    );
  }
}

// ─── Add Note Dialog ──────────────────────────────────────────────────────────

class _AddNoteDialog extends StatefulWidget {
  final String disputeId;
  final WidgetRef ref;
  const _AddNoteDialog({required this.disputeId, required this.ref});

  @override
  State<_AddNoteDialog> createState() => _AddNoteDialogState();
}

class _AddNoteDialogState extends State<_AddNoteDialog> {
  final _ctrl = TextEditingController();
  bool _isInternal = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Ajouter une note',
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _ctrl,
            maxLines: 4,
            decoration: const InputDecoration(
              hintText: 'Contenu de la note...',
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.all(12),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Switch.adaptive(
                value: _isInternal,
                onChanged: (v) => setState(() => _isInternal = v),
                activeThumbColor: AppColors.warning,
              ),
              const SizedBox(width: 8),
              const Text(
                'Note interne (backoffice only)',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ),
          if (_error != null)
            Text(
              _error!,
              style: const TextStyle(color: AppColors.error, fontSize: 12),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _loading ? null : _submit,
          child: const Text('Ajouter'),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (_ctrl.text.trim().isEmpty) {
      setState(() => _error = 'La note ne peut pas être vide');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final err = await widget.ref
        .read(boDisputeDetailProvider(widget.disputeId).notifier)
        .addNote(_ctrl.text.trim(), isInternal: _isInternal);
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _loading = false;
        _error = err;
      });
    } else {
      Navigator.pop(context);
    }
  }
}

// ─── Reverse Dialog ───────────────────────────────────────────────────────────

class _ReverseDialog extends StatefulWidget {
  final String disputeId;
  final WidgetRef ref;
  final double txAmount;
  final double txFees;
  const _ReverseDialog({
    required this.disputeId,
    required this.ref,
    required this.txAmount,
    required this.txFees,
  });

  @override
  State<_ReverseDialog> createState() => _ReverseDialogState();
}

class _ReverseDialogState extends State<_ReverseDialog> {
  final _ctrl = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Confirmer le reversal',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppColors.error,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.error.withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Cette action va :',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.error,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '• Rembourser ${CurrencyFormatter.format(widget.txAmount + widget.txFees)} à l\'expéditeur (montant + frais)\n'
                  '• Débiter le destinataire de ${CurrencyFormatter.format(widget.txAmount)} (montant reçu)\n'
                  '• Les frais (${CurrencyFormatter.format(widget.txFees)}) sont absorbés par la plateforme\n'
                  '• Clôturer définitivement le dossier',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _ctrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Motif du reversal *',
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.all(12),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(color: AppColors.error, fontSize: 12),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _loading ? null : _execute,
          style: FilledButton.styleFrom(backgroundColor: AppColors.error),
          child: _loading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Exécuter le reversal'),
        ),
      ],
    );
  }

  Future<void> _execute() async {
    if (_ctrl.text.trim().length < 5) {
      setState(() => _error = 'Le motif doit contenir au moins 5 caractères');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final err = await widget.ref
        .read(boDisputeDetailProvider(widget.disputeId).notifier)
        .reverseTransaction(_ctrl.text.trim());
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _loading = false;
        _error = err;
      });
    } else {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Reversal exécuté avec succès'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}

// ─── Shared Widgets ───────────────────────────────────────────────────────────

class _InfoCard extends StatelessWidget {
  final String title;
  final Widget child;
  const _InfoCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String label;
  final String value;
  final bool mono;
  const _Row(this.label, this.value, {this.mono = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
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
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
                fontFamily: mono ? 'monospace' : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Helpers ─────────────────────────────────────────────────────────────────

Color _statusColor(DisputeStatus s) {
  switch (s) {
    case DisputeStatus.open:          return AppColors.error;
    case DisputeStatus.investigating: return AppColors.warning;
    case DisputeStatus.resolved:      return AppColors.success;
    case DisputeStatus.rejected:      return AppColors.textSecondary;
    case DisputeStatus.reversed:      return AppColors.primary;
  }
}

IconData _statusIcon(DisputeStatus s) {
  switch (s) {
    case DisputeStatus.open:          return Icons.error_outline_rounded;
    case DisputeStatus.investigating: return Icons.search_rounded;
    case DisputeStatus.resolved:      return Icons.check_circle_outline_rounded;
    case DisputeStatus.rejected:      return Icons.cancel_outlined;
    case DisputeStatus.reversed:      return Icons.undo_rounded;
  }
}

String _txTypeLabel(String type) {
  switch (type) {
    case 'transfer': return 'Transfert';
    case 'payment':  return 'Paiement marchand';
    case 'cashin':   return 'Dépôt';
    case 'cashout':  return 'Retrait';
    default:         return type;
  }
}

String _formatDate(DateTime dt) {
  const months = ['janv','févr','mars','avr','mai','juin',
                  'juil','août','sept','oct','nov','déc'];
  return '${dt.day} ${months[dt.month - 1]} ${dt.year} '
      '${dt.hour.toString().padLeft(2,'0')}:${dt.minute.toString().padLeft(2,'0')}';
}
