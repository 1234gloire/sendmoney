import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../providers/backoffice_provider.dart';
import 'backoffice_shell.dart';

class BoAuditLogsScreen extends ConsumerStatefulWidget {
  const BoAuditLogsScreen({super.key});

  @override
  ConsumerState<BoAuditLogsScreen> createState() => _BoAuditLogsScreenState();
}

class _BoAuditLogsScreenState extends ConsumerState<BoAuditLogsScreen> {
  String? _entityType;
  String? _action;

  void _apply() {
    ref
        .read(boAuditProvider.notifier)
        .setFilters(entityType: _entityType, action: _action);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(boAuditProvider);
    final visibleActions = state.items.map((e) => e.action).toSet().length;
    final visibleEntities = state.items.map((e) => e.entityType).toSet().length;
    final latestEntry = state.items.isNotEmpty ? state.items.first : null;

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          color: Colors.white,
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Drop(
                value: _entityType,
                hint: 'Entité',
                items: const {
                  'profile': 'Profil',
                  'wallet': 'Wallet',
                  'agent': 'Agent',
                  'merchant': 'Marchand',
                },
                onChanged: (v) {
                  setState(() => _entityType = v);
                  _apply();
                },
              ),
              _Drop(
                value: _action,
                hint: 'Action',
                items: const {
                  'freeze_wallet': 'Gel wallet',
                  'unfreeze_wallet': 'Dégel wallet',
                  'update_user_status': 'Statut user',
                  'update_user_role': 'Rôle user',
                  'update_agent_status': 'Statut agent',
                  'update_merchant_status': 'Statut marchand',
                  'adjust_wallet_balance': 'Ajustement solde',
                },
                onChanged: (v) {
                  setState(() => _action = v);
                  _apply();
                },
              ),
              if (_entityType != null || _action != null)
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _entityType = null;
                      _action = null;
                    });
                    _apply();
                  },
                  icon: const Icon(Icons.clear_rounded, size: 16),
                  label: const Text('Effacer'),
                ),
              IconButton(
                onPressed: () => ref.read(boAuditProvider.notifier).load(),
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
                icon: Icons.fact_check_outlined,
                label: '${state.total} journal${state.total > 1 ? 's' : ''}',
              ),
              _SummaryPill(
                icon: Icons.flash_on_outlined,
                label:
                    '$visibleActions action${visibleActions > 1 ? 's' : ''} visible${visibleActions > 1 ? 's' : ''}',
              ),
              _SummaryPill(
                icon: Icons.category_outlined,
                label:
                    '$visibleEntities entité${visibleEntities > 1 ? 's' : ''} visible${visibleEntities > 1 ? 's' : ''}',
              ),
              _SummaryPill(
                icon: Icons.layers_outlined,
                label:
                    'Page ${state.page}/${state.totalPages == 0 ? 1 : state.totalPages}',
              ),
              if (latestEntry != null)
                _SummaryPill(
                  icon: Icons.schedule_rounded,
                  label: 'Dernier log: ${_fmtDate(latestEntry.createdAt)}',
                ),
              if (_entityType != null)
                _SummaryPill(
                  icon: Icons.filter_alt_outlined,
                  label: 'Entité: ${_entityLabel(_entityType!)}',
                ),
              if (_action != null)
                _SummaryPill(
                  icon: Icons.tune_rounded,
                  label: 'Action: ${_actionLabel(_action!)}',
                ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          color: const Color(0xFFF8F9FC),
          child: const Row(
            children: [
              _H('Acteur', 170),
              _H('Action', 190),
              _H('Entité', 140),
              _H('Cible', 160),
              _H('Détails', 300),
              _H('Date', 150),
            ],
          ),
        ),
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
                    'Aucun log',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  itemCount: state.items.length,
                  itemBuilder: (_, i) => _AuditRow(
                    entry: state.items[i],
                    onTap: () =>
                        _showAuditDetailDialog(context, state.items[i]),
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
                      .read(boAuditProvider.notifier)
                      .load(page: state.page - 1)
                : null,
            onNext: state.hasNext
                ? () => ref
                      .read(boAuditProvider.notifier)
                      .load(page: state.page + 1)
                : null,
          ),
        ),
      ],
    );
  }
}

class _AuditRow extends StatelessWidget {
  final BoAuditEntry entry;
  final VoidCallback onTap;

