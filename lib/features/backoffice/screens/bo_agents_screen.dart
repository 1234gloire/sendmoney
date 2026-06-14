import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/backoffice_provider.dart';
import 'backoffice_shell.dart';

class BoAgentsScreen extends ConsumerStatefulWidget {
  const BoAgentsScreen({super.key});

  @override
  ConsumerState<BoAgentsScreen> createState() => _BoAgentsScreenState();
}

class _BoAgentsScreenState extends ConsumerState<BoAgentsScreen> {
  String? _status;
  bool? _isActive;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(boAgentsProvider);
    final pendingCount = state.items.where((a) => a.status == 'pending').length;

    return Column(
      children: [
        // Filter bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          color: Colors.white,
          child: Row(
            children: [
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _status,
                  hint: const Text('Statut', style: TextStyle(fontSize: 13)),
                  isDense: true,
                  borderRadius: BorderRadius.circular(8),
                  items: const [
                    DropdownMenuItem<String>(
                      value: null,
                      child: Text(
                        'Tous statuts',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                    DropdownMenuItem<String>(
                      value: 'pending',
                      child: Text('En attente', style: TextStyle(fontSize: 13)),
                    ),
                    DropdownMenuItem<String>(
                      value: 'approved',
                      child: Text('Approuvé', style: TextStyle(fontSize: 13)),
                    ),
                    DropdownMenuItem<String>(
                      value: 'rejected',
                      child: Text('Rejeté', style: TextStyle(fontSize: 13)),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _status = v);
                    ref
                        .read(boAgentsProvider.notifier)
                        .setFilters(status: v, isActive: _isActive);
                  },
                ),
              ),
              const SizedBox(width: 12),
              DropdownButtonHideUnderline(
                child: DropdownButton<bool>(
                  value: _isActive,
                  hint: const Text('Activité', style: TextStyle(fontSize: 13)),
                  isDense: true,
                  borderRadius: BorderRadius.circular(8),
                  items: const [
                    DropdownMenuItem<bool>(
                      value: null,
                      child: Text('Tous', style: TextStyle(fontSize: 13)),
                    ),
                    DropdownMenuItem<bool>(
                      value: true,
                      child: Text('Actifs', style: TextStyle(fontSize: 13)),
                    ),
                    DropdownMenuItem<bool>(
                      value: false,
                      child: Text('Inactifs', style: TextStyle(fontSize: 13)),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _isActive = v);
                    ref
                        .read(boAgentsProvider.notifier)
                        .setFilters(status: _status, isActive: v);
                  },
                ),
              ),
              if (_status != null || _isActive != null) ...[
                const SizedBox(width: 12),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _status = null;
                      _isActive = null;
                    });
                    ref.read(boAgentsProvider.notifier).setFilters();
                  },
                  icon: const Icon(Icons.clear_rounded, size: 16),
                  label: const Text('Effacer'),
                ),
              ],
              const Spacer(),
              if (pendingCount > 0 && _status != 'pending')
                TextButton.icon(
                  onPressed: () {
                    setState(() => _status = 'pending');
                    ref
                        .read(boAgentsProvider.notifier)
                        .setFilters(status: 'pending', isActive: _isActive);
                  },
                  icon: const Icon(
                    Icons.pending_outlined,
                    size: 16,
                    color: AppColors.warning,
                  ),
                  label: Text(
                    '$pendingCount en attente',
                    style: const TextStyle(
                      color: AppColors.warning,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: () => ref.read(boAgentsProvider.notifier).load(),
                icon: const Icon(Icons.refresh_rounded, size: 20),
                tooltip: 'Actualiser',
              ),
            ],
          ),
        ),

        // Summary bar
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          color: const Color(0xFFF8F9FC),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _SummaryPill(
                icon: Icons.store_mall_directory_outlined,
                label: '${state.total} agent(s)',
              ),
              if (_status != null)
                _SummaryPill(
                  icon: Icons.flag_outlined,
                  label: 'Statut : ${_statusLabel(_status!)}',
                ),
              if (_isActive != null)
                _SummaryPill(
                  icon: Icons.power_settings_new_rounded,
                  label: _isActive!
                      ? 'Actifs uniquement'
                      : 'Inactifs uniquement',
                ),
            ],
          ),
        ),

        if (state.actionError != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            color: AppColors.error.withValues(alpha: 0.08),
            child: Row(
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 16,
                  color: AppColors.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    state.actionError!,
                    style: const TextStyle(
                      color: AppColors.error,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),

        // List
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
                    'Aucun agent',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: state.items.length,
                  itemBuilder: (_, i) => _AgentRow(
                    agent: state.items[i],
                    onApprove: () => _approve(context, ref, state.items[i]),
                    onReject: () => _reject(context, ref, state.items[i]),
                    onToggleActive: () =>
                        _toggleActive(context, ref, state.items[i]),
                    onEditCommission: () =>
                        _editCommission(context, ref, state.items[i]),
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
                      .read(boAgentsProvider.notifier)
                      .load(page: state.page - 1)
                : null,
            onNext: state.hasNext
                ? () => ref
                      .read(boAgentsProvider.notifier)
                      .load(page: state.page + 1)
                : null,
          ),
        ),
      ],
    );
  }

  Future<void> _approve(
    BuildContext ctx,
    WidgetRef ref,
    BoAgentEntry agent,
  ) async {
    final reason = await showReasonDialog(ctx, 'Raison de l\'approbation');
    if (reason != null) {
      await ref
          .read(boAgentsProvider.notifier)
          .updateStatus(agent.id, 'approved', true, reason);
    }
  }

  Future<void> _reject(
    BuildContext ctx,
    WidgetRef ref,
    BoAgentEntry agent,
  ) async {
    final reason = await showReasonDialog(ctx, 'Raison du rejet');
    if (reason != null) {
      await ref
          .read(boAgentsProvider.notifier)
          .updateStatus(agent.id, 'rejected', false, reason);
    }
  }

  Future<void> _toggleActive(
    BuildContext ctx,
    WidgetRef ref,
    BoAgentEntry agent,
  ) async {
    final reason = await showReasonDialog(
      ctx,
      agent.isActive
          ? 'Raison de la désactivation'
          : 'Raison de la réactivation',
    );
    if (reason != null) {
      await ref
          .read(boAgentsProvider.notifier)
          .updateStatus(agent.id, agent.status, !agent.isActive, reason);
    }
  }

  Future<void> _editCommission(
    BuildContext ctx,
    WidgetRef ref,
    BoAgentEntry agent,
  ) async {
    final result = await showDialog<_CommissionResult>(
      context: ctx,
      builder: (_) => _CommissionDialog(currentRate: agent.commissionRate),
    );
    if (result != null) {
      await ref
          .read(boAgentsProvider.notifier)
          .updateCommission(agent.id, result.rate, result.reason);
    }
  }
}

