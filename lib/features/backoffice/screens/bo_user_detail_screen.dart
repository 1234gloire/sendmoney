import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/models/user_model.dart';
import '../../../core/theme/app_colors.dart';
import '../../../features/auth/providers/auth_provider.dart';
import '../providers/backoffice_provider.dart';
import 'backoffice_shell.dart';

class BoUserDetailScreen extends ConsumerStatefulWidget {
  final String userId;
  const BoUserDetailScreen({super.key, required this.userId});

  @override
  ConsumerState<BoUserDetailScreen> createState() => _BoUserDetailScreenState();
}

class _BoUserDetailScreenState extends ConsumerState<BoUserDetailScreen> {
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(boUserDetailProvider(widget.userId));
    final currentUser = ref.watch(authProvider).user;
    final isAdmin = currentUser?.role == UserRole.admin;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: AppColors.textPrimary,
          ),
        ),
        title: const Text(
          'Détail utilisateur',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppColors.divider),
        ),
      ),
      body: state.isLoading
          ? const Center(child: CircularProgressIndicator())
          : state.error != null
          ? Center(
              child: Text(
                state.error!,
                style: const TextStyle(color: AppColors.error),
              ),
            )
          : state.data == null
          ? const Center(child: Text('Données introuvables'))
          : _DetailBody(
              data: state.data!,
              userId: widget.userId,
              isAdmin: isAdmin,
              actionError: state.actionError,
            ),
    );
  }
}

class _DetailBody extends ConsumerWidget {
  final Map<String, dynamic> data;
  final String userId;
  final bool isAdmin;
  final String? actionError;

