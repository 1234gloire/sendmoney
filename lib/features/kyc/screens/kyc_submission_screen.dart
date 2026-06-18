import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/routes.dart';
import '../../../core/models/user_model.dart';
import '../../../core/services/kyc_storage_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/providers/auth_provider.dart';
import '../../remittance/theme/remittance_theme.dart';
import '../providers/kyc_provider.dart';

class KycSubmissionScreen extends ConsumerStatefulWidget {
  final bool fromOnboarding;

  const KycSubmissionScreen({super.key, this.fromOnboarding = false});

  @override
  ConsumerState<KycSubmissionScreen> createState() =>
      _KycSubmissionScreenState();
}

class _KycSubmissionScreenState extends ConsumerState<KycSubmissionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _documentNumberCtrl = TextEditingController();
  String _documentType = 'national_id';

  // Unified file state — populated by camera, gallery, or file picker
  Uint8List? _fileBytes;
  String? _fileName;
  int? _fileSize;
  String? _fileError;

  bool get _hasFile => _fileBytes != null && _fileBytes!.isNotEmpty;

  @override
  void dispose() {
    _documentNumberCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final state = ref.watch(userKycProvider);
    final pendingCount = state.documents
        .where((doc) => doc.status == 'pending')
        .length;

    return Scaffold(
      backgroundColor: RemitColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: AppColors.textPrimary,
        automaticallyImplyLeading: !widget.fromOnboarding,
        title: const Text('Verification KYC'),
      ),
      body: PopScope(
        canPop: !widget.fromOnboarding,
        child: RefreshIndicator(
          onRefresh: () => ref.read(userKycProvider.notifier).load(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _TierHero(
                user: user,
                pendingCount: pendingCount,
                fromOnboarding: widget.fromOnboarding,
              ),
              const SizedBox(height: 16),
              _SubmissionCard(
                formKey: _formKey,
                documentType: _documentType,
                documentNumberCtrl: _documentNumberCtrl,
                selectedFileName: _fileName,
                selectedFileSize: _fileSize,
                fileError: _fileError,
                isSubmitting: state.isSubmitting,
                actionError: state.actionError,
                onDocumentTypeChanged: (value) =>
                    setState(() => _documentType = value),
                onPickFile: _showPickerSheet,
                onClearFile: !_hasFile
                    ? null
                    : () => setState(() {
                        _fileBytes = null;
                        _fileName = null;
                        _fileSize = null;
                        _fileError = null;
                      }),
                onSubmit: _submit,
              ),
              const SizedBox(height: 16),
              _HistorySection(
                isLoading: state.isLoading,
                error: state.error,
                documents: state.documents,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Submit ──────────────────────────────────────────────────────────────────

  Future<void> _submit() async {
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    if (!_hasFile) {
      setState(() => _fileError = 'Le document est obligatoire');
      return;
    }

    final ok = await ref
        .read(userKycProvider.notifier)
        .submitDocument(
          documentType: _documentType,
          documentNumber: _requiresDocumentNumber(_documentType)
              ? _documentNumberCtrl.text
              : null,
          fileBytes: _fileBytes!,
          fileName: _fileName!,
        );

    if (!mounted) return;

    if (ok) {
      await ref.read(authProvider.notifier).refreshAuthenticatedProfile();
      if (!mounted) return;
      _documentNumberCtrl.clear();
      setState(() {
        _fileBytes = null;
        _fileName = null;
        _fileSize = null;
        _fileError = null;
      });
      if (widget.fromOnboarding) {
        await _showOnboardingSuccess();
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Document KYC soumis pour revue'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // ── Picker sheet ────────────────────────────────────────────────────────────

  Future<void> _showPickerSheet() async {
    final choice = await showModalBottomSheet<_PickerSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _PickerSourceSheet(),
    );
    if (choice == null || !mounted) return;

    switch (choice) {
      case _PickerSource.camera:
        await _pickFromCamera();
      case _PickerSource.gallery:
        await _pickFromGallery();
      case _PickerSource.pdf:
        await _pickPdf();
    }
  }

  // ── Camera ──────────────────────────────────────────────────────────────────

  Future<void> _pickFromCamera() async {
    try {
      final picker = ImagePicker();
      final xFile = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        maxWidth: 1920,
        maxHeight: 1920,
      );
      if (xFile == null) return;
      await _applyXFile(xFile);
    } catch (e) {
      _setFileError(e);
    }
  }

  // ── Gallery — via FilePicker (plus fiable multi-plateforme) ─────────────────

  Future<void> _pickFromGallery() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        withData: true,
        type: FileType.image,
        dialogTitle: 'Choisir une image',
      );
      final file = result?.files.single;
      if (file == null) return;

      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        setState(() => _fileError = 'Lecture de l\'image impossible');
        return;
      }
      if (bytes.length > KycStorageService.maxFileSizeBytes) {
        setState(() => _fileError = 'L\'image dépasse la limite de 10 Mo');
        return;
      }
      final normalizedFileName = _normalizedImageFileName(file.name);
      setState(() {
        _fileBytes = bytes;
        _fileName = normalizedFileName;
        _fileSize = bytes.length;
        _fileError = null;
      });
    } catch (e) {
      _setFileError(e);
    }
  }

  Future<void> _applyXFile(XFile xFile) async {
    final bytes = await xFile.readAsBytes();
    if (bytes.isEmpty) {
      setState(() => _fileError = 'Lecture de l\'image impossible');
      return;
    }
    if (bytes.length > KycStorageService.maxFileSizeBytes) {
      setState(() => _fileError = 'L\'image dépasse la limite de 10 Mo');
      return;
    }
    final normalizedFileName = _normalizedImageFileName(xFile.name);
    setState(() {
      _fileBytes = bytes;
      _fileName = normalizedFileName;
      _fileSize = bytes.length;
      _fileError = null;
    });
  }

  // ── PDF ─────────────────────────────────────────────────────────────────────

  Future<void> _pickPdf() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        withData: true,
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        dialogTitle: 'Choisir un PDF',
      );
      final file = result?.files.single;
      if (file == null) return;

      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        setState(
          () => _fileError =
              'Lecture du fichier impossible. Réessayez avec un autre document.',
        );
        return;
      }
      if (file.size > KycStorageService.maxFileSizeBytes) {
        setState(() => _fileError = 'Le fichier dépasse la limite de 10 Mo');
        return;
      }
      setState(() {
        _fileBytes = bytes;
        _fileName = file.name;
        _fileSize = file.size;
        _fileError = null;
      });
    } catch (e) {
      _setFileError(e);
    }
  }

  void _setFileError(Object e) {
    setState(() => _fileError = e.toString().replaceFirst('Exception: ', ''));
  }

  Future<void> _showOnboardingSuccess() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Document envoye'),
        content: const Text(
          'Votre document KYC a bien ete soumis. Vous pouvez maintenant continuer dans l application pendant la revue admin.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Continuer'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    await ref.read(authProvider.notifier).refreshAuthenticatedProfile();
    if (!mounted) return;
    final authState = ref.read(authProvider);
    context.go(
      defaultRouteForResolvedAuth(
        authState.user,
        requiresKycSubmission: authState.requiresKycSubmission,
      ),
    );
  }
}

