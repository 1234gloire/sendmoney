import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../providers/backoffice_provider.dart';
import 'backoffice_shell.dart';

class BoMerchantsScreen extends ConsumerStatefulWidget {
  const BoMerchantsScreen({super.key});

  @override
  ConsumerState<BoMerchantsScreen> createState() => _BoMerchantsScreenState();
}

class _BoMerchantsScreenState extends ConsumerState<BoMerchantsScreen> {
  final _searchCtrl = TextEditingController();
  String? _status;
  bool? _isActive;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(boMerchantsProvider);
    final pendingCount = state.items.where((m) => m.status == 'pending').length;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          color: Colors.white,
          child: Row(
            children: [
              SizedBox(
                width: 280,
                height: 38,
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Rechercher par nom ou téléphone…',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    isDense: true,
                  ),
                  onSubmitted: (v) => _apply(search: v),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: () => _apply(search: _searchCtrl.text),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(80, 38),
                ),
                child: const Text('Chercher'),
              ),
              const SizedBox(width: 12),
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
                    DropdownMenuItem<String>(
                      value: 'suspended',
                      child: Text('Suspendu', style: TextStyle(fontSize: 13)),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _status = v);
                    _apply(status: v);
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
                    _apply(isActive: v);
                  },
                ),
              ),
              if (_searchCtrl.text.isNotEmpty ||
                  _status != null ||
                  _isActive != null) ...[
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _status = null;
                      _isActive = null;
                    });
                    _searchCtrl.clear();
                    ref
                        .read(boMerchantsProvider.notifier)
                        .setFilters(search: '', status: null, isActive: null);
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
                    _apply(status: 'pending');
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
                onPressed: () => ref.read(boMerchantsProvider.notifier).load(),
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
                icon: Icons.storefront_outlined,
                label: '${state.total} marchand(s)',
              ),
              if (pendingCount > 0)
                _SummaryPill(
                  icon: Icons.pending_outlined,
                  label: '$pendingCount en attente',
                ),
              if (_searchCtrl.text.trim().isNotEmpty)
                _SummaryPill(
                  icon: Icons.search_rounded,
                  label: 'Recherche : ${_searchCtrl.text.trim()}',
                ),
              if (_status != null)
                _SummaryPill(
                  icon: Icons.flag_outlined,
                  label: 'Statut : ${_merchantStatusLabel(_status!)}',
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
                    'Aucun marchand',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: state.items.length,
                  itemBuilder: (_, i) => _MerchantRow(
                    merchant: state.items[i],
                    onApprove: () => _approve(context, ref, state.items[i]),
                    onReject: () => _reject(context, ref, state.items[i]),
                    onSuspend: () => _suspend(context, ref, state.items[i]),
                    onReactivate: () =>
                        _reactivate(context, ref, state.items[i]),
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
                      .read(boMerchantsProvider.notifier)
                      .load(page: state.page - 1)
                : null,
            onNext: state.hasNext
                ? () => ref
                      .read(boMerchantsProvider.notifier)
                      .load(page: state.page + 1)
                : null,
          ),
        ),
      ],
    );
  }

  void _apply({String? search, String? status, bool? isActive}) {
    ref
        .read(boMerchantsProvider.notifier)
        .setFilters(
          search: search ?? _searchCtrl.text,
          status: status ?? _status,
          isActive: isActive ?? _isActive,
        );
  }

  Future<void> _approve(
    BuildContext ctx,
    WidgetRef ref,
    BoMerchantEntry merchant,
  ) async {
    final reason = await showReasonDialog(ctx, 'Raison de l\'approbation');
    if (reason != null) {
      await ref
          .read(boMerchantsProvider.notifier)
          .updateStatus(merchant.id, 'approved', true, reason);
    }
  }

  Future<void> _reject(
    BuildContext ctx,
    WidgetRef ref,
    BoMerchantEntry merchant,
  ) async {
    final reason = await showReasonDialog(ctx, 'Raison du rejet');
    if (reason != null) {
      await ref
          .read(boMerchantsProvider.notifier)
          .updateStatus(merchant.id, 'rejected', false, reason);
    }
  }

  Future<void> _suspend(
    BuildContext ctx,
    WidgetRef ref,
    BoMerchantEntry merchant,
  ) async {
    final reason = await showReasonDialog(ctx, 'Raison de la suspension');
    if (reason != null) {
      await ref
          .read(boMerchantsProvider.notifier)
          .updateStatus(merchant.id, 'suspended', false, reason);
    }
  }

  Future<void> _reactivate(
    BuildContext ctx,
    WidgetRef ref,
    BoMerchantEntry merchant,
  ) async {
    final reason = await showReasonDialog(ctx, 'Raison de la réactivation');
    if (reason != null) {
      await ref
          .read(boMerchantsProvider.notifier)
          .updateStatus(merchant.id, 'approved', true, reason);
    }
  }

  Future<void> _editCommission(
    BuildContext ctx,
    WidgetRef ref,
    BoMerchantEntry merchant,
  ) async {
    final result = await showDialog<_CommissionEdit>(
      context: ctx,
      builder: (_) => _CommissionDialog(current: merchant.commissionRate),
    );
    if (result != null) {
      await ref
          .read(boMerchantsProvider.notifier)
          .updateCommission(merchant.id, result.rate, result.reason);
    }
  }
}

class _CommissionEdit {
  final double rate;
  final String reason;

  _CommissionEdit(this.rate, this.reason);
}

class _CommissionDialog extends StatefulWidget {
  final double current;

