import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinput/pinput.dart';

import '../../../app/routes.dart';
import '../../../core/services/biometric_service.dart';
import '../../../core/services/remittance_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../data/corridors.dart';
import '../data/remittance_auth_store.dart';
import '../theme/remittance_theme.dart';
import '../widgets/remittance_widgets.dart';

/// Parcours d'envoi international en 4 étapes :
/// 1) Destinataire  2) Montant (héros)  3) Récapitulatif  4) Confirmation (PIN)
class RemittanceFlowScreen extends ConsumerStatefulWidget {
  const RemittanceFlowScreen({super.key});

  @override
  ConsumerState<RemittanceFlowScreen> createState() =>
      _RemittanceFlowScreenState();
}

class _RemittanceFlowScreenState extends ConsumerState<RemittanceFlowScreen> {
  int _step = 0; // 0..3

  // Saisies
  final _amountCtrl = TextEditingController();
  final _recipientPhoneCtrl = TextEditingController();
  final _recipientNameCtrl = TextEditingController();
  final _payerPhoneCtrl = TextEditingController();

  RemitCorridor _corridor = kCorridors.first;
  late String _payerProvider = _corridor.payerProviders.first.code;
  late String _recipientProvider = _corridor.recipientProviders.first.code;

  bool _isLoading = false;
  String? _error;
  String _pin = '';

  // Biométrie
  BiometricAvailability? _bio;
  bool _bioPinAvailable = false; // un PIN est mémorisé pour la biométrie
  bool _bioAttempted = false; // évite de relancer Face ID en boucle

  Map<String, dynamic>? _quote;
  Timer? _countdown;
  DateTime? _quoteExpiresAt;

  @override
  void initState() {
    super.initState();
    _loadBiometric();
    _loadRecipients();
  }

  List<Map<String, dynamic>> _recipients = [];

  Future<void> _loadRecipients() async {
    final list = await RemittanceService.listRecipients();
    if (!mounted) return;
    setState(() => _recipients = list);
  }

  /// Pré-remplit l'étape 1 depuis un bénéficiaire enregistré.
  void _pickRecipient(Map<String, dynamic> r) {
    final country = (r['country'] as String?) ?? '';
    // Bascule sur le bon corridor si le bénéficiaire est dans l'autre sens.
    final corridor = kCorridors.firstWhere(
      (c) => c.receiveCountry == country,
      orElse: () => _corridor,
    );
    final first = (r['first_name'] as String?) ?? '';
    final last = (r['last_name'] as String?) ?? '';
    final provider = (r['provider'] as String?) ?? '';
    setState(() {
      _corridor = corridor;
      _payerProvider = corridor.payerProviders.first.code;
      _recipientProvider = corridor.recipientProviders
          .any((p) => p.code == provider)
          ? provider
          : corridor.recipientProviders.first.code;
      _recipientNameCtrl.text = [first, last]
          .where((e) => e.trim().isNotEmpty)
          .join(' ');
      _recipientPhoneCtrl.text = (r['phone'] as String?) ?? '';
      _error = null;
    });
  }

  Future<void> _loadBiometric() async {
    final userId = SupabaseService.client.auth.currentUser?.id;
    final bio = await BiometricService.getAvailability();
    final hasPin = userId != null && await RemittanceAuthStore.hasPin(userId);
    final enabled =
        userId != null && await RemittanceAuthStore.isBiometricEnabled(userId);
    if (!mounted) return;
    setState(() {
      _bio = bio;
      _bioPinAvailable = hasPin && enabled;
    });
  }

  @override
  void dispose() {
    _countdown?.cancel();
    _amountCtrl.dispose();
    _recipientPhoneCtrl.dispose();
    _recipientNameCtrl.dispose();
    _payerPhoneCtrl.dispose();
    super.dispose();
  }

  double _parseAmount() =>
      double.tryParse(
          _amountCtrl.text.replaceAll(' ', '').replaceAll(',', '.')) ??
      0;

  // ─── Navigation entre étapes ────────────────────────────────────────────────

  bool _forward = true; // sens d'animation (avancer = glisse vers la gauche)

  void _goTo(int step) => setState(() {
        _forward = step >= _step;
        _step = step;
        _error = null;
      });

  void _back() {
    if (_step == 0) {
      context.pop();
    } else if (_step == 3) {
      // revenir au récap annule le devis en cours
      _countdown?.cancel();
      setState(() {
        _forward = false;
        _step = 1;
        _quote = null;
        _pin = '';
        _error = null;
      });
    } else {
      _goTo(_step - 1);
    }
  }