class _TierHero extends StatelessWidget {
  final UserModel? user;
  final int pendingCount;
  final bool fromOnboarding;

  const _TierHero({
    required this.user,
    required this.pendingCount,
    required this.fromOnboarding,
  });

  @override
  Widget build(BuildContext context) {
    final isVerified = user?.kycTier == KycTier.tier3;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [RemitColors.gradientStart, RemitColors.gradientEnd],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.verified_user_rounded,
                  color: Colors.white, size: 24),
              const SizedBox(width: 10),
              Text(
                isVerified ? 'Identité vérifiée' : 'Vérification d\'identité',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            isVerified
                ? 'Votre identité est vérifiée. Vous pouvez envoyer de l\'argent en toute sérénité.'
                : fromOnboarding
                    ? 'Pour envoyer de l\'argent à l\'international, la loi exige de vérifier votre identité. Ajoutez une pièce d\'identité officielle pour activer votre compte.'
                    : 'La vérification de votre identité est obligatoire pour effectuer des transferts internationaux. Ajoutez une pièce d\'identité officielle.',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (pendingCount > 0)
                _HeroTag(
                  icon: Icons.hourglass_top_rounded,
                  label:
                      '$pendingCount document${pendingCount > 1 ? 's' : ''} en cours de vérification',
                ),
              const _HeroTag(
                icon: Icons.lock_outline_rounded,
                label: 'Données sécurisées',
              ),
              if (fromOnboarding && !isVerified)
                const _HeroTag(
                  icon: Icons.gpp_good_outlined,
                  label: 'Obligatoire pour envoyer',
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SubmissionCard extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final String documentType;
  final TextEditingController documentNumberCtrl;
  final String? selectedFileName;
  final int? selectedFileSize;
  final String? fileError;
  final bool isSubmitting;
  final String? actionError;
  final ValueChanged<String> onDocumentTypeChanged;
  final Future<void> Function() onPickFile;
  final VoidCallback? onClearFile;
  final Future<void> Function() onSubmit;

  const _SubmissionCard({
    required this.formKey,
    required this.documentType,
    required this.documentNumberCtrl,
    required this.selectedFileName,
    required this.selectedFileSize,
    required this.fileError,
    required this.isSubmitting,
    required this.actionError,
    required this.onDocumentTypeChanged,
    required this.onPickFile,
    required this.onClearFile,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.divider),
      ),
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Soumettre un document',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Choisissez une photo ou un PDF. Le document sera televerse de facon securisee avant la revue admin.',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: documentType,
              decoration: const InputDecoration(
                labelText: 'Type de document',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'national_id',
                  child: Text("Carte nationale d'identite"),
                ),
                DropdownMenuItem(value: 'passport', child: Text('Passeport')),
                DropdownMenuItem(
                  value: 'driver_license',
                  child: Text('Permis de conduire'),
                ),
                DropdownMenuItem(
                  value: 'proof_of_address',
                  child: Text('Justificatif de domicile'),
                ),
                DropdownMenuItem(
                  value: 'selfie',
                  child: Text('Selfie de verification'),
                ),
              ],
              onChanged: (value) {
                if (value != null) onDocumentTypeChanged(value);
              },
            ),
            if (_requiresDocumentNumber(documentType)) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: documentNumberCtrl,
                decoration: const InputDecoration(
                  labelText: 'Numero du document',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (_requiresDocumentNumber(documentType) &&
                      value != null &&
                      value.trim().isEmpty) {
                    return 'Le numero du document est obligatoire';
                  }
                  return null;
                },
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: isSubmitting ? null : onPickFile,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(
                selectedFileName == null
                    ? 'Photo, galerie ou PDF'
                    : 'Remplacer le document',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Photo caméra, galerie ou PDF. Taille max : 10 Mo.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            if (selectedFileName != null && selectedFileSize != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: RemitColors.accent.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: RemitColors.accent.withValues(alpha: 0.12),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _fileIcon(selectedFileName!),
                      color: RemitColors.accent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            selectedFileName!,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _formatFileSize(selectedFileSize!),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onClearFile != null)
                      IconButton(
                        onPressed: isSubmitting ? null : onClearFile,
                        icon: const Icon(Icons.close_rounded),
                        tooltip: 'Retirer',
                      ),
                  ],
                ),
              ),
            ],
            if (fileError != null) ...[
              const SizedBox(height: 10),
              Text(
                fileError!,
                style: const TextStyle(fontSize: 12, color: AppColors.error),
              ),
            ],
            if (actionError != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: 0.18),
                  ),
                ),
                child: Text(
                  actionError!,
                  style: const TextStyle(fontSize: 12, color: AppColors.error),
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: isSubmitting ? null : onSubmit,
                icon: isSubmitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_file_rounded),
                label: Text(
                  isSubmitting ? 'Envoi en cours...' : 'Soumettre pour revue',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistorySection extends StatelessWidget {
  final bool isLoading;
  final String? error;
  final List<UserKycDocument> documents;

  const _HistorySection({
    required this.isLoading,
    required this.error,
    required this.documents,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Mes documents',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          if (isLoading && documents.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            )
          else if (error != null && documents.isEmpty)
            Text(
              error!,
              style: const TextStyle(color: AppColors.error, fontSize: 13),
            )
          else if (documents.isEmpty)
            const Text(
              'Aucun document soumis pour le moment.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            )
          else
            Column(
              children: documents
                  .map((document) => _DocumentTile(document: document))
                  .toList(),
            ),
        ],
      ),
    );
  }
}