  const _CommissionDialog({required this.current});

  @override
  State<_CommissionDialog> createState() => _CommissionDialogState();
}

class _CommissionDialogState extends State<_CommissionDialog> {
  late final TextEditingController _rateCtrl;
  final _reasonCtrl = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _rateCtrl = TextEditingController(text: widget.current.toStringAsFixed(1));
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
      setState(() => _error = 'Taux invalide (0–20 %)');
      return;
    }
    if (_reasonCtrl.text.trim().isEmpty) {
      setState(() => _error = 'La raison est obligatoire');
      return;
    }
    Navigator.pop(context, _CommissionEdit(rate, _reasonCtrl.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Modifier le taux de commission',
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Taux actuel : ${widget.current}%',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _rateCtrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Nouveau taux (%)',
                hintText: 'ex. 0.5',
                suffixText: '%',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reasonCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Raison',
                hintText: 'Motif de la modification…',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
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
        ElevatedButton(onPressed: _submit, child: const Text('Confirmer')),
      ],
    );
  }
}

class _MerchantRow extends StatelessWidget {
  final BoMerchantEntry merchant;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onSuspend;
  final VoidCallback onReactivate;
  final VoidCallback onEditCommission;

  const _MerchantRow({
    required this.merchant,
    required this.onApprove,
    required this.onReject,
    required this.onSuspend,
    required this.onReactivate,
    required this.onEditCommission,
  });

  @override
  Widget build(BuildContext context) {
    final isPending = merchant.status == 'pending';
    final statusColor = _merchantStatusColor(merchant.status);
    final merchantCode = merchant.displayCode;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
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
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Stack(
            children: [
              // Barre indicateur gauche pour les pending
              if (isPending)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 4,
                  child: ColoredBox(color: AppColors.warning),
                ),
              Padding(
                padding: EdgeInsets.only(
                  left: isPending ? 20 : 16,
                  right: 16,
                  top: 16,
                  bottom: 16,
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.paymentColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.storefront_rounded,
                      color: AppColors.paymentColor,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          merchant.businessName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          merchant.fullName,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          merchant.phone,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${_fmtNum(merchant.balance)} FCFA',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${merchant.commissionRate.toStringAsFixed(1)} %',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _Badge(
                    label: _merchantStatusLabel(merchant.status),
                    color: statusColor,
                  ),
                  _Badge(
                    label: _merchantKycLabel(merchant.kycStatus),
                    color: _merchantKycColor(merchant.kycStatus),
                  ),
                  _Badge(
                    label: merchant.isActive ? 'Actif' : 'Inactif',
                    color: merchant.isActive
                        ? AppColors.success
                        : AppColors.error,
                  ),
                  if (merchant.category != null &&
                      merchant.category!.isNotEmpty)
                    _Badge(
                      label: merchant.category!,
                      color: AppColors.textSecondary,
                    ),
                  _Badge(
                    label: 'Inscrit le ${_fmtDate(merchant.createdAt)}',
                    color: AppColors.textHint,
                  ),
                ],
              ),
              if (merchantCode.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(
                      Icons.qr_code_rounded,
                      size: 14,
                      color: AppColors.textHint,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        merchantCode,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textHint,
                          fontFamily: 'monospace',
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    GestureDetector(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: merchantCode));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Code marchand copie'),
                            behavior: SnackBarBehavior.floating,
                            duration: Duration(seconds: 1),
                          ),
                        );
                      },
                      child: const Icon(
                        Icons.copy_rounded,
                        size: 14,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (merchant.status == 'pending') ...[
                    BoActionChip(
                      label: 'Approuver',
                      color: AppColors.success,
                      icon: Icons.check_circle_outline_rounded,
                      onTap: onApprove,
                    ),
                    BoActionChip(
                      label: 'Rejeter',
                      color: AppColors.error,
                      icon: Icons.cancel_outlined,
                      onTap: onReject,
                    ),
                  ] else if (merchant.status == 'approved' &&
                      merchant.isActive) ...[
                    BoActionChip(
                      label: 'Suspendre',
                      color: AppColors.warning,
                      icon: Icons.pause_circle_outline_rounded,
                      onTap: onSuspend,
                    ),
                  ] else ...[
                    BoActionChip(
                      label: 'Réactiver',
                      color: AppColors.success,
                      icon: Icons.restart_alt_rounded,
                      onTap: onReactivate,
                    ),
                  ],
                  BoActionChip(
                    label: 'Commission',
                    color: AppColors.primary,
                    icon: Icons.percent_rounded,
                    onTap: onEditCommission,
                  ),
                ],
              ),
            ],
          ),
              ),
            ],
          ),
        ),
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

String _merchantStatusLabel(String status) {
  switch (status) {
    case 'approved':
      return 'Approuvé';
    case 'rejected':
      return 'Rejeté';
    case 'suspended':
      return 'Suspendu';
    case 'pending':
    default:
      return 'En attente';
  }
}

Color _merchantStatusColor(String status) {
  switch (status) {
    case 'approved':
      return AppColors.success;
    case 'rejected':
      return AppColors.error;
    case 'suspended':
      return AppColors.warning;
    case 'pending':
    default:
      return AppColors.warning;
  }
}

Color _merchantKycColor(String? status) {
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

String _merchantKycLabel(String? status) {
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

String _fmtNum(double value) {
  if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
  if (value >= 1000) return '${(value / 1000).toStringAsFixed(0)}k';
  return value.toStringAsFixed(0);
}

String _fmtDate(DateTime dt) {
  return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
}
