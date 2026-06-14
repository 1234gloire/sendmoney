import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../../wallet/providers/wallet_provider.dart';

class TransferScreen extends ConsumerStatefulWidget {
  final String? prefillPhone;

  const TransferScreen({super.key, this.prefillPhone});

  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _descCtrl = TextEditingController();

  Timer? _lookupDebounce;
  _RecipientLookupState _recipientState = _RecipientLookupState.idle;
  String? _recipientName;

  @override
  void initState() {
    super.initState();
    if (widget.prefillPhone != null && widget.prefillPhone!.trim().isNotEmpty) {
      _phoneCtrl.text = widget.prefillPhone!.trim();
      _scheduleRecipientLookup(_phoneCtrl.text);
    }
  }

  @override
  void dispose() {
    _lookupDebounce?.cancel();
    _phoneCtrl.dispose();
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  double _parseAmount() {
    return double.tryParse(
          _amountCtrl.text.replaceAll(' ', '').replaceAll(',', '.'),
        ) ??
        0;
  }

  double _calculateFee(double amount) {
    if (amount <= 0) return 0;
    return (amount * AppConstants.transferFeePercent / 100).clamp(
      AppConstants.minimumFee,
      double.infinity,
    );
  }

  void _scheduleRecipientLookup(String input) {
    _lookupDebounce?.cancel();
    _lookupDebounce = Timer(
      const Duration(milliseconds: 350),
      () => _lookupRecipient(input),
    );
  }

  Future<void> _lookupRecipient(String rawPhone) async {
    final cleaned = rawPhone.replaceAll(' ', '').trim();
    final myPhone = (ref.read(authProvider).user?.phone ?? '')
        .replaceAll(' ', '')
        .trim();

    if (cleaned.isEmpty || Validators.phone(cleaned) != null) {
      if (!mounted) return;
      setState(() {
        _recipientState = _RecipientLookupState.idle;
        _recipientName = null;
      });
      return;
    }

    if (myPhone.isNotEmpty && cleaned == myPhone) {
      if (!mounted) return;
      setState(() {
        _recipientState = _RecipientLookupState.self;
        _recipientName = null;
      });
      return;
    }

    setState(() {
      _recipientState = _RecipientLookupState.loading;
      _recipientName = null;
    });

    try {
      final result = await SupabaseService.client
          .from('profiles')
          .select('full_name, phone')
          .eq('phone', cleaned)
          .maybeSingle();

      if (!mounted || _phoneCtrl.text.replaceAll(' ', '').trim() != cleaned) {
        return;
      }

      if (result == null) {
        setState(() {
          _recipientState = _RecipientLookupState.notFound;
          _recipientName = null;
        });
        return;
      }

      setState(() {
        _recipientState = _RecipientLookupState.found;
        _recipientName = (result['full_name'] as String?)?.trim();
      });
    } catch (_) {
      if (!mounted || _phoneCtrl.text.replaceAll(' ', '').trim() != cleaned) {
        return;
      }
      setState(() {
        _recipientState = _RecipientLookupState.idle;
        _recipientName = null;
      });
    }
  }

  void _applySuggestedAmount(double amount) {
    _amountCtrl.text = amount.toInt().toString();
    setState(() {});
  }

  List<double> _suggestedAmounts(double balance) {
    const seeds = <double>[2000, 5000, 10000, 25000];
    return seeds.where((amount) => amount <= balance && amount > 0).toList();
  }

  void _next(double balance) {
    if (!_formKey.currentState!.validate()) return;
    if (_recipientState == _RecipientLookupState.self) {
      setState(() {});
      return;
    }

    final amount = _parseAmount();
    final fee = _calculateFee(amount);
    if (amount + fee > balance) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Solde insuffisant pour couvrir le montant et les frais',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final description = _descCtrl.text.trim();

    context.push(
      AppRoutes.transferConfirm,
      extra: {
        'phone': _phoneCtrl.text.trim(),
        'recipientName': _recipientName,
        'amount': amount,
        'fee': fee,
        'description': description.isEmpty ? null : description,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final walletState = ref.watch(walletProvider);
    final balance = walletState.wallet?.availableBalance ?? 0;
    final amount = _parseAmount();
    final fee = _calculateFee(amount);
    final total = amount + fee;
    final suggestedAmounts = _suggestedAmounts(balance);

    return Scaffold(
      appBar: AppBar(title: const Text('Envoyer')),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: AppButton(
            label: 'Continuer',
            icon: Icons.arrow_forward_rounded,
            onPressed: walletState.isLoading || walletState.wallet == null
                ? null
                : () => _next(balance),
          ),
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            children: [
              _TransferHeroCard(
                balance: balance,
                isLoading: walletState.isLoading,
              ),
              const SizedBox(height: 20),
              const _SectionTitle(
                title: '1. Choisir le destinataire',
                subtitle:
                    'Saisissez le numero du compte qui doit recevoir l argent.',
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Numero de telephone',
                hint: '+242 XX XXX XXXX',
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                prefixIcon: const Icon(
                  Icons.phone_outlined,
                  color: AppColors.textHint,
                ),
                validator: Validators.phone,
                onChanged: (value) {
                  setState(() {});
                  _scheduleRecipientLookup(value);
                },
              ),
              const SizedBox(height: 12),
              _RecipientPreviewCard(
                state: _recipientState,
                name: _recipientName,
                phone: _phoneCtrl.text.trim(),
              ),
              const SizedBox(height: 24),
              const _SectionTitle(
                title: '2. Choisir le montant',
                subtitle:
                    'Les frais sont affiches avant confirmation. Pas de surprise.',
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Montant (FCFA)',
                hint: 'Ex: 10000',
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                prefixIcon: const Icon(
                  Icons.wallet_outlined,
                  color: AppColors.textHint,
                ),
                validator: (value) =>
                    Validators.amount(value, min: 100, max: balance),
                onChanged: (_) => setState(() {}),
              ),
              if (suggestedAmounts.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: suggestedAmounts
                      .map(
                        (value) => _AmountChip(
                          label: CurrencyFormatter.formatCompact(value),
                          onTap: () => _applySuggestedAmount(value),
                        ),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: 18),
              _TransferSummaryCard(amount: amount, fee: fee, total: total),
              const SizedBox(height: 24),
              const _SectionTitle(
                title: '3. Ajouter un motif',
                subtitle:
                    'Optionnel, mais utile pour reconnaitre plus tard cette operation.',
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Motif (optionnel)',
                hint: 'Ex: aide famille, remboursement, cadeau',
                controller: _descCtrl,
                prefixIcon: const Icon(
                  Icons.edit_note_rounded,
                  color: AppColors.textHint,
                ),
              ),
              const SizedBox(height: 18),
              const _SafetyNoteCard(),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class _TransferHeroCard extends StatelessWidget {
  final double balance;
  final bool isLoading;

  const _TransferHeroCard({required this.balance, required this.isLoading});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.walletGradientStart, AppColors.walletGradientEnd],
        ),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Transfert simple',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Entrez un numero, choisissez un montant, confirmez avec votre PIN.',
            style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white24),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: Colors.white,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Solde disponible',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isLoading
                            ? 'Chargement...'
                            : CurrencyFormatter.format(balance),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final String subtitle;

  const _SectionTitle({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.textSecondary,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}

class _RecipientPreviewCard extends StatelessWidget {
  final _RecipientLookupState state;
  final String? name;
  final String phone;

  const _RecipientPreviewCard({
    required this.state,
    required this.name,
    required this.phone,
  });

  @override
  Widget build(BuildContext context) {
    switch (state) {
      case _RecipientLookupState.idle:
        return const SizedBox.shrink();
      case _RecipientLookupState.loading:
        return _InfoCard(
          icon: Icons.sync_rounded,
          color: AppColors.primary,
          title: 'Verification du numero',
          message: 'Nous cherchons le destinataire associe a ce numero.',
        );
      case _RecipientLookupState.found:
        return _InfoCard(
          icon: Icons.check_circle_rounded,
          color: AppColors.success,
          title: name?.isNotEmpty == true ? name! : phone,
          message: 'Destinataire reconnu. Verifiez bien avant de continuer.',
        );
      case _RecipientLookupState.self:
        return const _InfoCard(
          icon: Icons.error_outline_rounded,
          color: AppColors.error,
          title: 'Numero invalide pour ce transfert',
          message: 'Vous ne pouvez pas vous envoyer de l argent a vous-meme.',
        );
      case _RecipientLookupState.notFound:
        return _InfoCard(
          icon: Icons.info_outline_rounded,
          color: AppColors.warning,
          title: 'Apercu indisponible',
          message:
              'Aucun profil n a ete retrouve pour ce numero dans l apercu. Verifiez le numero avant de continuer.',
        );
    }
  }
}

class _TransferSummaryCard extends StatelessWidget {
  final double amount;
  final double fee;
  final double total;

  const _TransferSummaryCard({
    required this.amount,
    required this.fee,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final hasAmount = amount > 0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider),
      ),
      child: hasAmount
          ? Column(
              children: [
                _SummaryRow('Montant', CurrencyFormatter.format(amount)),
                const SizedBox(height: 8),
                _SummaryRow(
                  'Frais',
                  CurrencyFormatter.format(fee),
                  valueColor: AppColors.textSecondary,
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1),
                ),
                _SummaryRow(
                  'Total debite',
                  CurrencyFormatter.format(total),
                  bold: true,
                ),
              ],
            )
          : const Row(
              children: [
                Icon(
                  Icons.receipt_long_outlined,
                  color: AppColors.textHint,
                  size: 20,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Le montant, les frais et le total apparaitront ici.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _AmountChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _AmountChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.divider),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _SafetyNoteCard extends StatelessWidget {
  const _SafetyNoteCard();

  @override
  Widget build(BuildContext context) {
    return const _InfoCard(
      icon: Icons.lock_outline_rounded,
      color: AppColors.primary,
      title: 'Confirmation securisee',
      message:
          'Le transfert ne partira qu apres verification de votre PIN a 4 chiffres.',
    );
  }
}

class _InfoCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String message;

  const _InfoCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool bold;

  const _SummaryRow(
    this.label,
    this.value, {
    this.valueColor,
    this.bold = false,
  });

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 13,
      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      color: valueColor ?? AppColors.textPrimary,
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
        Text(value, style: style),
      ],
    );
  }
}

enum _RecipientLookupState { idle, loading, found, self, notFound }