class _DocumentTile extends StatelessWidget {
  final UserKycDocument document;

  const _DocumentTile({required this.document});

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(document.status);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _docTypeLabel(document.documentType),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              _StatusPill(status: document.status),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Soumis le ${_formatDate(document.createdAt)}',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          if (document.documentNumber != null &&
              document.documentNumber!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Numero: ${document.documentNumber}',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 8),
          InkWell(
            onTap: () => _copyDocumentLink(context),
            borderRadius: BorderRadius.circular(6),
            child: Row(
              children: [
                const Icon(
                  Icons.attach_file_rounded,
                  size: 14,
                  color: RemitColors.accent,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    KycStorageService.displayNameForPath(
                      document.filePath,
                      originalFileName: document.originalFileName,
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      color: RemitColors.accent,
                      decoration: TextDecoration.underline,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(
                  Icons.copy_rounded,
                  size: 14,
                  color: RemitColors.accent,
                ),
              ],
            ),
          ),
          if (document.rejectionReason != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Raison du rejet: ${document.rejectionReason}',
                style: const TextStyle(fontSize: 12, color: AppColors.error),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _copyDocumentLink(BuildContext context) async {
    try {
      final value = await KycStorageService.createDocumentUrl(
        document.filePath,
      );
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
        content: Text('Lien du document copie'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 1),
      ),
    );
  }
}

class _HeroTag extends StatelessWidget {
  final IconData icon;
  final String label;

  const _HeroTag({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String status;

  const _StatusPill({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        _statusLabel(status),
        style: TextStyle(
          fontSize: 11,
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

String _docTypeLabel(String type) {
  switch (type) {
    case 'national_id':
      return "Carte nationale d'identite";
    case 'passport':
      return 'Passeport';
    case 'driver_license':
      return 'Permis de conduire';
    case 'proof_of_address':
      return 'Justificatif de domicile';
    case 'selfie':
      return 'Selfie de verification';
    default:
      return type;
  }
}

bool _requiresDocumentNumber(String type) {
  return type == 'national_id' ||
      type == 'passport' ||
      type == 'driver_license';
}

String _statusLabel(String status) {
  switch (status) {
    case 'approved':
      return 'Approuve';
    case 'rejected':
      return 'Rejete';
    case 'pending':
    default:
      return 'En attente';
  }
}

Color _statusColor(String status) {
  switch (status) {
    case 'approved':
      return AppColors.success;
    case 'rejected':
      return AppColors.error;
    case 'pending':
    default:
      return AppColors.warning;
  }
}

String _formatDate(DateTime date) {
  return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
}

String _normalizedImageFileName(String rawName) {
  final trimmed = rawName.trim();
  final dot = trimmed.lastIndexOf('.');
  final base = dot > 0 ? trimmed.substring(0, dot) : trimmed;
  final extension = dot > 0 ? trimmed.substring(dot + 1).toLowerCase() : '';
  final normalizedExtension =
      KycStorageService.allowedExtensions.contains(extension)
      ? extension
      : 'jpg';
  final normalizedBase = base.isEmpty ? 'document' : base;
  return '$normalizedBase.$normalizedExtension';
}

String _formatFileSize(int bytes) {
  if (bytes < 1024) {
    return '$bytes o';
  }
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} Ko';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} Mo';
}

IconData _fileIcon(String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.pdf')) {
    return Icons.picture_as_pdf_rounded;
  }
  return Icons.image_outlined;
}

// ─── Picker source ────────────────────────────────────────────────────────────

enum _PickerSource { camera, gallery, pdf }

class _PickerSourceSheet extends StatelessWidget {
  const _PickerSourceSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Ajouter un document',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            _SourceTile(
              icon: Icons.camera_alt_rounded,
              color: RemitColors.accent,
              title: 'Prendre une photo',
              subtitle: 'Caméra frontale ou arrière',
              onTap: () => Navigator.pop(context, _PickerSource.camera),
            ),
            const SizedBox(height: 10),
            _SourceTile(
              icon: Icons.photo_library_rounded,
              color: const Color(0xFF7C3AED),
              title: 'Depuis la galerie',
              subtitle: 'JPG ou PNG depuis vos photos',
              onTap: () => Navigator.pop(context, _PickerSource.gallery),
            ),
            const SizedBox(height: 10),
            _SourceTile(
              icon: Icons.picture_as_pdf_rounded,
              color: AppColors.error,
              title: 'Document PDF',
              subtitle: 'Fichier PDF depuis le stockage',
              onTap: () => Navigator.pop(context, _PickerSource.pdf),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SourceTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.18)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: color.withValues(alpha: 0.6),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}