  void _switchCorridor(RemitCorridor c) {
    if (c.sendCountry == _corridor.sendCountry) return;
    setState(() {
      _corridor = c;
      _payerProvider = c.payerProviders.first.code;
      _recipientProvider = c.recipientProviders.first.code;
      _payerPhoneCtrl.clear();
      _recipientPhoneCtrl.clear();
      _error = null;
    });
  }

  String? _validatePhone(String? v, String dialCode) {
    final cleaned = (v ?? '').replaceAll(RegExp(r'\s+'), '');
    if (cleaned.isEmpty) return 'Numéro requis';
    if (!RegExp(r'^\d+$').hasMatch(cleaned)) {
      return 'Chiffres uniquement, sans + ni espace';
    }
    if (!cleaned.startsWith(dialCode)) {
      return 'Doit commencer par l\'indicatif $dialCode';
    }
    if (cleaned.length != 12) {
      return 'Le numéro doit faire 12 chiffres ($dialCode + 9 chiffres)';
    }
    return null;
  }

  // ─── Étape 1 → 2 : valider destinataire ─────────────────────────────────────

  void _submitRecipient() {
    final phoneErr =
        _validatePhone(_recipientPhoneCtrl.text, _corridor.receiveDialCode);
    if (phoneErr != null) {
      setState(() => _error = phoneErr);
      return;
    }
    if (_recipientNameCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Nom du bénéficiaire requis');
      return;
    }
    _goTo(1);
  }

  // ─── Étape 2 → 3 : valider montant + payeur, puis devis ─────────────────────

