import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinput/pinput.dart';

import '../../../app/routes.dart';
import '../../../core/services/remittance_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_widgets.dart';
import '../theme/remittance_theme.dart';
import '../widgets/remittance_widgets.dart';

/// Opérateurs mobile money par pays — codes pawaPay confirmés via active-conf.
const _senegalProviders = <_Provider>[
  _Provider('ORANGE_SEN', 'Orange Money'),
  _Provider('FREE_SEN', 'Free Money'),
];
const _congoProviders = <_Provider>[
  _Provider('MTN_MOMO_COG', 'MTN MoMo'),
  _Provider('AIRTEL_COG', 'Airtel Money'),
];

/// Un sens de transfert. Tout ce qui change entre SEN→COG et COG→SEN est ici.
class _Corridor {
  final String sendCountry;        // ISO3, ex 'SEN'
  final String receiveCountry;     // ex 'COG'
  final String sendCurrency;       // ex 'XOF'
  final String receiveCurrency;    // ex 'XAF'
  final String sendDialCode;       // indicatif payeur, ex '221'
  final String receiveDialCode;    // indicatif bénéficiaire, ex '242'
  final String sendFlagLabel;      // ex 'Sénégal 🇸🇳'
  final String receiveFlagLabel;   // ex 'Congo 🇨🇬'
  final List<_Provider> payerProviders;
  final List<_Provider> recipientProviders;
  final String toggleLabel;        // ex 'SN → CG'

  const _Corridor({
    required this.sendCountry,
    required this.receiveCountry,
    required this.sendCurrency,
    required this.receiveCurrency,
    required this.sendDialCode,
    required this.receiveDialCode,
    required this.sendFlagLabel,
    required this.receiveFlagLabel,
    required this.payerProviders,
    required this.recipientProviders,
    required this.toggleLabel,
  });
}

const _corridorSenCog = _Corridor(
  sendCountry: 'SEN',
  receiveCountry: 'COG',
  sendCurrency: 'XOF',
  receiveCurrency: 'XAF',
  sendDialCode: '221',
  receiveDialCode: '242',
  sendFlagLabel: 'Sénégal 🇸🇳',
  receiveFlagLabel: 'Congo 🇨🇬',
  payerProviders: _senegalProviders,
  recipientProviders: _congoProviders,
  toggleLabel: 'SN → CG',
);

const _corridorCogSen = _Corridor(
  sendCountry: 'COG',
  receiveCountry: 'SEN',
  sendCurrency: 'XAF',
  receiveCurrency: 'XOF',
  sendDialCode: '242',
  receiveDialCode: '221',
  sendFlagLabel: 'Congo 🇨🇬',
  receiveFlagLabel: 'Sénégal 🇸🇳',
  payerProviders: _congoProviders,
  recipientProviders: _senegalProviders,
  toggleLabel: 'CG → SN',
);

const _corridors = <_Corridor>[_corridorSenCog, _corridorCogSen];

class RemittanceScreen extends ConsumerStatefulWidget {
  const RemittanceScreen({super.key});

  @override
  ConsumerState<RemittanceScreen> createState() => _RemittanceScreenState();
}

