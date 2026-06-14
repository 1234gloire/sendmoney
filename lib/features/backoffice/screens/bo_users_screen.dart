import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/models/user_model.dart';
import '../../../core/theme/app_colors.dart';
import '../../../app/routes.dart';
import '../../../features/auth/providers/auth_provider.dart';
import '../providers/backoffice_provider.dart';
import 'backoffice_shell.dart';

class BoUsersScreen extends ConsumerStatefulWidget {
  const BoUsersScreen({super.key});

  @override
  ConsumerState<BoUsersScreen> createState() => _BoUsersScreenState();
}

class _BoUsersScreenState extends ConsumerState<BoUsersScreen> {
  final _searchCtrl = TextEditingController();
  String? _selectedRole;
  String? _selectedStatus;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _applyFilters() {
    ref
        .read(boUsersProvider.notifier)
        .setFilters(
          search: _searchCtrl.text,
          role: _selectedRole,
          status: _selectedStatus,
        );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(boUsersProvider);
    final currentUser = ref.watch(authProvider).user;
    final isAdmin = currentUser?.role == UserRole.admin;

    return Column(
      children: [
        // Filters bar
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
                  onSubmitted: (_) => _applyFilters(),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: _applyFilters,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(92, 38),
                ),
                child: const Text('Chercher'),
              ),
              const SizedBox(width: 12),
              _FilterDropdown(
                value: _selectedRole,
                hint: 'Rôle',
                items: const {
                  'user': 'Client',
                  'agent': 'Agent',
                  'merchant': 'Marchand',
                  'support': 'Support',
                  'admin': 'Admin',
                },
                onChanged: (v) {
                  setState(() => _selectedRole = v);
                  _applyFilters();
                },
              ),
              const SizedBox(width: 12),
              _FilterDropdown(
                value: _selectedStatus,
                hint: 'Statut',
                items: const {'active': 'Actif', 'suspended': 'Suspendu'},
                onChanged: (v) {
                  setState(() => _selectedStatus = v);
                  _applyFilters();
                },
              ),
              const SizedBox(width: 12),
              if (_selectedRole != null ||
                  _selectedStatus != null ||
                  _searchCtrl.text.isNotEmpty)
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _selectedRole = null;
                      _selectedStatus = null;
                      _searchCtrl.clear();
                    });
                    _applyFilters();
                  },
                  icon: const Icon(Icons.clear_rounded, size: 16),
                  label: const Text('Effacer'),
                ),
              const Spacer(),
              IconButton(
                onPressed: () => ref.read(boUsersProvider.notifier).load(),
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
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _SummaryPill(
                icon: Icons.people_outline_rounded,
                label: '${state.total} utilisateur(s)',
              ),
              if (_selectedRole != null)
                _SummaryPill(
                  icon: Icons.badge_outlined,
                  label: 'Rôle: ${_roleLabel(_selectedRole!)}',
                ),
              if (_selectedStatus != null)
                _SummaryPill(
                  icon: Icons.verified_user_outlined,
                  label:
                      'Statut: ${_selectedStatus == 'active' ? 'Actif' : 'Suspendu'}',
                ),
              if (_searchCtrl.text.trim().isNotEmpty)
                _SummaryPill(
                  icon: Icons.search_rounded,
                  label: 'Recherche: ${_searchCtrl.text.trim()}',
                ),
            ],
          ),
        ),
        // Error
        if (state.actionError != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            color: AppColors.error.withValues(alpha: 0.08),
            child: Row(
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: AppColors.error,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(
                  state.actionError!,
                  style: const TextStyle(color: AppColors.error, fontSize: 13),
                ),
              ],
            ),
          ),
        // Table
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
                    'Aucun utilisateur trouvé',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: state.items.length,
                  itemBuilder: (_, i) => _UserRow(
                    entry: state.items[i],
                    isAdmin: isAdmin,
                    onTap: () => context.push(
                      '${AppRoutes.backofficeUsers}/${state.items[i].id}',
                    ),
                  ),
                ),
        ),
        // Pagination
        Container(
          color: Colors.white,
          child: BoPagination(
            page: state.page,
            totalPages: state.totalPages,
            total: state.total,
            onPrev: state.hasPrev
                ? () => ref
                      .read(boUsersProvider.notifier)
                      .load(page: state.page - 1)
                : null,
            onNext: state.hasNext
                ? () => ref
                      .read(boUsersProvider.notifier)
                      .load(page: state.page + 1)
                : null,
          ),
        ),
      ],
    );
  }
}

