import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/transaction_model.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../providers/my_disputes_provider.dart';

class ReportDisputeScreen extends ConsumerStatefulWidget {
  final String transactionId;
  final TransactionType transactionType;
  final double transactionAmount;
  final String? transactionReference;

  const ReportDisputeScreen({
    super.key,
    required this.transactionId,
    required this.transactionType,
    required this.transactionAmount,
    this.transactionReference,
  });

  @override
  ConsumerState<ReportDisputeScreen> createState() =>
      _ReportDisputeScreenState();
}

class _ReportDisputeScreenState extends ConsumerState<ReportDisputeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descCtrl = TextEditingController();
  String? _selectedType;
  bool _loading = false;
  bool _submitted = false;

  @override
  void dispose() {
    _descCtrl.dispose();
    super.dispose();
  }

  List<_DisputeTypeOption> get _availableTypes {
    switch (widget.transactionType) {
      case TransactionType.transfer:
        return const [
          _DisputeTypeOption(
            value: 'wrong_recipient',
            label: 'Mauvais destinataire',
            description: 'L\'argent a été envoyé à la mauvaise personne',
            icon: Icons.person_off_outlined,
          ),
          _DisputeTypeOption(
            value: 'double_attempt',
            label: 'Double tentative',
            description: 'La transaction a été débitée deux fois',
            icon: Icons.repeat_rounded,
          ),
          _DisputeTypeOption(
            value: 'other',
            label: 'Autre problème',
            description: 'Autre situation non listée ci-dessus',
            icon: Icons.help_outline_rounded,
          ),
        ];
      case TransactionType.merchantPayment:
        return const [
          _DisputeTypeOption(
            value: 'merchant_dispute',
            label: 'Litige marchand',
            description: 'Le marchand conteste ou le paiement est incorrect',
            icon: Icons.storefront_outlined,
          ),
          _DisputeTypeOption(
            value: 'double_attempt',
            label: 'Double tentative',
            description: 'Le paiement a été débité deux fois',
            icon: Icons.repeat_rounded,
          ),
          _DisputeTypeOption(
            value: 'other',
            label: 'Autre problème',
            description: 'Autre situation non listée ci-dessus',
            icon: Icons.help_outline_rounded,
          ),
        ];
      case TransactionType.withdrawal:
        return const [
          _DisputeTypeOption(
            value: 'cash_not_received',
            label: 'Cash non reçu',
            description: 'Le retrait a été débité mais le cash n\'a pas été remis',
            icon: Icons.money_off_rounded,
          ),
          _DisputeTypeOption(
            value: 'other',
            label: 'Autre problème',
            description: 'Autre situation non listée ci-dessus',
            icon: Icons.help_outline_rounded,
          ),
        ];
      default:
        return const [
          _DisputeTypeOption(
            value: 'other',
            label: 'Autre problème',
            description: 'Décrivez votre problème ci-dessous',
            icon: Icons.help_outline_rounded,
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_submitted) {
      return _SuccessScreen(
        onClose: () => context.pop(),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Signaler un problème'),
        centerTitle: false,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // Info transaction
            _TxInfoCard(
              amount: widget.transactionAmount,
              reference: widget.transactionReference,
              type: widget.transactionType,
            ),
            const SizedBox(height: 24),

            // Sélection du type
            const Text(
              'Quel est le problème ?',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            ..._availableTypes.map((opt) => _TypeTile(
                  option: opt,
                  selected: _selectedType == opt.value,
                  onTap: () => setState(() => _selectedType = opt.value),
                )),
            if (_selectedType == null && _loading)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Sélectionnez un type de problème',
                  style: TextStyle(color: AppColors.error, fontSize: 12),
                ),
              ),
            const SizedBox(height: 24),

            // Description
            const Text(
              'Décrivez le problème',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _descCtrl,
              maxLines: 5,
              maxLength: 500,
              decoration: const InputDecoration(
                hintText:
                    'Expliquez en détail ce qui s\'est passé. Plus vous donnez de contexte, plus vite nous pourrons vous aider.',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.all(14),
                alignLabelWithHint: true,
              ),
              validator: (v) {
                if (v == null || v.trim().length < 10) {
                  return 'La description doit contenir au moins 10 caractères';
                }
                return null;
              },
            ),
            const SizedBox(height: 8),

            // Disclaimer
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.3),
                ),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: AppColors.warning,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Notre équipe examinera votre dossier dans les 48h ouvrées. '
                      'Vous serez notifié de l\'avancement.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),

            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Soumettre le dossier',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (_selectedType == null) {
      setState(() => _loading = true); // triggers error display
      setState(() => _loading = false);
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);
    final err = await ref.read(myDisputesProvider.notifier).report(
          transactionId: widget.transactionId,
          type: _selectedType!,
          description: _descCtrl.text.trim(),
        );
    if (!mounted) return;
    if (err != null) {
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      setState(() => _submitted = true);
    }
  }
}

// ─── Transaction Info Card ────────────────────────────────────────────────────

class _TxInfoCard extends StatelessWidget {
  final double amount;
  final String? reference;
  final TransactionType type;

  const _TxInfoCard({
    required this.amount,
    required this.type,
    this.reference,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.receipt_long_outlined,
              color: AppColors.error,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _txTypeLabel(type),
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
                Text(
                  CurrencyFormatter.format(amount),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          if (reference != null)
            Text(
              reference!,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textHint,
                fontFamily: 'monospace',
              ),
            ),
        ],
      ),
    );
  }

  String _txTypeLabel(TransactionType t) {
    switch (t) {
      case TransactionType.transfer:       return 'Transfert';
      case TransactionType.merchantPayment: return 'Paiement marchand';
      case TransactionType.withdrawal:     return 'Retrait';
      default:                             return 'Transaction';
    }
  }
}

// ─── Type Tile ────────────────────────────────────────────────────────────────

class _DisputeTypeOption {
  final String value;
  final String label;
  final String description;
  final IconData icon;

  const _DisputeTypeOption({
    required this.value,
    required this.label,
    required this.description,
    required this.icon,
  });
}

class _TypeTile extends StatelessWidget {
  final _DisputeTypeOption option;
  final bool selected;
  final VoidCallback onTap;

  const _TypeTile({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.06)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.divider,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: (selected ? AppColors.primary : AppColors.textSecondary)
                    .withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                option.icon,
                size: 18,
                color: selected ? AppColors.primary : AppColors.textSecondary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? AppColors.primary
                          : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    option.description,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? AppColors.primary : AppColors.textHint,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Success Screen ───────────────────────────────────────────────────────────

class _SuccessScreen extends StatelessWidget {
  final VoidCallback onClose;
  const _SuccessScreen({required this.onClose});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.success,
                  size: 48,
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Dossier soumis',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Votre dossier a été transmis à notre équipe support.\n\n'
                'Vous pouvez suivre son avancement depuis votre historique de transactions.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 40),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: onClose,
                  child: const Text('Retour à l\'historique'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