  Future<void> _submitAmount() async {
    final amount = _parseAmount();
    final cur = _corridor.sendCurrency;
    if (amount < _corridor.minAmount) {
      setState(() => _error =
          'Minimum ${CurrencyFormatter.format(_corridor.minAmount)} $cur');
      return;
    }
    if (amount > _corridor.maxAmount) {
      setState(() => _error =
          'Maximum ${CurrencyFormatter.format(_corridor.maxAmount)} $cur');
      return;
    }
    final payerErr = _validatePhone(_payerPhoneCtrl.text, _corridor.sendDialCode);
    if (payerErr != null) {
      setState(() => _error = payerErr);
      return;
    }

    final senderId = SupabaseService.client.auth.currentUser?.id;
    if (senderId == null) {
      setState(() => _error = 'Session expirée');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    final names = _recipientNameCtrl.text.trim().split(RegExp(r'\s+'));
    final result = await RemittanceService.createQuote(
      senderId: senderId,
      sendAmount: amount,
      recipientPhone: _recipientPhoneCtrl.text.trim(),
      recipientProvider: _recipientProvider,
      recipientFirstName: names.isNotEmpty ? names.first : null,
      recipientLastName: names.length > 1 ? names.sublist(1).join(' ') : null,
      sendCountry: _corridor.sendCountry,
      receiveCountry: _corridor.receiveCountry,
    );

    if (!mounted) return;

    if (result['success'] == true) {
      final expiresRaw = result['quote_expires_at'] as String?;
      setState(() {
        _isLoading = false;
        _quote = result;
        _quoteExpiresAt =
            expiresRaw != null ? DateTime.tryParse(expiresRaw)?.toLocal() : null;
        _forward = true;
        _step = 2;
      });
      _startCountdown();
      return;
    }

    setState(() {
      _isLoading = false;
      _error = result['error'] as String? ?? 'Impossible de créer le devis';
    });
  }

  void _startCountdown() {
    _countdown?.cancel();
    _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_quoteExpiresAt != null &&
          _quoteExpiresAt!.isBefore(DateTime.now())) {
        _countdown?.cancel();
        setState(() {
          _error = 'Le devis a expiré, recommencez.';
          _forward = false;
          _step = 1;
          _quote = null;
        });
        return;
      }
      setState(() {});
    });
  }

  // ─── Étape 4 : confirmer (PIN) + collecte ───────────────────────────────────

  /// Tente une confirmation par biométrie : Face ID → PIN mémorisé → envoi.
  Future<void> _confirmWithBiometric() async {
    final userId = SupabaseService.client.auth.currentUser?.id;
    if (userId == null) return;
    setState(() => _bioAttempted = true);

    final label = _bio?.displayLabel ?? 'Biométrie';
    final ok = await BiometricService.authenticate(
      reason: 'Confirmez votre transfert avec $label',
    );
    if (!ok || !mounted) return;

    final pin = await RemittanceAuthStore.getPin(userId);
    if (pin == null || pin.length != 4) {
      setState(() => _bioPinAvailable = false);
      return;
    }
    await _confirm(pin);
  }

  /// Confirme l'envoi avec un PIN (saisi ou déverrouillé par biométrie).
  Future<void> _confirm(String pin) async {
    if (_isLoading || pin.length != 4 || _quote == null) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    final result = await RemittanceService.initiateCollection(
      remittanceId: _quote!['remittance_id'].toString(),
      transactionPin: pin,
      payerPhone: _payerPhoneCtrl.text.trim(),
      payerProvider: _payerProvider,
    );

    if (!mounted) return;

    if (result['success'] == true) {
      _countdown?.cancel();
      // Enregistre le bénéficiaire dans le carnet (confort, non bloquant).
      final names = _recipientNameCtrl.text.trim().split(RegExp(r'\s+'));
      await RemittanceService.saveRecipient(
        firstName: names.isNotEmpty ? names.first : '',
        lastName: names.length > 1 ? names.sublist(1).join(' ') : null,
        phone: _recipientPhoneCtrl.text.trim(),
        provider: _recipientProvider,
        country: _corridor.receiveCountry,
      );
      // Propose d'activer la biométrie si dispo et pas encore mémorisée.
      await _maybeOfferBiometric(pin);
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSuccessDialog();
      return;
    }

    setState(() {
      _isLoading = false;
      _pin = '';
      _error = result['error'] as String? ?? 'Échec de l\'initiation';
    });
  }

  /// Après un envoi réussi par PIN, propose de mémoriser pour la biométrie.
  Future<void> _maybeOfferBiometric(String pin) async {
    final userId = SupabaseService.client.auth.currentUser?.id;
    if (userId == null) return;
    final bio = _bio;
    if (bio == null || !bio.isAvailable) return;
    if (await RemittanceAuthStore.isBiometricEnabled(userId)) return;

    if (!mounted) return;
    final accept = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.fingerprint_rounded,
            color: RemitColors.accent, size: 40),
        title: Text('Activer ${bio.displayLabel} ?'),
        content: Text(
          'Confirmez vos prochains envois plus vite avec ${bio.displayLabel}, '
          'sans saisir votre PIN.',
          textAlign: TextAlign.center,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Plus tard'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Activer'),
          ),
        ],
      ),
    );
    if (accept == true) {
      await RemittanceAuthStore.savePin(userId: userId, pin: pin);
      await RemittanceAuthStore.setBiometricEnabled(
          userId: userId, enabled: true);
    }
  }

  void _showSuccessDialog() {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const _AnimatedSuccessCheck(),
        title: const Text('Transfert lancé'),
        content: const Text(
          'Validez le paiement sur votre téléphone (mobile money). '
          'Le bénéficiaire sera crédité dès la confirmation.',
          textAlign: TextAlign.center,
        ),
        actions: [
          RemitButton(
            label: 'Terminé',
            onPressed: () {
              Navigator.of(ctx).pop();
              context.go(AppRoutes.remittanceHome);
            },
          ),
        ],
      ),
    );
  }

  // ─── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    const titles = [
      'À qui envoyez-vous ?',
      'Quel montant ?',
      'Vérifiez votre envoi',
      'Confirmez',
    ];
    return Scaffold(
      backgroundColor: RemitColors.background,
      appBar: AppBar(
        backgroundColor: RemitColors.background,
        foregroundColor: RemitColors.textPrimary,
        elevation: 0,
        leading: IconButton(
          onPressed: _back,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(titles[_step]),
      ),
      body: Stack(
        children: [
          Column(
            children: [
              _StepIndicator(current: _step, total: 4),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (currentChild, previousChildren) => Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      ...previousChildren,
                      if (currentChild != null) currentChild,
                    ],
                  ),
                  transitionBuilder: (child, animation) {
                    final beginX = _forward ? 0.18 : -0.18;
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: Offset(beginX, 0),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    );
                  },
                  child: SingleChildScrollView(
                    key: ValueKey(_step),
                    padding: const EdgeInsets.all(20),
                    child: switch (_step) {
                      0 => _buildRecipient(),
                      1 => _buildAmount(),
                      2 => _buildReview(),
                      _ => _buildConfirm(),
                    },
                  ),
                ),
              ),
            ],
          ),
          if (_isLoading)
            const LoadingOverlay(message: 'Traitement en cours...'),
        ],
      ),
    );
  }

  // Étape 1 — Destinataire
  Widget _buildRecipient() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _CorridorToggle(
          corridors: kCorridors,
          selected: _corridor,
          onChanged: _switchCorridor,
        ),
        const SizedBox(height: 16),
        RemitCorridorPill(
          fromLabel: _corridor.sendFlagLabel,
          toLabel: _corridor.receiveFlagLabel,
        ),
        // Bénéficiaires enregistrés (sélection rapide)
        if (_recipients.isNotEmpty) ...[
          const SizedBox(height: 20),
          const Text('Bénéficiaires récents',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: RemitColors.textSecondary)),
          const SizedBox(height: 10),
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _recipients.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, i) =>
                  _RecipientChip(data: _recipients[i], onTap: _pickRecipient),
            ),
          ),
        ],
        const SizedBox(height: 24),
        AppTextField(
          label: 'Nom du bénéficiaire',
          hint: 'Prénom Nom',
          controller: _recipientNameCtrl,
          prefixIcon: const Icon(Icons.person_outline),
        ),
        const SizedBox(height: 12),
        AppTextField(
          label: 'Numéro (avec ${_corridor.receiveDialCode})',
          hint: 'Ex: ${_corridor.receiveDialCode}066000000',
          controller: _recipientPhoneCtrl,
          keyboardType: TextInputType.phone,
          prefixIcon: const Icon(Icons.phone_outlined),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey('rec_${_corridor.receiveCountry}'),
          initialValue: _recipientProvider,
          decoration: const InputDecoration(
            labelText: 'Opérateur du bénéficiaire',
            border: OutlineInputBorder(),
          ),
          items: _corridor.recipientProviders
              .map((p) =>
                  DropdownMenuItem(value: p.code, child: Text(p.label)))
              .toList(),
          onChanged: (v) =>
              setState(() => _recipientProvider = v ?? _recipientProvider),
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          _ErrorCard(_error!),
        ],
        const SizedBox(height: 28),
        RemitButton(
          label: 'Continuer',
          icon: Icons.arrow_forward_rounded,
          onPressed: _submitRecipient,
        ),
      ],
    );
  }

  // Étape 2 — Montant héros
  Widget _buildAmount() {
    final amount = _parseAmount();
    final estFee = amount > 0 ? _corridor.estimatedFee(amount) : 0.0;
    final estReceive = amount > 0 ? _corridor.estimatedReceive(amount) : 0.0;
    final estTotal = amount + estFee;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RemitAmountField(
          label: 'TU ENVOIES',
          currency: _corridor.sendCurrency,
          controller: _amountCtrl,
          onChanged: (_) => setState(() {}),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 6),
          child: Center(
            child: Icon(Icons.swap_vert_rounded, color: RemitColors.accent),
          ),
        ),
        RemitAmountField(
          label: 'LE BÉNÉFICIAIRE REÇOIT (estimation)',
          currency: _corridor.receiveCurrency,
          readOnly: true,
          readOnlyValue:
              amount > 0 ? CurrencyFormatter.format(estReceive) : '0',
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: RemitColors.accentSoft,
            borderRadius: RemitStyle.br,
          ),
          child: Column(
            children: [
              RemitInfoLine(
                'Frais estimés',
                '${CurrencyFormatter.format(estFee)} ${_corridor.sendCurrency}',
              ),
              RemitInfoLine(
                'Total à payer',
                '${CurrencyFormatter.format(estTotal)} ${_corridor.sendCurrency}',
                strong: true,
              ),
              const SizedBox(height: 6),
              const Text(
                'Estimation — le montant exact sera confirmé à l\'étape suivante.',
                style:
                    TextStyle(fontSize: 11.5, color: RemitColors.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        AppTextField(
          label: 'Votre numéro mobile money (avec ${_corridor.sendDialCode})',
          hint: 'Ex: ${_corridor.sendDialCode}770000000',
          controller: _payerPhoneCtrl,
          keyboardType: TextInputType.phone,
          prefixIcon: const Icon(Icons.smartphone_outlined),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey('pay_${_corridor.sendCountry}'),
          initialValue: _payerProvider,
          decoration: const InputDecoration(
            labelText: 'Votre opérateur',
            border: OutlineInputBorder(),
          ),
          items: _corridor.payerProviders
              .map((p) =>
                  DropdownMenuItem(value: p.code, child: Text(p.label)))
              .toList(),
          onChanged: (v) =>
              setState(() => _payerProvider = v ?? _payerProvider),
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          _ErrorCard(_error!),
        ],
        const SizedBox(height: 28),
        RemitButton(
          label: 'Obtenir le devis',
          icon: Icons.arrow_forward_rounded,
          onPressed: _submitAmount,
        ),
      ],
    );
  }

  // Étape 3 — Récapitulatif
  Widget _buildReview() {
    final q = _quote!;
    final sendCur = (q['send_currency'] as String?) ?? _corridor.sendCurrency;
    final recvCur =
        (q['receive_currency'] as String?) ?? _corridor.receiveCurrency;
    final remaining =
        _quoteExpiresAt?.difference(DateTime.now()).inSeconds ?? 0;
    final name = _recipientNameCtrl.text.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: RemitColors.surface,
            borderRadius: RemitStyle.brLg,
            border: Border.all(color: RemitColors.border),
            boxShadow: RemitStyle.softShadow,
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: RemitColors.accent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.person_rounded,
                        color: RemitColors.accent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: RemitColors.textPrimary)),
                        Text(_recipientPhoneCtrl.text.trim(),
                            style: const TextStyle(
                                fontSize: 13,
                                color: RemitColors.textSecondary)),
                      ],
                    ),
                  ),
                  Text(_corridor.receiveFlagLabel,
                      style: const TextStyle(fontSize: 13)),
                ],
              ),
              const Divider(height: 28),
              RemitInfoLine('Montant envoyé',
                  '${CurrencyFormatter.format((q['send_amount'] as num).toDouble())} $sendCur'),
              RemitInfoLine('Frais',
                  '${CurrencyFormatter.format((q['fee_amount'] as num).toDouble())} $sendCur'),
              RemitInfoLine('Taux',
                  '1 $sendCur = ${(q['fx_rate'] as num).toDouble().toStringAsFixed(2)} $recvCur'),
              const Divider(height: 24),
              RemitInfoLine('Total à payer',
                  '${CurrencyFormatter.format((q['total_charged'] as num).toDouble())} $sendCur',
                  strong: true),
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: RemitColors.accentSoft,
                  borderRadius: RemitStyle.br,
                ),
                child: Column(
                  children: [
                    const Text('LE BÉNÉFICIAIRE REÇOIT',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: RemitColors.textSecondary,
                            letterSpacing: 0.5)),
                    const SizedBox(height: 4),
                    Text(
                      '${CurrencyFormatter.format((q['receive_amount'] as num).toDouble())} $recvCur',
                      style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: RemitColors.accent),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: Text(
            remaining > 0
                ? 'Devis valable encore ${remaining}s'
                : 'Devis expiré',
            style: const TextStyle(
                fontSize: 13, color: RemitColors.textSecondary),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          _ErrorCard(_error!),
        ],
        const SizedBox(height: 24),
        RemitButton(
          label: 'Confirmer et payer',
          icon: Icons.lock_outline_rounded,
          onPressed: () => _goTo(3),
        ),
      ],
    );
  }

  // Étape 4 — Confirmation : biométrie en priorité, PIN en repli.
  Widget _buildConfirm() {
    final bioReady = (_bio?.isAvailable ?? false) && _bioPinAvailable;

    // Si biométrie dispo + PIN mémorisé, on déclenche Face ID automatiquement
    // une fois (sans boucler), avec repli PIN sous la main.
    if (bioReady && !_bioAttempted && !_isLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_bioAttempted) _confirmWithBiometric();
      });
    }

    final pinTheme = PinTheme(
      width: 56,
      height: 60,
      textStyle: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w700,
          color: RemitColors.textPrimary),
      decoration: BoxDecoration(
        color: RemitColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: RemitColors.border),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: 16),
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: RemitColors.accent.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(bioReady ? Icons.fingerprint_rounded : Icons.lock_rounded,
              color: RemitColors.accent, size: 34),
        ),
        const SizedBox(height: 18),
        Text(bioReady ? 'Confirmez votre transfert' : 'Entrez votre code PIN',
            style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: RemitColors.textPrimary)),
        const SizedBox(height: 6),
        Text(
            bioReady
                ? 'Utilisez ${_bio?.displayLabel ?? 'la biométrie'} ou votre PIN'
                : 'Pour confirmer votre transfert',
            style: const TextStyle(
                fontSize: 13, color: RemitColors.textSecondary)),
        const SizedBox(height: 28),

        // Bouton biométrie si dispo
        if (bioReady) ...[
          RemitButton(
            label: 'Confirmer avec ${_bio?.displayLabel ?? 'la biométrie'}',
            icon: Icons.fingerprint_rounded,
            onPressed: _confirmWithBiometric,
          ),
          const SizedBox(height: 16),
          const Row(
            children: [
              Expanded(child: Divider(color: RemitColors.border)),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text('ou', style: TextStyle(color: RemitColors.textSecondary)),
              ),
              Expanded(child: Divider(color: RemitColors.border)),
            ],
          ),
          const SizedBox(height: 16),
        ],

        Pinput(
          length: 4,
          obscureText: true,
          defaultPinTheme: pinTheme,
          focusedPinTheme: pinTheme.copyDecorationWith(
            border: Border.all(color: RemitColors.accent, width: 2),
          ),
          onChanged: (v) => setState(() {
            _pin = v;
            _error = null;
          }),
          onCompleted: (v) {
            if (!_isLoading && v.length == 4) _confirm(v);
          },
        ),
        if (_error != null) ...[
          const SizedBox(height: 20),
          _ErrorCard(_error!),
        ],
        const SizedBox(height: 28),
        RemitButton(
          label: 'Confirmer le transfert',
          onPressed: _pin.length == 4 ? () => _confirm(_pin) : null,
        ),
      ],
    );
  }
}