  const _DetailBody({
    required this.data,
    required this.userId,
    required this.isAdmin,
    this.actionError,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = data['profile'] as Map<String, dynamic>? ?? {};
    final wallet = data['wallet'] as Map<String, dynamic>?;
    final transactions = (data['transactions'] as List? ?? [])
        .cast<Map<String, dynamic>>();
    final agent = data['agent'] as Map<String, dynamic>?;
    final merchant = data['merchant'] as Map<String, dynamic>?;

    final isFrozen = wallet?['is_frozen'] as bool? ?? false;
    final status = profile['status'] as String? ?? 'active';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 1180;

          final leftColumn = Column(
            children: [
              _OverviewCard(
                profile: profile,
                wallet: wallet,
                transactionsCount: transactions.length,
                isFrozen: isFrozen,
              ),
              const SizedBox(height: 16),
              _ProfileCard(profile: profile),
              const SizedBox(height: 16),
              if (wallet != null) _WalletCard(wallet: wallet),
              if (agent != null) ...[
                const SizedBox(height: 16),
                _AgentCard(agent: agent),
              ],
              if (merchant != null) ...[
                const SizedBox(height: 16),
                _MerchantCard(merchant: merchant),
              ],
            ],
          );

          final rightColumn = Column(
            children: [
              _ActionsCard(
                userId: userId,
                isFrozen: isFrozen,
                status: status,
                isAdmin: isAdmin,
                profile: profile,
              ),
              const SizedBox(height: 16),
              _TransactionsCard(transactions: transactions),
            ],
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (actionError != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: AppColors.error,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          actionError!,
                          style: const TextStyle(
                            color: AppColors.error,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: leftColumn),
                    const SizedBox(width: 20),
                    Expanded(flex: 4, child: rightColumn),
                  ],
                )
              else
                Column(
                  children: [
                    leftColumn,
                    const SizedBox(height: 16),
                    rightColumn,
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  final Map<String, dynamic> profile;
  final Map<String, dynamic>? wallet;
  final int transactionsCount;
  final bool isFrozen;

  const _OverviewCard({
    required this.profile,
    required this.wallet,
    required this.transactionsCount,
    required this.isFrozen,
  });

  @override
  Widget build(BuildContext context) {
    final fullName =
        (profile['full_name'] as String?)?.trim().isNotEmpty == true
        ? profile['full_name'] as String
        : 'Utilisateur';
    final phone = profile['phone'] as String? ?? '—';
    final role = profile['role'] as String? ?? 'user';
    final status = profile['status'] as String? ?? 'active';
    final balance = (wallet?['balance'] as num?)?.toDouble() ?? 0;
    final currency = wallet?['currency'] as String? ?? 'XAF';
    final createdAt = profile['created_at'] as String?;

    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                child: Text(
                  fullName.isNotEmpty ? fullName[0].toUpperCase() : '?',
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 22,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fullName,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      phone,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (createdAt != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Inscrit le ${_formatDate(createdAt)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textHint,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${balance.toStringAsFixed(0)} $currency',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Solde disponible',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _InfoPill(
                icon: Icons.badge_outlined,
                label: 'Rôle: ${_roleLabel(role)}',
              ),
              _InfoPill(
                icon: Icons.verified_user_outlined,
                label: 'Statut: ${status == 'active' ? 'Actif' : 'Suspendu'}',
                color: status == 'active' ? AppColors.success : AppColors.error,
              ),
              if (isFrozen)
                const _InfoPill(
                  icon: Icons.ac_unit_rounded,
                  label: 'Wallet gelé',
                  color: AppColors.warning,
                ),
              _InfoPill(
                icon: Icons.receipt_long_outlined,
                label: '$transactionsCount transaction(s) récentes',
              ),
              _InfoPill(
                icon: Icons.fingerprint_rounded,
                label: 'ID: ${_shortId(profile['id'] as String?)}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  final Map<String, dynamic> profile;
  const _ProfileCard({required this.profile});

  @override
  Widget build(BuildContext context) {
    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Profil',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          _Row('Nom', profile['full_name'] ?? '—'),
          _Row('Téléphone', profile['phone'] ?? '—'),
          _Row('Rôle', _roleLabel(profile['role'] as String? ?? 'user')),
          _Row(
            'Statut',
            (profile['status'] as String? ?? 'active') == 'active'
                ? 'Actif'
                : 'Suspendu',
          ),
          _Row('KYC', profile['kyc_tier'] ?? '—'),
          _Row('ID', _shortId(profile['id'] as String?)),
          if (profile['created_at'] != null)
            _Row('Inscrit le', _formatDate(profile['created_at'] as String)),
        ],
      ),
    );
  }
}

class _WalletCard extends StatelessWidget {
  final Map<String, dynamic> wallet;
  const _WalletCard({required this.wallet});

  @override
  Widget build(BuildContext context) {
    final balance = (wallet['balance'] as num?)?.toDouble() ?? 0;
    final locked = (wallet['locked_balance'] as num?)?.toDouble() ?? 0;
    final frozen = wallet['is_frozen'] as bool? ?? false;
    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Wallet',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              if (frozen) ...[
                const SizedBox(width: 8),
                const Icon(
                  Icons.ac_unit_rounded,
                  color: AppColors.warning,
                  size: 16,
                ),
                const Text(
                  ' Gelé',
                  style: TextStyle(
                    color: AppColors.warning,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${balance.toStringAsFixed(0)} ${wallet['currency'] ?? 'XAF'}',
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          if (locked > 0)
            Text(
              'Verrouillé: ${locked.toStringAsFixed(0)} FCFA',
              style: const TextStyle(fontSize: 11, color: AppColors.warning),
            ),
        ],
      ),
    );
  }
}

class _AgentCard extends StatelessWidget {
  final Map<String, dynamic> agent;
  const _AgentCard({required this.agent});

  @override
  Widget build(BuildContext context) {
    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Agent',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          _Row('Boutique', agent['shop_name'] ?? '—'),
          _Row('District', agent['district'] ?? '—'),
          _Row('Statut', agent['status'] ?? '—'),
          _Row(
            'Commission',
            '${(agent['commission_balance'] as num?)?.toDouble().toStringAsFixed(0) ?? 0} FCFA',
          ),
        ],
      ),
    );
  }
}

class _MerchantCard extends StatelessWidget {
  final Map<String, dynamic> merchant;
  const _MerchantCard({required this.merchant});

  @override
  Widget build(BuildContext context) {
    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Marchand',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          _Row('Entreprise', merchant['business_name'] ?? '—'),
          _Row('Catégorie', merchant['category'] ?? '—'),
          _Row(
            'Code marchand',
            merchant['public_code'] ?? merchant['qr_code'] ?? '—',
          ),
          _Row('Taux commission', '${merchant['commission_rate'] ?? 0}%'),
        ],
      ),
    );
  }
}

