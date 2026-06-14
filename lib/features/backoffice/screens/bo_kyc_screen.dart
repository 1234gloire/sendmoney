import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/services/kyc_storage_service.dart';
import '../../../core/theme/app_colors.dart';
import '../providers/backoffice_provider.dart';
import 'backoffice_shell.dart';

class BoKycScreen extends ConsumerStatefulWidget {
  const BoKycScreen({super.key});

  @override
  ConsumerState<BoKycScreen> createState() => _BoKycScreenState();
}

class _BoKycScreenState extends ConsumerState<BoKycScreen> {
  String? _statusFilter = 'pending';

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(boKycProvider);
    final notifier = ref.read(boKycProvider.notifier);

    final pendingCount = state.items.where((e) => e.status == 'pending').length;

    return Column(
      children: [
        // ── Filter bar ───────────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          color: Colors.white,
          child: Row(
            children: [
              _FilterChip(
                label: 'En attente',
                count: null,
                selected: _statusFilter == 'pending',
                color: AppColors.warning,
                onTap: () {
                  setState(() => _statusFilter = 'pending');
                  notifier.setFilters(status: 'pending');
                },
              ),
              const SizedBox(width: 8),
              _FilterChip(
                label: 'Approuvés',
                count: null,
                selected: _statusFilter == 'approved',
                color: AppColors.success,
                onTap: () {
                  setState(() => _statusFilter = 'approved');
                  notifier.setFilters(status: 'approved');
                },
              ),
              const SizedBox(width: 8),
              _FilterChip(
                label: 'Rejetés',
                count: null,
                selected: _statusFilter == 'rejected',
                color: AppColors.error,
                onTap: () {
                  setState(() => _statusFilter = 'rejected');
                  notifier.setFilters(status: 'rejected');
                },
              ),
              const SizedBox(width: 8),
              _FilterChip(
                label: 'Tous',
                count: null,
                selected: _statusFilter == null,
                color: AppColors.textSecondary,
                onTap: () {
                  setState(() => _statusFilter = null);
                  notifier.setFilters(resetStatus: true);
                },
              ),
              const Spacer(),
              if (_statusFilter == 'pending' && pendingCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$pendingCount en attente sur cette page',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.warning,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),

        // ── Action error ─────────────────────────────────────────────────────
        if (state.actionError != null)
          Container(
            width: double.infinity,
            color: AppColors.error.withValues(alpha: 0.08),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Text(
              state.actionError!,
              style: const TextStyle(color: AppColors.error, fontSize: 13),
            ),
          ),

        // ── Content ──────────────────────────────────────────────────────────
        Expanded(
          child: state.isLoading && state.items.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : state.error != null
              ? _ErrorView(error: state.error!, onRetry: () => notifier.load())
              : state.items.isEmpty
              ? _EmptyView(filter: _statusFilter)
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: state.items.length,
                  itemBuilder: (_, i) => _KycRow(
                    entry: state.items[i],
                    onReview: (action, {newTier, reason}) async {
                      final ok = await notifier.reviewDocument(
                        state.items[i].id,
                        action,
                        newTier: newTier,
                        reason: reason,
                      );
                      if (ok && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              action == 'approve'
                                  ? 'Document approuvé'
                                  : 'Document rejeté',
                            ),
                            backgroundColor: action == 'approve'
                                ? AppColors.success
                                : AppColors.error,
                          ),
                        );
                      }
                    },
                  ),
                ),
        ),

        // ── Pagination ───────────────────────────────────────────────────────
        if (!state.isLoading || state.items.isNotEmpty)
          BoPagination(
            page: state.page,
            totalPages: state.totalPages,
            total: state.total,
            onPrev: state.hasPrev
                ? () => notifier.load(page: state.page - 1)
                : null,
            onNext: state.hasNext
                ? () => notifier.load(page: state.page + 1)
                : null,
          ),
      ],
    );
  }
}

// ─── KYC Row ──────────────────────────────────────────────────────────────────

typedef _ReviewCallback =
    void Function(String action, {String? newTier, String? reason});

class _KycRow extends StatelessWidget {
  final BoKycEntry entry;
  final _ReviewCallback onReview;

  const _KycRow({required this.entry, required this.onReview});