class _UserRow extends ConsumerWidget {
  final BoUserEntry entry;
  final bool isAdmin;
  final VoidCallback onTap;

  const _UserRow({
    required this.entry,
    required this.isAdmin,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: BoCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            // Avatar
            CircleAvatar(
              radius: 18,
              backgroundColor: AppColors.primary.withValues(alpha: 0.1),
              child: Text(
                entry.fullName.isNotEmpty
                    ? entry.fullName[0].toUpperCase()
                    : '?',
                style: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(width: 14),
            // Name + phone
            SizedBox(
              width: 180,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.fullName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    entry.phone,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            // Role badge
            _Badge(
              label: _roleLabel(entry.role),
              color: _roleColor(entry.role),
            ),
            const SizedBox(width: 10),
            // Status badge
            _Badge(
              label: entry.status == 'active' ? 'Actif' : 'Suspendu',
              color: entry.status == 'active'
                  ? AppColors.success
                  : AppColors.error,
            ),
            const SizedBox(width: 10),
            // Frozen badge
            if (entry.isFrozen)
              _Badge(label: 'Wallet gelé', color: AppColors.warning),
            const Spacer(),
            // Balance
            Text(
              '${_fmtNum(entry.balance)} ${entry.currency}',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(width: 20),
            // Actions
            BoActionChip(
              label: 'Détail',
              onTap: onTap,
              icon: Icons.open_in_new_rounded,
            ),
            const SizedBox(width: 6),
            if (!entry.isFrozen)
              BoActionChip(
                label: 'Geler',
                color: AppColors.warning,
                icon: Icons.ac_unit_rounded,
                onTap: () async {
                  final reason = await showReasonDialog(
                    context,
                    'Raison du gel',
                  );
                  if (reason != null) {
                    ref
                        .read(boUsersProvider.notifier)
                        .freezeWallet(entry.id, reason);
                  }
                },
              )
            else
              BoActionChip(
                label: 'Dégeler',
                color: AppColors.success,
                icon: Icons.lock_open_rounded,
                onTap: () async {
                  final reason = await showReasonDialog(
                    context,
                    'Raison du dégel',
                  );
                  if (reason != null) {
                    ref
                        .read(boUsersProvider.notifier)
                        .unfreezeWallet(entry.id, reason);
                  }
                },
              ),
            if (isAdmin) ...[
              const SizedBox(width: 6),
              BoActionChip(
                label: entry.status == 'active' ? 'Suspendre' : 'Activer',
                color: entry.status == 'active'
                    ? AppColors.error
                    : AppColors.success,
                icon: entry.status == 'active'
                    ? Icons.block_rounded
                    : Icons.check_circle_outline_rounded,
                onTap: () async {
                  final newStatus = entry.status == 'active'
                      ? 'suspended'
                      : 'active';
                  final reason = await showReasonDialog(
                    context,
                    newStatus == 'suspended'
                        ? 'Raison de la suspension'
                        : 'Raison de la réactivation',
                  );
                  if (reason != null) {
                    ref
                        .read(boUsersProvider.notifier)
                        .updateStatus(entry.id, newStatus, reason);
                  }
                },
              ),
            ],
          ],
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: color,
          fontWeight: FontWeight.w600,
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

class _FilterDropdown extends StatelessWidget {
  final String? value;
  final String hint;
  final Map<String, String> items;
  final ValueChanged<String?> onChanged;

  const _FilterDropdown({
    required this.value,
    required this.hint,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: DropdownButtonHideUnderline(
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
      ),
    );
  }
}

String _roleLabel(String role) {
  const labels = {
    'user': 'Client',
    'agent': 'Agent',
    'merchant': 'Marchand',
    'support': 'Support',
    'admin': 'Admin',
  };
  return labels[role] ?? role;
}

Color _roleColor(String role) {
  switch (role) {
    case 'admin':
      return AppColors.error;
    case 'support':
      return AppColors.warning;
    case 'agent':
      return AppColors.success;
    case 'merchant':
      return AppColors.paymentColor;
    default:
      return AppColors.primary;
  }
}

String _fmtNum(double v) {
  if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
  if (v >= 1000) return '${(v / 1000).toStringAsFixed(0)}k';
  return v.toStringAsFixed(0);
}