// ─── Widgets internes ─────────────────────────────────────────────────────────

/// Pastille d'un bénéficiaire enregistré (sélection rapide à l'étape 1).
class _RecipientChip extends StatelessWidget {
  final Map<String, dynamic> data;
  final ValueChanged<Map<String, dynamic>> onTap;
  const _RecipientChip({required this.data, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final first = (data['first_name'] as String?) ?? '';
    final last = (data['last_name'] as String?) ?? '';
    final name = [first, last].where((e) => e.trim().isNotEmpty).join(' ');
    final initials = (first.isNotEmpty ? first[0] : '?').toUpperCase();
    final country = (data['country'] as String?) ?? '';
    final flag = country == 'COG' ? '🇨🇬' : (country == 'SEN' ? '🇸🇳' : '');

    return GestureDetector(
      onTap: () => onTap(data),
      child: SizedBox(
        width: 76,
        child: Column(
          children: [
            Stack(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: RemitColors.accent.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(initials,
                      style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: RemitColors.accent)),
                ),
                if (flag.isNotEmpty)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Text(flag, style: const TextStyle(fontSize: 16)),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              name.isEmpty ? 'Bénéficiaire' : name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 12, color: RemitColors.textPrimary),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pastille de succès animée (apparition avec rebond + check).
class _AnimatedSuccessCheck extends StatelessWidget {
  const _AnimatedSuccessCheck();

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 500),
      curve: Curves.elasticOut,
      builder: (context, t, _) {
        return Transform.scale(
          scale: t.clamp(0.0, 1.2),
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: RemitColors.success.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check_rounded,
                color: RemitColors.success, size: 36),
          ),
        );
      },
    );
  }
}