  @override
  Widget build(BuildContext context) {
    final isPending = entry.status == 'pending';
    final isApproved = entry.status == 'approved';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isPending
            ? AppColors.warning.withValues(alpha: 0.04)
            : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isPending
              ? AppColors.warning
              : isApproved
              ? AppColors.success.withValues(alpha: 0.4)
              : AppColors.error.withValues(alpha: 0.4),
          width: isPending ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row: user info + status badge
            Row(
              children: [
                // Avatar
                CircleAvatar(
                  radius: 18,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                  child: Text(
                    entry.userFullName.isNotEmpty
                        ? entry.userFullName[0].toUpperCase()
                        : '?',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.userFullName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        entry.userPhone,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                _StatusBadge(status: entry.status),
              ],
            ),

            const SizedBox(height: 12),
            const Divider(height: 1, color: AppColors.divider),
            const SizedBox(height: 12),

            // Document details
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left column
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _InfoRow(
                        icon: Icons.badge_outlined,
                        label: 'Type',
                        value: _docTypeLabel(entry.documentType),
                      ),
                      if (entry.documentNumber != null)
                        _InfoRow(
                          icon: Icons.numbers_rounded,
                          label: 'Numéro',
                          value: entry.documentNumber!,
                        ),
                      _InfoRow(
                        icon: Icons.verified_user_outlined,
                        label: 'Tier actuel',
                        value: _tierLabel(entry.currentKycTier),
                      ),
                    ],
                  ),
                ),

                // Right column
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _InfoRow(
                        icon: Icons.calendar_today_outlined,
                        label: 'Soumis',
                        value: _formatDate(entry.createdAt),
                      ),
                      if (entry.reviewedAt != null)
                        _InfoRow(
                          icon: Icons.check_circle_outline,
                          label: 'Révisé',
                          value: _formatDate(entry.reviewedAt!),
                        ),
                      if (entry.reviewedByName != null)
                        _InfoRow(
                          icon: Icons.person_outlined,
                          label: 'Par',
                          value: entry.reviewedByName!,
                        ),
                    ],
                  ),
                ),
              ],
            ),

            // Rejection reason
            if (entry.rejectionReason != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 14,
                      color: AppColors.error,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Raison : ${entry.rejectionReason}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // File link + viewer
            if (entry.filePath.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Icon(
                          Icons.attach_file_rounded,
                          size: 14,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            KycStorageService.displayNameForPath(
                              entry.filePath,
                              originalFileName: entry.originalFileName,
                            ),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Voir le document
                  InkWell(
                    onTap: () => _openDocumentViewer(context),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.3),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.visibility_outlined,
                            size: 13,
                            color: AppColors.primary,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Voir',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  // Copier URL
                  InkWell(
                    onTap: () => _copyFilePath(context),
                    borderRadius: BorderRadius.circular(6),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        Icons.copy_rounded,
                        size: 15,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],

            // Actions (only for pending)
            if (isPending) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  BoActionChip(
                    label: 'Approuver',
                    color: AppColors.success,
                    icon: Icons.check_rounded,
                    onTap: () => _showApproveDialog(context),
                  ),
                  const SizedBox(width: 8),
                  BoActionChip(
                    label: 'Rejeter',
                    color: AppColors.error,
                    icon: Icons.close_rounded,
                    onTap: () => _showRejectDialog(context),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _openDocumentViewer(BuildContext context) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _KycDocumentViewerDialog(
        entry: entry,
        onReview: onReview,
      ),
    );
  }

  Future<void> _showApproveDialog(BuildContext context) async {
    String? selectedTier;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => _ApproveDialog(
        currentTier: entry.currentKycTier,
        onTierChanged: (t) => selectedTier = t,
      ),
    );
    if (result == true) {
      onReview('approve', newTier: selectedTier);
    }
  }

  Future<void> _showRejectDialog(BuildContext context) async {
    final reason = await showReasonDialog(context, 'Rejeter le document KYC');
    if (reason != null && reason.isNotEmpty) {
      onReview('reject', reason: reason);
    }
  }

  Future<void> _copyFilePath(BuildContext context) async {
    try {
      final value = await KycStorageService.createDocumentUrl(entry.filePath);
      await Clipboard.setData(ClipboardData(text: value));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Lien securise du document copie'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 1),
      ),
    );
  }

  String _docTypeLabel(String type) {
    const labels = {
      'national_id': "Carte nationale d'identité",
      'passport': 'Passeport',
      'selfie': 'Selfie de vérification',
      'proof_of_address': "Justificatif de domicile",
      'driver_license': 'Permis de conduire',
    };
    return labels[type] ?? type;
  }

  String _tierLabel(String tier) {
    const labels = {
      'tier1': 'Tier 1 (basique)',
      'tier2': 'Tier 2 (intermédiaire)',
      'tier3': 'Tier 3 (avancé)',
    };
    return labels[tier] ?? tier;
  }

  String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/'
        '${dt.month.toString().padLeft(2, '0')}/'
        '${dt.year}';
  }
}