class _ActionsCard extends ConsumerWidget {
  final String userId;
  final bool isFrozen;
  final String status;
  final bool isAdmin;
  final Map<String, dynamic> profile;

  const _ActionsCard({
    required this.userId,
    required this.isFrozen,
    required this.status,
    required this.isAdmin,
    required this.profile,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(boUserDetailProvider(userId).notifier);

    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Actions',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Toutes les actions ci-dessous sont journalisées dans l’audit backoffice.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              // Freeze / Unfreeze
              if (!isFrozen)
                BoActionChip(
                  label: 'Geler le wallet',
                  color: AppColors.warning,
                  icon: Icons.ac_unit_rounded,
                  onTap: () async {
                    final reason = await showReasonDialog(
                      context,
                      'Raison du gel',
                    );
                    if (!context.mounted) return;
                    if (reason != null) {
                      await _runAction(
                        context: context,
                        action: () => notifier.freezeWallet(reason),
                        successMessage: 'Wallet gelé',
                      );
                    }
                  },
                )
              else
                BoActionChip(
                  label: 'Dégeler le wallet',
                  color: AppColors.success,
                  icon: Icons.lock_open_rounded,
                  onTap: () async {
                    final reason = await showReasonDialog(
                      context,
                      'Raison du dégel',
                    );
                    if (!context.mounted) return;
                    if (reason != null) {
                      await _runAction(
                        context: context,
                        action: () => notifier.unfreezeWallet(reason),
                        successMessage: 'Wallet dégelé',
                      );
                    }
                  },
                ),

              if (isAdmin) ...[
                // Suspend / Activate
                if (status == 'active')
                  BoActionChip(
                    label: 'Suspendre',
                    color: AppColors.error,
                    icon: Icons.block_rounded,
                    onTap: () async {
                      final reason = await showReasonDialog(
                        context,
                        'Raison de la suspension',
                      );
                      if (!context.mounted) return;
                      if (reason != null) {
                        await _runAction(
                          context: context,
                          action: () =>
                              notifier.updateStatus('suspended', reason),
                          successMessage: 'Compte suspendu',
                        );
                      }
                    },
                  )
                else
                  BoActionChip(
                    label: 'Réactiver',
                    color: AppColors.success,
                    icon: Icons.check_circle_outline_rounded,
                    onTap: () async {
                      final reason = await showReasonDialog(
                        context,
                        'Raison de la réactivation',
                      );
                      if (!context.mounted) return;
                      if (reason != null) {
                        await _runAction(
                          context: context,
                          action: () => notifier.updateStatus('active', reason),
                          successMessage: 'Compte réactivé',
                        );
                      }
                    },
                  ),

                // Change role
                BoActionChip(
                  label: 'Changer le rôle',
                  color: AppColors.primary,
                  icon: Icons.manage_accounts_rounded,
                  onTap: () => _showRoleDialog(
                    context,
                    ref,
                    profile['role'] as String? ?? 'user',
                  ),
                ),

                // Adjust balance
                BoActionChip(
                  label: 'Ajuster le solde',
                  color: AppColors.info,
                  icon: Icons.account_balance_wallet_rounded,
                  onTap: () => _showAdjustDialog(context, ref),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showRoleDialog(
    BuildContext context,
    WidgetRef ref,
    String currentRole,
  ) async {
    String selectedRole = currentRole;
    const roles = {
      'user': 'Client',
      'agent': 'Agent',
      'merchant': 'Marchand',
      'support': 'Support',
      'admin': 'Admin',
    };

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text(
            'Changer le rôle',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Choisis le nouveau rôle métier de ce compte.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: selectedRole,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Nouveau rôle',
                  border: OutlineInputBorder(),
                ),
                items: roles.entries
                    .map(
                      (e) => DropdownMenuItem<String>(
                        value: e.key,
                        child: Text(e.value),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    setState(() => selectedRole = v);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: selectedRole == currentRole
                  ? null
                  : () async {
                      Navigator.pop(ctx);
                      final reason = await showReasonDialog(
                        context,
                        'Raison du changement de rôle',
                      );
                      if (!context.mounted) return;
                      if (reason != null) {
                        await _runAction(
                          context: context,
                          action: () => ref
                              .read(boUserDetailProvider(userId).notifier)
                              .updateRole(selectedRole, reason),
                          successMessage:
                              'Rôle mis à jour: ${_roleLabel(selectedRole)}',
                        );
                      }
                    },
              child: const Text('Confirmer'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAdjustDialog(BuildContext context, WidgetRef ref) async {
    final amountCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Ajuster le solde',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Montant (+ crédit / - débit)',
                border: OutlineInputBorder(),
                prefixText: 'FCFA ',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Raison (obligatoire)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              final amount = double.tryParse(
                amountCtrl.text.replaceAll(' ', ''),
              );
              if (amount == null || reasonCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx);
              if (!context.mounted) return;
              await _runAction(
                context: context,
                action: () => ref
                    .read(boUserDetailProvider(userId).notifier)
                    .adjustBalance(amount, reasonCtrl.text.trim()),
                successMessage: amount >= 0
                    ? 'Ajustement créditeur enregistré'
                    : 'Ajustement débiteur enregistré',
              );
            },
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );
  }

  Future<void> _runAction({
    required BuildContext context,
    required Future<bool> Function() action,
    required String successMessage,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await action();
    if (!context.mounted) return;
    if (ok) {
      messenger.showSnackBar(SnackBar(content: Text(successMessage)));
    }
  }
}

class _TransactionsCard extends StatelessWidget {
  final List<Map<String, dynamic>> transactions;
  const _TransactionsCard({required this.transactions});

  @override
  Widget build(BuildContext context) {
    return BoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Dernières transactions (${transactions.length})',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          if (transactions.isEmpty)
            const Text(
              'Aucune transaction',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            )
          else
            ...transactions.map((tx) => _TxRow(tx: tx)),
        ],
      ),
    );
  }
}

class _TxRow extends StatelessWidget {
  final Map<String, dynamic> tx;
  const _TxRow({required this.tx});

  @override
  Widget build(BuildContext context) {
    final type = tx['type'] as String? ?? '';
    final amount = (tx['amount'] as num?)?.toDouble() ?? 0;
    final fees = (tx['fees'] as num?)?.toDouble() ?? 0;
    final color = _txColor(type);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.divider, width: 1)),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(_txIcon(type), color: color, size: 16),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx['reference'] as String? ?? '—',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  '${tx['sender_name'] ?? '?'} → ${tx['receiver_name'] ?? '?'}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${amount.toStringAsFixed(0)} FCFA',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
              if (fees > 0)
                Text(
                  'frais: ${fees.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.textHint,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 10),
          Text(
            _formatDate(tx['created_at'] as String? ?? ''),
            style: const TextStyle(fontSize: 10, color: AppColors.textHint),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String label;
  final String value;
  const _Row(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          SizedBox(
            width: 90,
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
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _InfoPill({
    required this.icon,
    required this.label,
    this.color = AppColors.primary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

String _formatDate(String iso) {
  try {
    final dt = DateTime.parse(iso).toLocal();
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  } catch (_) {
    return iso;
  }
}

String _shortId(String? id) {
  if (id == null || id.isEmpty) return '—';
  return id.length <= 8 ? id : id.substring(0, 8);
}

String _roleLabel(String role) {
  switch (role) {
    case 'agent':
      return 'Agent';
    case 'merchant':
      return 'Marchand';
    case 'support':
      return 'Support';
    case 'admin':
      return 'Admin';
    default:
      return 'Client';
  }
}

Color _txColor(String type) {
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

IconData _txIcon(String type) {
  switch (type) {
    case 'transfer':
      return Icons.swap_horiz_rounded;
    case 'cashin':
      return Icons.add_rounded;
    case 'cashout':
      return Icons.remove_rounded;
    case 'payment':
      return Icons.qr_code_rounded;
    case 'adjustment_credit':
      return Icons.arrow_downward_rounded;
    case 'adjustment_debit':
      return Icons.arrow_upward_rounded;
    default:
      return Icons.receipt_long_rounded;
  }
}