class _StepIndicator extends StatelessWidget {
  final int current;
  final int total;
  const _StepIndicator({required this.current, required this.total});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Row(
        children: List.generate(total, (i) {
          final active = i <= current;
          return Expanded(
            child: Container(
              height: 4,
              margin: EdgeInsets.only(right: i == total - 1 ? 0 : 6),
              decoration: BoxDecoration(
                color: active ? RemitColors.accent : RemitColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _CorridorToggle extends StatelessWidget {
  final List<RemitCorridor> corridors;
  final RemitCorridor selected;
  final ValueChanged<RemitCorridor> onChanged;
  const _CorridorToggle({
    required this.corridors,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: RemitColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: RemitColors.border),
      ),
      child: Row(
        children: corridors.map((c) {
          final active = c.sendCountry == selected.sendCountry;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(c),
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: active ? RemitColors.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  c.toggleLabel,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: active ? Colors.white : RemitColors.textSecondary,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final String message;
  const _ErrorCard(this.message);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: RemitColors.error.withValues(alpha: 0.08),
        borderRadius: RemitStyle.br,
        border: Border.all(color: RemitColors.error.withValues(alpha: 0.24)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: RemitColors.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message,
                style: const TextStyle(
                    fontSize: 13, color: RemitColors.textSecondary)),
          ),
        ],
      ),
    );
  }
}