// ─── Agent Row ────────────────────────────────────────────────────────────────

class _AgentRow extends StatelessWidget {
  final BoAgentEntry agent;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onToggleActive;
  final VoidCallback onEditCommission;

  const _AgentRow({
    required this.agent,
    required this.onApprove,
    required this.onReject,
    required this.onToggleActive,
    required this.onEditCommission,
  });

  @override
  Widget build(BuildContext context) {
    final isPending = agent.status == 'pending';
    final statusColor = _statusColor(agent.status);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          color: isPending
              ? AppColors.warning.withValues(alpha: 0.04)
              : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isPending ? AppColors.warning : AppColors.divider,
            width: isPending ? 1.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color:
                          (isPending ? AppColors.warning : AppColors.agentColor)
                              .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.store_mall_directory_rounded,
                      color: isPending
                          ? AppColors.warning
                          : AppColors.agentColor,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          agent.fullName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          agent.phone,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          agent.shopName,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        if (agent.district != null || agent.address != null)
                          Text(
                            [agent.district, agent.address]
                                .where((s) => s != null && s.isNotEmpty)
                                .join(' · '),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${_fmtNum(agent.balance)} FCFA',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        'Com : ${_fmtNum(agent.commissionBalance)} FCFA',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        'Taux : ${agent.commissionRate.toStringAsFixed(2)} %',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textHint,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _Badge(label: _statusLabel(agent.status), color: statusColor),
                  _Badge(
                    label: _kycLabel(agent.kycStatus),
                    color: _kycColor(agent.kycStatus),
                  ),
                  if (!agent.isActive)
                    const _Badge(label: 'Inactif', color: AppColors.error),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (agent.status == 'pending') ...[
                    BoActionChip(
                      label: 'Approuver',
                      color: AppColors.success,
                      icon: Icons.check_rounded,
                      onTap: onApprove,
                    ),
                    BoActionChip(
                      label: 'Rejeter',
                      color: AppColors.error,
                      icon: Icons.close_rounded,
                      onTap: onReject,
                    ),
                  ] else
                    BoActionChip(
                      label: agent.isActive ? 'Désactiver' : 'Réactiver',
                      color: agent.isActive
                          ? AppColors.error
                          : AppColors.success,
                      icon: agent.isActive
                          ? Icons.block_rounded
                          : Icons.check_circle_outline_rounded,
                      onTap: onToggleActive,
                    ),
                  BoActionChip(
                    label: 'Commission',
                    color: AppColors.agentColor,
                    icon: Icons.percent_rounded,
                    onTap: onEditCommission,
                  ),
                ],
              ),

              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  'Inscrit le ${_fmtDate(agent.createdAt)}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textHint,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Shared Widgets ───────────────────────────────────────────────────────────

class _Badge extends StatelessWidget {
  final String label;
  final Color color;