// ─── KYC Document Viewer Dialog ───────────────────────────────────────────────

class _KycDocumentViewerDialog extends StatefulWidget {
  final BoKycEntry entry;
  final _ReviewCallback onReview;

  const _KycDocumentViewerDialog({
    required this.entry,
    required this.onReview,
  });

  @override
  State<_KycDocumentViewerDialog> createState() =>
      _KycDocumentViewerDialogState();
}

class _KycDocumentViewerDialogState extends State<_KycDocumentViewerDialog> {
  String? _signedUrl;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadUrl();
  }

  Future<void> _loadUrl() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final url = await KycStorageService.createDocumentUrl(
        widget.entry.filePath,
        expiresInSeconds: 60 * 15,
      );
      if (!mounted) return;
      setState(() {
        _signedUrl = url;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  bool get _isPdf {
    final path = widget.entry.filePath.toLowerCase();
    return path.endsWith('.pdf');
  }

  Future<void> _openInBrowser() async {
    final url = _signedUrl;
    if (url == null) return;
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _handleApprove() {
    Navigator.pop(context);
    _showApproveDialog();
  }

  void _handleReject() {
    Navigator.pop(context);
    _showRejectDialog();
  }

  Future<void> _showApproveDialog() async {
    if (!mounted) return;
    String? selectedTier;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => _ApproveDialog(
        currentTier: widget.entry.currentKycTier,
        onTierChanged: (t) => selectedTier = t,
      ),
    );
    if (result == true) {
      widget.onReview('approve', newTier: selectedTier);
    }
  }

  Future<void> _showRejectDialog() async {
    if (!mounted) return;
    final reason = await showReasonDialog(context, 'Rejeter le document KYC');
    if (reason != null && reason.isNotEmpty) {
      widget.onReview('reject', reason: reason);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPending = widget.entry.status == 'pending';
    final screenSize = MediaQuery.of(context).size;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        width: screenSize.width.clamp(0, 600),
        constraints: BoxConstraints(
          maxHeight: screenSize.height * 0.88,
        ),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Header ──────────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: AppColors.divider),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.verified_user_outlined,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.entry.userFullName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        Text(
                          _docTypeLabel(widget.entry.documentType),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_signedUrl != null)
                    IconButton(
                      onPressed: _openInBrowser,
                      icon: const Icon(
                        Icons.open_in_new_rounded,
                        size: 18,
                        color: AppColors.textSecondary,
                      ),
                      tooltip: 'Ouvrir dans le navigateur',
                      constraints: const BoxConstraints(),
                      padding: const EdgeInsets.all(6),
                    ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    color: AppColors.textSecondary,
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(6),
                  ),
                ],
              ),
            ),

            // ── Document area ────────────────────────────────────────────────
            Flexible(
              child: _buildDocumentArea(),
            ),

            // ── Actions (pending only) ───────────────────────────────────────
            if (isPending)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(
                  border: Border(
                    top: BorderSide(color: AppColors.divider),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _handleReject,
                        icon: const Icon(Icons.close_rounded, size: 15),
                        label: const Text('Rejeter'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.error,
                          side: const BorderSide(color: AppColors.error),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _handleApprove,
                        icon: const Icon(Icons.check_rounded, size: 15),
                        label: const Text('Approuver'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.success,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDocumentArea() {
    if (_isLoading) {
      return const SizedBox(
        height: 220,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return SizedBox(
        height: 160,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: AppColors.error,
                size: 36,
              ),
              const SizedBox(height: 10),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.error,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: _loadUrl,
                icon: const Icon(Icons.refresh_rounded, size: 15),
                label: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }

    if (_isPdf) {
      return SizedBox(
        height: 200,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.picture_as_pdf_rounded,
                size: 56,
                color: AppColors.error,
              ),
              const SizedBox(height: 12),
              const Text(
                'Document PDF',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Ouvrez dans le navigateur pour consulter le document.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _openInBrowser,
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text('Ouvrir le PDF'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Image viewer avec zoom/pan
    return ClipRRect(
      borderRadius: const BorderRadius.only(
        bottomLeft: Radius.circular(16),
        bottomRight: Radius.circular(16),
      ),
      child: InteractiveViewer(
        minScale: 0.5,
        maxScale: 5.0,
        child: CachedNetworkImage(
          imageUrl: _signedUrl!,
          fit: BoxFit.contain,
          placeholder: (_, __) => const SizedBox(
            height: 220,
            child: Center(child: CircularProgressIndicator()),
          ),
          errorWidget: (_, __, ___) => const SizedBox(
            height: 160,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.broken_image_outlined,
                    size: 40,
                    color: AppColors.textHint,
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Impossible de charger l\'image',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _docTypeLabel(String type) {
    const labels = {
      'national_id': "Carte nationale d'identité",
      'passport': 'Passeport',
      'selfie': 'Selfie de vérification',
      'proof_of_address': 'Justificatif de domicile',
      'driver_license': 'Permis de conduire',
    };
    return labels[type] ?? type;
  }
}

// ─── Approve Dialog ───────────────────────────────────────────────────────────

class _ApproveDialog extends StatefulWidget {
  final String currentTier;
  final ValueChanged<String?> onTierChanged;

  const _ApproveDialog({
    required this.currentTier,
    required this.onTierChanged,
  });

  @override
  State<_ApproveDialog> createState() => _ApproveDialogState();
}

class _ApproveDialogState extends State<_ApproveDialog> {
  String? _selectedTier;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Approuver le document',
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tier actuel : ${_tierLabel(widget.currentTier)}',
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Mettre à niveau le tier KYC (optionnel) :',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          ..._buildTierOptions(),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        ElevatedButton.icon(
          onPressed: () {
            widget.onTierChanged(_selectedTier);
            Navigator.pop(context, true);
          },
          icon: const Icon(Icons.check_rounded, size: 16),
          label: const Text('Approuver'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.success,
            foregroundColor: Colors.white,
          ),
        ),
      ],
    );
  }

  List<Widget> _buildTierOptions() {
    const tiers = [
      ('Aucun changement', null),
      ('Tier 2 — intermédiaire', 'tier2'),
      ('Tier 3 — avancé', 'tier3'),
    ];
    return tiers.map((t) {
      final isSelected = _selectedTier == t.$2;
      return InkWell(
        onTap: () => setState(() => _selectedTier = t.$2),
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? AppColors.primary : AppColors.divider,
                    width: 2,
                  ),
                ),
                child: isSelected
                    ? Center(
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.primary,
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 8),
              Text(t.$1, style: const TextStyle(fontSize: 13)),
            ],
          ),
        ),
      );
    }).toList();
  }

  String _tierLabel(String tier) {
    const labels = {
      'tier1': 'Tier 1 (basique)',
      'tier2': 'Tier 2 (intermédiaire)',
      'tier3': 'Tier 3 (avancé)',
    };
    return labels[tier] ?? tier;
  }
}

// ─── Status Badge ─────────────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  final String status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'approved' => ('Approuvé', AppColors.success),
      'rejected' => ('Rejeté', AppColors.error),
      _ => ('En attente', AppColors.warning),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

// ─── Info Row ─────────────────────────────────────────────────────────────────

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 13, color: AppColors.textSecondary),
          const SizedBox(width: 5),
          Text(
            '$label : ',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          Flexible(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Filter Chip ──────────────────────────────────────────────────────────────

class _FilterChip extends StatelessWidget {
  final String label;
  final int? count;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? color : AppColors.divider),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                color: selected ? color : AppColors.textSecondary,
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Empty / Error views ──────────────────────────────────────────────────────

class _EmptyView extends StatelessWidget {
  final String? filter;

  const _EmptyView({this.filter});

  @override
  Widget build(BuildContext context) {
    final label = filter == 'pending'
        ? 'Aucun document en attente de révision'
        : filter == 'approved'
        ? 'Aucun document approuvé'
        : filter == 'rejected'
        ? 'Aucun document rejeté'
        : 'Aucun document KYC';
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.verified_user_outlined,
            size: 56,
            color: AppColors.divider,
          ),
          const SizedBox(height: 12),
          Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;

  const _ErrorView({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 48,
            color: AppColors.error,
          ),
          const SizedBox(height: 12),
          Text(
            error,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: AppColors.error),
          ),
          const SizedBox(height: 16),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Réessayer'),
          ),
        ],
      ),
    );
  }
}