  const _AuditRow({required this.entry, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final actionColor = _actionColor(entry.action);
    final details = _formatMeta(entry.metadata);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: AppColors.divider, width: 1),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 170,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.actorName ?? '—',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      entry.actorRole ?? 'Rôle inconnu',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 190,
                child: Row(
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: actionColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        _actionLabel(entry.action),
                        style: TextStyle(
                          fontSize: 12,
                          color: actionColor,
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 140,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _entityLabel(entry.entityType),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (entry.entityId != null &&
                        entry.entityId!.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        _shortId(entry.entityId!),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(
                width: 160,
                child: Text(
                  entry.targetName ?? entry.entityId ?? '—',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(
                width: 300,
                child: Text(
                  details,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                    height: 1.35,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
                ),
              ),
              Text(
                _fmtDate(entry.createdAt),
                style: const TextStyle(fontSize: 11, color: AppColors.textHint),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuditDetailDialog extends StatelessWidget {
  final BoAuditEntry entry;

  const _AuditDetailDialog({required this.entry});

  @override
  Widget build(BuildContext context) {
    final metadataText = _prettyJson(entry.metadata);
    final details = _detailRows(entry.metadata);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
            child: Column(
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
                          Text(
                            'Journal d’audit #${entry.id}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _fmtDate(entry.createdAt),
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
                      tooltip: 'Fermer',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _Tag(
                      icon: Icons.flash_on_outlined,
                      label: _actionLabel(entry.action),
                      color: _actionColor(entry.action),
                    ),
                    _Tag(
                      icon: Icons.category_outlined,
                      label: _entityLabel(entry.entityType),
                      color: AppColors.primary,
                    ),
                    if (entry.actorRole != null &&
                        entry.actorRole!.trim().isNotEmpty)
                      _Tag(
                        icon: Icons.verified_user_outlined,
                        label: entry.actorRole!,
                        color: AppColors.textSecondary,
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                _SectionCard(
                  title: 'Contexte',
                  child: Column(
                    children: [
                      _DetailRow(
                        label: 'Acteur',
                        value: entry.actorName ?? '—',
                      ),
                      _DetailRow(
                        label: 'Cible',
                        value: entry.targetName ?? '—',
                      ),
                      _DetailRow(
                        label: 'Entité',
                        value: _entityLabel(entry.entityType),
                      ),
                      _CopyableDetailRow(
                        label: 'Entity ID',
                        value: entry.entityId,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _SectionCard(
                  title: 'Détails métier',
                  child: details.isEmpty
                      ? const Text(
                          'Aucun détail complémentaire',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        )
                      : Column(children: details),
                ),
                if (entry.metadata.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: 'Payload brut',
                    trailing: TextButton.icon(
                      onPressed: () => _copyToClipboard(
                        context,
                        'Payload JSON',
                        metadataText,
                      ),
                      icon: const Icon(Icons.copy_all_rounded, size: 16),
                      label: const Text('Copier'),
                    ),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8F9FC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.divider),
                      ),
                      child: SelectableText(
                        metadataText,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.45,
                          color: AppColors.textPrimary,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Fermer'),
                  ),
                ),
              ],
            ),
          ),
        ),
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.primary),
          const SizedBox(width: 8),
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

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;

  const _SectionCard({required this.title, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textPrimary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CopyableDetailRow extends StatelessWidget {
  final String label;
  final String? value;

  const _CopyableDetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final normalized = value?.trim();
    if (normalized == null || normalized.isEmpty) {
      return _DetailRow(label: label, value: '—');
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: SelectableText(
                    normalized,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textPrimary,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => _copyToClipboard(context, label, normalized),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  tooltip: 'Copier',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _Tag({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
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

class _Drop extends StatelessWidget {
  final String? value;
  final String hint;
  final Map<String, String> items;
  final ValueChanged<String?> onChanged;

  const _Drop({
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

void _showAuditDetailDialog(BuildContext context, BoAuditEntry entry) {
  showDialog<void>(
    context: context,
    builder: (_) => _AuditDetailDialog(entry: entry),
  );
}

Future<void> _copyToClipboard(
  BuildContext context,
  String label,
  String value,
) async {
  await Clipboard.setData(ClipboardData(text: value));
  if (!context.mounted) return;
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text('$label copié')));
}

String _actionLabel(String action) {
  const labels = {
    'freeze_wallet': 'Gel wallet',
    'unfreeze_wallet': 'Dégel wallet',
    'update_user_status': 'Modif. statut',
    'update_user_role': 'Modif. rôle',
    'update_agent_status': 'Modif. agent',
    'update_merchant_status': 'Modif. marchand',
    'adjust_wallet_balance': 'Ajust. solde',
  };
  return labels[action] ?? action.replaceAll('_', ' ');
}

String _entityLabel(String entityType) {
  const labels = {
    'profile': 'Profil',
    'wallet': 'Wallet',
    'agent': 'Agent',
    'merchant': 'Marchand',
  };
  return labels[entityType] ?? entityType;
}

Color _actionColor(String action) {
  if (action.contains('freeze')) return AppColors.warning;
  if (action.contains('adjust')) return AppColors.info;
  if (action.contains('status')) return AppColors.primary;
  if (action.contains('role')) return AppColors.paymentColor;
  return AppColors.textSecondary;
}

String _formatMeta(Map<String, dynamic> meta) {
  if (meta.isEmpty) return '—';

  final reason = meta['reason'] as String?;
  if (reason != null && reason.trim().isNotEmpty) {
    return reason;
  }

  final parts = meta.entries
      .map((entry) {
        final value = _displayValue(entry.value);
        return '${entry.key}: $value';
      })
      .take(3);

  return parts.join(' | ');
}

List<Widget> _detailRows(Map<String, dynamic> meta) {
  if (meta.isEmpty) return const [];

  final keys = meta.keys.toList()..sort();
  return keys
      .map((key) => _DetailRow(label: key, value: _displayValue(meta[key])))
      .toList();
}

String _displayValue(Object? value) {
  if (value == null) return '—';
  if (value is String && value.trim().isEmpty) return '—';
  if (value is num || value is bool || value is String) return '$value';
  return const JsonEncoder.withIndent('  ').convert(value);
}

String _prettyJson(Map<String, dynamic> meta) {
  if (meta.isEmpty) return '{}';
  return const JsonEncoder.withIndent('  ').convert(meta);
}

String _shortId(String value) {
  final normalized = value.trim();
  if (normalized.length <= 14) return normalized;
  return '${normalized.substring(0, 8)}…${normalized.substring(normalized.length - 4)}';
}

String _fmtDate(DateTime dt) {
  final l = dt.toLocal();
  return '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')}/${l.year} ${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}