  const _Badge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.20)),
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

// ─── Helpers ──────────────────────────────────────────────────────────────────

Color _statusColor(String s) {
  switch (s) {
    case 'approved':
      return AppColors.success;
    case 'rejected':
      return AppColors.error;
    default:
      return AppColors.warning;
  }
}

String _statusLabel(String s) {
  switch (s) {
    case 'approved':
      return 'Approuvé';
    case 'rejected':
      return 'Rejeté';
    default:
      return 'En attente';
  }
}

Color _kycColor(String? status) {
  switch (status) {
    case 'approved':
      return AppColors.success;
    case 'pending':
      return AppColors.warning;
    case 'rejected':
      return AppColors.error;
    default:
      return AppColors.textHint;
  }
}

String _kycLabel(String? status) {
  switch (status) {
    case 'approved':
      return 'KYC approuvé';
    case 'pending':
      return 'KYC en attente';
    case 'rejected':
      return 'KYC rejeté';
    default:
      return 'KYC non soumis';
  }
}

String _fmtNum(double v) {
  if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
  if (v >= 1000) return '${(v / 1000).toStringAsFixed(0)}k';
  return v.toStringAsFixed(0);
}

String _fmtDate(DateTime dt) {
  return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
}

// ─── Commission Dialog ────────────────────────────────────────────────────────

class _CommissionResult {
  final double rate;
  final String reason;
  const _CommissionResult({required this.rate, required this.reason});
}

class _CommissionDialog extends StatefulWidget {
  final double currentRate;
  const _CommissionDialog({required this.currentRate});

  @override
  State<_CommissionDialog> createState() => _CommissionDialogState();
}

class _CommissionDialogState extends State<_CommissionDialog> {
  late final TextEditingController _rateCtrl;
  final TextEditingController _reasonCtrl = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _rateCtrl = TextEditingController(
      text: widget.currentRate.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _rateCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final raw = _rateCtrl.text.trim().replaceAll(',', '.');
    final rate = double.tryParse(raw);
    if (rate == null || rate < 0 || rate > 20) {
      setState(() => _error = 'Taux invalide (0 – 20 %)');
      return;
    }
    if (_reasonCtrl.text.trim().isEmpty) {
      setState(() => _error = 'La raison est obligatoire');
      return;
    }
    Navigator.pop(
      context,
      _CommissionResult(rate: rate, reason: _reasonCtrl.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Modifier le taux de commission',
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Taux actuel : ${widget.currentRate.toStringAsFixed(2)} %',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _rateCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Nouveau taux (%)',
                hintText: 'Ex: 0.50',
                suffixText: '%',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (_) => setState(() => _error = null),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reasonCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Raison',
                hintText: 'Raison de la modification...',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (_) => setState(() => _error = null),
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
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.agentColor,
            foregroundColor: Colors.white,
          ),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