class _RemittanceScreenState extends ConsumerState<RemittanceScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _recipientPhoneCtrl = TextEditingController();
  final _recipientNameCtrl = TextEditingController();
  final _payerPhoneCtrl = TextEditingController();

  _Step _step = _Step.form;
  bool _isLoading = false;
  String? _error;
  _Corridor _corridor = _corridorSenCog;
  late String _payerProvider = _corridor.payerProviders.first.code;
  late String _recipientProvider = _corridor.recipientProviders.first.code;
  String _pin = '';

  // Devis renvoyé par le serveur
  Map<String, dynamic>? _quote;
  Timer? _countdown;
  DateTime? _quoteExpiresAt;

  @override
  void dispose() {
    _countdown?.cancel();
    _amountCtrl.dispose();
    _recipientPhoneCtrl.dispose();
    _recipientNameCtrl.dispose();
    _payerPhoneCtrl.dispose();
    super.dispose();
  }

  double _parseAmount() {
    return double.tryParse(
          _amountCtrl.text.replaceAll(' ', '').replaceAll(',', '.'),
        ) ??
        0;
  }

  /// Valide un numéro selon l'indicatif attendu (3 chiffres) + 9 chiffres = 12.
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

  /// Bascule le sens du transfert et réinitialise les champs dépendants.
  void _switchCorridor(_Corridor c) {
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

  // ─── Étape 1 : demander un devis ───────────────────────────────────────────

  Future<void> _requestQuote() async {
    if (_isLoading || !_formKey.currentState!.validate()) return;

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
      sendAmount: _parseAmount(),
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
        _step = _Step.confirm;
        _pin = '';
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
          _error = 'Le devis a expiré, merci d\'en demander un nouveau';
          _step = _Step.form;
          _quote = null;
        });
        return;
      }
      setState(() {});
    });
  }

  // ─── Étape 2 : confirmer (PIN) + lancer la collecte ────────────────────────

  Future<void> _confirm() async {
    if (_isLoading || _pin.length != 4 || _quote == null) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    final result = await RemittanceService.initiateCollection(
      remittanceId: _quote!['remittance_id'].toString(),
      transactionPin: _pin,
      payerPhone: _payerPhoneCtrl.text.trim(),
      payerProvider: _payerProvider,
    );

    if (!mounted) return;

    if (result['success'] == true) {
      _countdown?.cancel();
      setState(() => _isLoading = false);
      _showCollectingDialog();
      return;
    }

    setState(() {
      _isLoading = false;
      _pin = '';
      _error = result['error'] as String? ?? 'Échec de l\'initiation';
    });
  }

  void _showCollectingDialog() {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.send_rounded, color: AppColors.primary, size: 40),
        title: const Text('Transfert lancé'),
        content: const Text(
          'Validez le paiement sur votre téléphone (mobile money). '
          'Le bénéficiaire sera crédité dès la confirmation. '
          'Vous pouvez suivre l\'état dans votre historique.',
          textAlign: TextAlign.center,
        ),
        actions: [
          AppButton(
            label: 'Compris',
            onPressed: () {
              Navigator.of(ctx).pop();
              context.go(AppRoutes.home);
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RemitColors.background,
      appBar: AppBar(
        title: Text(_step == _Step.form
            ? 'Envoyer de l\'argent'
            : 'Confirmer le transfert'),
        backgroundColor: RemitColors.background,
        foregroundColor: RemitColors.textPrimary,
        elevation: 0,
      ),
      body: Stack(
        children: [
          _step == _Step.form ? _buildForm() : _buildConfirm(),
          if (_isLoading)
            const LoadingOverlay(message: 'Traitement en cours...'),
        ],
      ),
    );
  }

  Widget _buildForm() {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CorridorToggle(
                corridors: _corridors,
                selected: _corridor,
                onChanged: _switchCorridor,
              ),
              const SizedBox(height: 16),
              RemitCorridorPill(
                fromLabel: _corridor.sendFlagLabel,
                toLabel: _corridor.receiveFlagLabel,
              ),
              const SizedBox(height: 24),
              Text(
                'Montant à envoyer',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              AppTextField(
                label: 'Montant (${_corridor.sendCurrency})',
                hint: 'Ex: 1000',
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                prefixIcon: const Icon(Icons.payments_outlined),
                validator: (v) {
                  final amount = double.tryParse(
                      (v ?? '').replaceAll(' ', '').replaceAll(',', '.'));
                  if (amount == null || amount <= 0) return 'Montant invalide';
                  if (amount < 50) return 'Minimum 50 ${_corridor.sendCurrency}';
                  if (amount > 1000) {
                    return 'Maximum 1000 ${_corridor.sendCurrency} (phase de test)';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),
              Text(
                'Bénéficiaire — ${_corridor.receiveFlagLabel}',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              AppTextField(
                label:
                    'Numéro du bénéficiaire (avec ${_corridor.receiveDialCode})',
                hint: 'Ex: ${_corridor.receiveDialCode}066000000',
                controller: _recipientPhoneCtrl,
                keyboardType: TextInputType.phone,
                prefixIcon: const Icon(Icons.phone_outlined),
                validator: (v) => _validatePhone(v, _corridor.receiveDialCode),
              ),
              const SizedBox(height: 4),
              Text(
                'Commencez par ${_corridor.receiveDialCode}, sans + ni espace.',
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              AppTextField(
                label: 'Nom du bénéficiaire',
                hint: 'Prénom Nom',
                controller: _recipientNameCtrl,
                prefixIcon: const Icon(Icons.person_outline),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Nom requis' : null,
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
                    .map((p) => DropdownMenuItem(
                          value: p.code,
                          child: Text(p.label),
                        ))
                    .toList(),
                onChanged: (v) =>
                    setState(() => _recipientProvider = v ?? _recipientProvider),
              ),
              const SizedBox(height: 20),
              Text(
                'Votre paiement — ${_corridor.sendFlagLabel}',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              AppTextField(
                label:
                    'Votre numéro mobile money (avec ${_corridor.sendDialCode})',
                hint: 'Ex: ${_corridor.sendDialCode}770000000',
                controller: _payerPhoneCtrl,
                keyboardType: TextInputType.phone,
                prefixIcon: const Icon(Icons.smartphone_outlined),
                validator: (v) => _validatePhone(v, _corridor.sendDialCode),
              ),
              const SizedBox(height: 4),
              Text(
                'Commencez par ${_corridor.sendDialCode}, sans + ni espace.',
                style: const TextStyle(
                    fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey('pay_${_corridor.sendCountry}'),
                initialValue: _payerProvider,
                decoration: const InputDecoration(
                  labelText: 'Opérateur',
                  border: OutlineInputBorder(),
                ),
                items: _corridor.payerProviders
                    .map((p) => DropdownMenuItem(
                          value: p.code,
                          child: Text(p.label),
                        ))
                    .toList(),
                onChanged: (v) =>
                    setState(() => _payerProvider = v ?? _payerProvider),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                _ErrorCard(_error!),
              ],
              const SizedBox(height: 24),
              RemitButton(
                label: 'Obtenir un devis',
                icon: Icons.arrow_forward_rounded,
                onPressed: _requestQuote,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildConfirm() {
    final q = _quote!;
    final sendCur = (q['send_currency'] as String?) ?? _corridor.sendCurrency;
    final recvCur =
        (q['receive_currency'] as String?) ?? _corridor.receiveCurrency;
    final remaining =
        _quoteExpiresAt?.difference(DateTime.now()).inSeconds ?? 0;

    final pinTheme = PinTheme(
      width: 52,
      height: 56,
      textStyle: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.divider),
              ),
              child: Column(
                children: [
                  _Row('Montant envoyé',
                      '${CurrencyFormatter.format((q['send_amount'] as num).toDouble())} $sendCur'),
                  const SizedBox(height: 10),
                  _Row('Frais',
                      '${CurrencyFormatter.format((q['fee_amount'] as num).toDouble())} $sendCur'),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(height: 1),
                  ),
                  _Row('Total à payer',
                      '${CurrencyFormatter.format((q['total_charged'] as num).toDouble())} $sendCur',
                      bold: true),
                  const SizedBox(height: 10),
                  _Row('Le bénéficiaire reçoit',
                      '${CurrencyFormatter.format((q['receive_amount'] as num).toDouble())} $recvCur',
                      bold: true, highlight: true),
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
                    color: AppColors.textSecondary, fontSize: 13),
              ),
            ),
            const SizedBox(height: 22),
            const Text('Confirmez avec votre PIN',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            Center(
              child: Pinput(
                length: 4,
                obscureText: true,
                defaultPinTheme: pinTheme,
                onChanged: (v) => setState(() {
                  _pin = v;
                  _error = null;
                }),
                onCompleted: (_) {
                  if (!_isLoading && _pin.length == 4) _confirm();
                },
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              _ErrorCard(_error!),
            ],
            const SizedBox(height: 24),
            AppButton(
              label: 'Confirmer le transfert',
              icon: Icons.lock_outline_rounded,
              onPressed: _pin.length == 4 ? _confirm : null,
            ),
            const SizedBox(height: 10),
            AppButton(
              label: 'Modifier',
              isOutlined: true,
              onPressed: () {
                _countdown?.cancel();
                setState(() {
                  _step = _Step.form;
                  _quote = null;
                  _pin = '';
                  _error = null;
                });
              },
            ),
          ],
        ),
      ),
    );
  }
}

enum _Step { form, confirm }

class _Provider {
  final String code;
  final String label;
  const _Provider(this.code, this.label);
}

/// Bascule du sens de transfert (segmented control).
class _CorridorToggle extends StatelessWidget {
  final List<_Corridor> corridors;
  final _Corridor selected;
  final ValueChanged<_Corridor> onChanged;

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

class _Row extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final bool highlight;
  const _Row(this.label, this.value,
      {this.bold = false, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label,
              style: const TextStyle(
                  fontSize: 13, color: AppColors.textSecondary)),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: highlight ? 16 : 14,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
            color: highlight ? AppColors.primary : AppColors.textPrimary,
          ),
        ),
      ],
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
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.24)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message,
                style: const TextStyle(
                    fontSize: 13, color: AppColors.textSecondary)),
          ),
        ],
      ),
    );
  }
}
