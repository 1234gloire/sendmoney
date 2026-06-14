import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pinput/pinput.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../app/routes.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/services/transaction_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/security_utils.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../../wallet/providers/wallet_provider.dart';

class CashOutScreen extends ConsumerStatefulWidget {
  const CashOutScreen({super.key});

  @override
  ConsumerState<CashOutScreen> createState() => _CashOutScreenState();
}

class _CashOutScreenState extends ConsumerState<CashOutScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _agentPhoneCtrl = TextEditingController();

  _CashOutMode _mode = _CashOutMode.qr;
  bool _isProcessing = false;
  bool _pinStep = false;
  String _loadingMessage = 'Retrait en cours...';
  String _pin = '';
  String _qrConfirmationPin = '';
  String? _error;
  String? _idempotencyKey;
  String? _reference;
  String? _cashOutRequestId;
  String? _cashOutRequestStatus;
  String? _withdrawalQrData;
  String? _withdrawalCode;
  String? _preparedAgentName;
  String? _preparedAgentPhone;
  DateTime? _expiresAt;
  double? _preparedAmount;
  double? _preparedFee;
  double? _preparedTotal;
  int _secondsRemaining = 0;
  Timer? _qrTimer;
  Timer? _requestStatusTimer;
  bool _hasShownQrSuccess = false;

  @override
  void initState() {
    super.initState();
    _generateWithdrawalQr();
  }

  @override
  void dispose() {
    _qrTimer?.cancel();
    _requestStatusTimer?.cancel();
    _amountCtrl.dispose();
    _agentPhoneCtrl.dispose();
    super.dispose();
  }

  void _generateWithdrawalQr() {
    _createWithdrawalQrRequest();
  }

  Future<void> _createWithdrawalQrRequest() async {
    final user = ref.read(authProvider).user;
    final userId = SupabaseService.client.auth.currentUser?.id ?? user?.id;

    if (userId == null) return;

    final expiresAt = DateTime.now().add(const Duration(minutes: 5));
    final requestId = SecurityUtils.generateIdempotencyKey(
      scope: 'cash-out-request',
    );
    final code = SecurityUtils.generateNumericCode();
    final qrData = SecurityUtils.buildCashOutQrPayload(
      userId: userId,
      phone: user?.phone ?? '',
      requestId: requestId,
      code: code,
      expiresAt: expiresAt,
    );

    _requestStatusTimer?.cancel();
    _qrTimer?.cancel();
    setState(() {
      _isProcessing = true;
      _loadingMessage = 'Preparation du QR...';
      _cashOutRequestId = requestId;
      _cashOutRequestStatus = 'pending';
      _withdrawalQrData = qrData;
      _withdrawalCode = code;
      _expiresAt = expiresAt;
      _secondsRemaining = expiresAt.difference(DateTime.now()).inSeconds;
      _preparedAmount = null;
      _preparedFee = null;
      _preparedTotal = null;
      _preparedAgentName = null;
      _preparedAgentPhone = null;
      _qrConfirmationPin = '';
      _hasShownQrSuccess = false;
      _error = null;
    });

    _startQrTimer();

    final result = await TransactionService.createCashOutRequest(
      customerUserId: userId,
      requestId: requestId,
      code: code,
      qrPayload: qrData,
      expiresAt: expiresAt,
    );

    if (!mounted) return;

    if (result['success'] == true) {
      setState(() {
        _isProcessing = false;
        _cashOutRequestId = result['request_id'] as String? ?? requestId;
        _cashOutRequestStatus = result['status'] as String? ?? 'pending';
        _error = null;
      });
      _startRequestStatusPolling();
      return;
    }

    _qrTimer?.cancel();
    setState(() {
      _isProcessing = false;
      _cashOutRequestId = null;
      _cashOutRequestStatus = null;
      _withdrawalQrData = null;
      _withdrawalCode = null;
      _expiresAt = null;
      _secondsRemaining = 0;
      _error =
          result['error'] as String? ??
          'Impossible de preparer la demande de retrait';
    });
  }

  void _startQrTimer() {
    _qrTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _expiresAt == null) {
        timer.cancel();
        return;
      }

      final remaining = _expiresAt!.difference(DateTime.now()).inSeconds;
      if (remaining <= 0) {
        timer.cancel();
        if (!mounted) return;
        setState(() {
          _secondsRemaining = 0;
        });
        return;
      }

      setState(() {
        _secondsRemaining = remaining;
      });
    });
  }

  void _startRequestStatusPolling() {
    _requestStatusTimer?.cancel();
    _requestStatusTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _pollCashOutRequestStatus(),
    );
    _pollCashOutRequestStatus();
  }

  Future<void> _pollCashOutRequestStatus() async {
    final requestId = _cashOutRequestId;
    if (requestId == null) return;

    final result = await TransactionService.getCashOutRequestStatus(
      requestId: requestId,
    );

    if (!mounted || requestId != _cashOutRequestId) return;
    if (result['success'] != true) return;

    final status = result['status'] as String? ?? _cashOutRequestStatus;
    final expiresAtRaw = result['expires_at'] as String?;
    final serverExpiresAt = expiresAtRaw != null
        ? DateTime.tryParse(expiresAtRaw)?.toLocal()
        : null;

    if (serverExpiresAt != null) {
      setState(() {
        _expiresAt = serverExpiresAt;
        _secondsRemaining = serverExpiresAt
            .difference(DateTime.now())
            .inSeconds
            .clamp(0, 999999)
            .toInt();
      });
    }

    switch (status) {
      case 'awaiting_customer_confirmation':
        setState(() {
          _mode = _CashOutMode.qr;
          _cashOutRequestStatus = status;
          _preparedAmount = (result['amount'] as num?)?.toDouble() ?? 0;
          _preparedFee = (result['fee'] as num?)?.toDouble() ?? 0;
          _preparedTotal =
              (result['total_debit'] as num?)?.toDouble() ??
              ((_preparedAmount ?? 0) + (_preparedFee ?? 0));
          _preparedAgentName = result['agent_name'] as String?;
          _preparedAgentPhone = result['agent_phone'] as String?;
          _error = null;
        });
        return;
      case 'completed':
        _handleQrCompletion(result);
        return;
      case 'expired':
      case 'cancelled':
        _requestStatusTimer?.cancel();
        setState(() {
          _cashOutRequestStatus = status;
          _preparedAmount = null;
          _preparedFee = null;
          _preparedTotal = null;
          _preparedAgentName = null;
          _preparedAgentPhone = null;
          _qrConfirmationPin = '';
          _error = status == 'expired'
              ? 'La demande de retrait a expire'
              : 'La demande de retrait a ete annulee';
        });
        return;
      default:
        setState(() {
          _cashOutRequestStatus = status;
        });
    }
  }

  Future<void> _confirmQrRequest() async {
    if (_isProcessing ||
        _qrConfirmationPin.length < 4 ||
        _cashOutRequestId == null) {
      return;
    }

    final customerId = SupabaseService.client.auth.currentUser?.id;
    if (customerId == null) {
      setState(() => _error = 'Session expiree');
      return;
    }

    setState(() {
      _isProcessing = true;
      _loadingMessage = 'Confirmation du retrait...';
      _error = null;
    });

    final result = await TransactionService.confirmCashOutRequest(
      customerUserId: customerId,
      requestId: _cashOutRequestId!,
      transactionPin: _qrConfirmationPin,
    );

    if (!mounted) return;

    if (result['success'] == true) {
      _handleQrCompletion(result);
      return;
    }

    setState(() {
      _isProcessing = false;
      _error = result['error'] as String? ?? 'Erreur lors de la confirmation';
    });
  }

  void _handleQrCompletion(Map<String, dynamic> result) {
    if (_hasShownQrSuccess || !mounted) return;

    _hasShownQrSuccess = true;
    _requestStatusTimer?.cancel();
    _reference = result['reference'] as String?;

    final amount =
        (result['amount'] as num?)?.toDouble() ?? (_preparedAmount ?? 0);
    final fee = (result['fee'] as num?)?.toDouble() ?? (_preparedFee ?? 0);
    final total =
        (result['total_debit'] as num?)?.toDouble() ??
        (_preparedTotal ?? amount + fee);
    final agentLabel =
        ((result['agent_phone'] as String?)?.trim().isNotEmpty == true)
        ? (result['agent_phone'] as String).trim()
        : ((_preparedAgentPhone?.trim().isNotEmpty == true)
              ? _preparedAgentPhone!.trim()
              : (_preparedAgentName ?? 'Agent'));

    setState(() {
      _isProcessing = false;
      _cashOutRequestStatus = 'completed';
      _preparedAmount = amount;
      _preparedFee = fee;
      _preparedTotal = total;
      _qrConfirmationPin = '';
      _error = null;
    });

    _showQrSuccess(
      amount: amount,
      fee: fee,
      total: total,
      agentLabel: agentLabel,
    );
  }

  double _parseAmount() {
    return double.tryParse(
          _amountCtrl.text.replaceAll(' ', '').replaceAll(',', '.'),
        ) ??
        0;
  }

  double _calculateFee(double amount) {
    if (amount <= 0) return 0;
    return (amount * AppConstants.withdrawalFeePercent / 100).clamp(
      AppConstants.minimumFee,
      double.infinity,
    );
  }

  void _goToPin() {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _pinStep = true;
      _error = null;
      _idempotencyKey = SecurityUtils.generateIdempotencyKey(scope: 'cash-out');
    });
  }

  Future<void> _confirm() async {
    if (_isProcessing || _pin.length < 4) return;

    setState(() {
      _isProcessing = true;
      _loadingMessage = 'Retrait manuel en cours...';
      _error = null;
    });

    try {
      final customerId = SupabaseService.client.auth.currentUser?.id;
      if (customerId == null) {
        setState(() {
          _isProcessing = false;
          _error = 'Session expiree';
        });
        return;
      }

      final result = await TransactionService.cashOut(
        customerUserId: customerId,
        agentPhone: _agentPhoneCtrl.text.trim(),
        amount: _parseAmount(),
        transactionPin: _pin,
        idempotencyKey:
            _idempotencyKey ??
            SecurityUtils.generateIdempotencyKey(scope: 'cash-out'),
      );

      if (!mounted) return;

      if (result['success'] == true) {
        _reference = result['reference'] as String?;
        setState(() => _isProcessing = false);
        _showManualSuccess();
        return;
      }

      setState(() {
        _isProcessing = false;
        _error = result['error'] as String? ?? 'Erreur lors du retrait';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _error = 'Erreur lors du retrait';
      });
    }
  }

  void _showManualSuccess() {
    final amount = _parseAmount();
    final fee = _calculateFee(amount);
    final completedAt = DateTime.now();

    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ManualCashOutSuccessSheet(
        amount: amount,
        fee: fee,
        total: amount + fee,
        agentPhone: _agentPhoneCtrl.text.trim(),
        reference: _reference,
        completedAt: completedAt,
        onDone: () {
          Navigator.of(context).pop();
          ref.read(walletProvider.notifier).loadWallet();
          context.go(AppRoutes.home);
        },
        onHistory: () {
          Navigator.of(context).pop();
          ref.read(walletProvider.notifier).loadWallet();
          context.go(AppRoutes.history);
        },
      ),
    );
  }

  void _showQrSuccess({
    required double amount,
    required double fee,
    required double total,
    required String agentLabel,
  }) {
    final completedAt = DateTime.now();

    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ManualCashOutSuccessSheet(
        amount: amount,
        fee: fee,
        total: total,
        agentPhone: agentLabel,
        reference: _reference,
        completedAt: completedAt,
        onDone: () {
          Navigator.of(context).pop();
          ref.read(walletProvider.notifier).loadWallet();
          context.go(AppRoutes.home);
        },
        onHistory: () {
          Navigator.of(context).pop();
          ref.read(walletProvider.notifier).loadWallet();
          context.go(AppRoutes.history);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final walletState = ref.watch(walletProvider);
    final balance = walletState.wallet?.availableBalance ?? 0;
    final amount = _parseAmount();
    final fee = _calculateFee(amount);
    final total = amount + fee;
    final user = ref.watch(authProvider).user;
    final isQrAwaitingConfirmation =
        _mode == _CashOutMode.qr &&
        _cashOutRequestStatus == 'awaiting_customer_confirmation' &&
        _preparedAmount != null &&
        _preparedFee != null &&
        _preparedTotal != null;

    final pinTheme = PinTheme(
      width: 56,
      height: 60,
      textStyle: const TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Retirer')),
      body: Stack(
        children: [
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              children: [
                _CashOutHeroCard(
                  balance: balance,
                  isLoading: walletState.isLoading,
                ),
                const SizedBox(height: 20),
                _ModeSwitch(
                  mode: _mode,
                  onChanged: (mode) => setState(() {
                    if (_cashOutRequestStatus ==
                            'awaiting_customer_confirmation' &&
                        mode == _CashOutMode.manual) {
                      return;
                    }
                    _mode = mode;
                    _error = null;
                  }),
                ),
                const SizedBox(height: 20),
                if (_mode == _CashOutMode.qr) ...[
                  if (isQrAwaitingConfirmation) ...[
                    _QrCashOutConfirmationStep(
                      amount: _preparedAmount!,
                      fee: _preparedFee!,
                      total: _preparedTotal!,
                      agentLabel: _preparedAgentPhone?.trim().isNotEmpty == true
                          ? _preparedAgentPhone!.trim()
                          : (_preparedAgentName ?? 'Agent'),
                      secondsRemaining: _secondsRemaining,
                      pinTheme: pinTheme,
                      pin: _qrConfirmationPin,
                      error: _error,
                      isProcessing: _isProcessing,
                      onPinChanged: (value) => setState(() {
                        _qrConfirmationPin = value;
                        _error = null;
                      }),
                      onConfirm:
                          _qrConfirmationPin.length == 4 && !_isProcessing
                          ? _confirmQrRequest
                          : null,
                    ),
                  ] else ...[
                    _WithdrawalQrIntro(userPhone: user?.phone),
                    const SizedBox(height: 14),
                    _WithdrawalQrCard(
                      qrData: _withdrawalQrData,
                      code: _withdrawalCode,
                      secondsRemaining: _secondsRemaining,
                      onRegenerate: _generateWithdrawalQr,
                    ),
                    const SizedBox(height: 14),
                    const _InfoCard(
                      icon: Icons.lock_outline_rounded,
                      color: AppColors.withdrawColor,
                      title: 'Logique client de retrait',
                      message:
                          'L agent scanne votre QR temporaire puis saisit le montant. Le client confirme ensuite avec son PIN sur son propre telephone.',
                    ),
                    const SizedBox(height: 14),
                    AppButton(
                      label: 'Generer un nouveau QR',
                      onPressed: _generateWithdrawalQr,
                      color: AppColors.withdrawColor,
                      icon: Icons.qr_code_2_rounded,
                    ),
                    const SizedBox(height: 12),
                    AppButton(
                      label: 'Utiliser le mode manuel',
                      onPressed: () =>
                          setState(() => _mode = _CashOutMode.manual),
                      isOutlined: true,
                    ),
                  ],
                ] else ...[
                  if (!_pinStep)
                    _ManualCashOutForm(
                      formKey: _formKey,
                      balance: balance,
                      amountCtrl: _amountCtrl,
                      agentPhoneCtrl: _agentPhoneCtrl,
                      amount: amount,
                      fee: fee,
                      total: total,
                      onAmountChanged: (_) => setState(() {}),
                      onContinue: _goToPin,
                    )
                  else
                    _ManualCashOutPinStep(
                      amount: amount,
                      fee: fee,
                      total: total,
                      agentPhone: _agentPhoneCtrl.text.trim(),
                      pinTheme: pinTheme,
                      pin: _pin,
                      error: _error,
                      isProcessing: _isProcessing,
                      onPinChanged: (value) => setState(() {
                        _pin = value;
                        _error = null;
                      }),
                      onConfirm: _pin.length == 4 && !_isProcessing
                          ? _confirm
                          : null,
                      onBack: () => setState(() {
                        _pinStep = false;
                        _pin = '';
                        _error = null;
                        _idempotencyKey = null;
                      }),
                    ),
                ],
                if (_error != null &&
                    ((_mode == _CashOutMode.manual && !_pinStep) ||
                        (_mode == _CashOutMode.qr &&
                            !isQrAwaitingConfirmation))) ...[
                  const SizedBox(height: 12),
                  _ErrorCard(message: _error!),
                ],
                const SizedBox(height: 12),
              ],
            ),
          ),
          if (_isProcessing) LoadingOverlay(message: _loadingMessage),
        ],
      ),
    );
  }
}

class _CashOutHeroCard extends StatelessWidget {
  final double balance;
  final bool isLoading;

  const _CashOutHeroCard({required this.balance, required this.isLoading});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFF7043), Color(0xFFE64A19)],
        ),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Retrait chez un agent',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Montrez votre QR de retrait a l agent ou utilisez le mode manuel en secours.',
            style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(18),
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

class _ModeSwitch extends StatelessWidget {
  final _CashOutMode mode;
  final ValueChanged<_CashOutMode> onChanged;

  const _ModeSwitch({required this.mode, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ModeButton(
              label: 'QR de retrait',
              isActive: mode == _CashOutMode.qr,
              onTap: () => onChanged(_CashOutMode.qr),
            ),
          ),
          Expanded(
            child: _ModeButton(
              label: 'Mode manuel',
              isActive: mode == _CashOutMode.manual,
              onTap: () => onChanged(_CashOutMode.manual),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _ModeButton({
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isActive ? AppColors.withdrawColor : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: isActive ? Colors.white : AppColors.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _WithdrawalQrIntro extends StatelessWidget {
  final String? userPhone;

  const _WithdrawalQrIntro({required this.userPhone});

  @override
  Widget build(BuildContext context) {
    return _InfoCard(
      icon: Icons.qr_code_scanner_rounded,
      color: AppColors.withdrawColor,
      title: 'Montrez ce QR a l agent',
      message:
          'Le QR est dynamique et sert uniquement a identifier votre demande de retrait. Code associe: ${userPhone?.isNotEmpty == true ? userPhone! : 'compte client'}.',
    );
  }
}

class _WithdrawalQrCard extends StatelessWidget {
  final String? qrData;
  final String? code;
  final int secondsRemaining;
  final VoidCallback onRegenerate;

  const _WithdrawalQrCard({
    required this.qrData,
    required this.code,
    required this.secondsRemaining,
    required this.onRegenerate,
  });

  @override
  Widget build(BuildContext context) {
    final isExpired = secondsRemaining <= 0 || qrData == null || code == null;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        children: [
          if (!isExpired) ...[
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.divider, width: 2),
              ),
              child: QrImageView(
                data: qrData!,
                version: QrVersions.auto,
                size: 210,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: AppColors.withdrawColor,
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.withdrawColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                'Expire dans ${_formatTimer(secondsRemaining)}',
                style: const TextStyle(
                  color: AppColors.withdrawColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 16),
            _CopyableCodeCard(code: code!),
          ] else ...[
            const _InfoCard(
              icon: Icons.timelapse_rounded,
              color: AppColors.warning,
              title: 'QR expire',
              message:
                  'Generez un nouveau QR de retrait avant de le presenter a un agent.',
            ),
            const SizedBox(height: 14),
            AppButton(
              label: 'Generer maintenant',
              onPressed: onRegenerate,
              color: AppColors.withdrawColor,
              icon: Icons.refresh_rounded,
            ),
          ],
        ],
      ),
    );
  }

  String _formatTimer(int seconds) {
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final rest = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$rest';
  }
}

class _CopyableCodeCard extends StatelessWidget {
  final String code;

  const _CopyableCodeCard({required this.code});

  String get _formattedCode {
    if (code.length <= 3) return code;
    return '${code.substring(0, 3)} ${code.substring(3)}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          const Text(
            'Code de secours',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _formattedCode,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: code));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Code copie'),
                      behavior: SnackBarBehavior.floating,
                      duration: Duration(seconds: 1),
                    ),
                  );
                },
                child: const Icon(
                  Icons.copy_rounded,
                  color: AppColors.withdrawColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ManualCashOutForm extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final double balance;
  final TextEditingController amountCtrl;
  final TextEditingController agentPhoneCtrl;
  final double amount;
  final double fee;
  final double total;
  final ValueChanged<String> onAmountChanged;
  final VoidCallback onContinue;

  const _ManualCashOutForm({
    required this.formKey,
    required this.balance,
    required this.amountCtrl,
    required this.agentPhoneCtrl,
    required this.amount,
    required this.fee,
    required this.total,
    required this.onAmountChanged,
    required this.onContinue,
  });

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _InfoCard(
            icon: Icons.keyboard_outlined,
            color: AppColors.withdrawColor,
            title: 'Mode manuel',
            message:
                'Utilisez ce mode si l agent ne peut pas scanner votre QR temporaire.',
          ),
          const SizedBox(height: 20),
          const _SectionTitle(
            title: 'Agent',
            subtitle: 'Saisissez le numero du point de retrait.',
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: 'Telephone de l agent',
            hint: '+242 XX XXX XXXX',
            controller: agentPhoneCtrl,
            keyboardType: TextInputType.phone,
            prefixIcon: const Icon(
              Icons.support_agent_outlined,
              color: AppColors.textHint,
            ),
            validator: Validators.phone,
          ),
          const SizedBox(height: 24),
          const _SectionTitle(
            title: 'Montant',
            subtitle: 'Les frais sont affiches avant confirmation.',
          ),
          const SizedBox(height: 12),
          AppTextField(
            label: 'Montant (FCFA)',
            hint: 'Ex: 20000',
            controller: amountCtrl,
            keyboardType: TextInputType.number,
            prefixIcon: const Icon(
              Icons.wallet_outlined,
              color: AppColors.textHint,
            ),
            validator: (value) =>
                Validators.amount(value, min: 500, max: balance),
            onChanged: onAmountChanged,
          ),
          const SizedBox(height: 16),
          _ManualSummaryCard(amount: amount, fee: fee, total: total),
          const SizedBox(height: 24),
          AppButton(
            label: 'Continuer',
            onPressed: onContinue,
            color: AppColors.withdrawColor,
            icon: Icons.arrow_forward_rounded,
          ),
        ],
      ),
    );
  }
}

class _ManualSummaryCard extends StatelessWidget {
  final double amount;
  final double fee;
  final double total;

  const _ManualSummaryCard({
    required this.amount,
    required this.fee,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    if (amount <= 0) {
      return const _InfoCard(
        icon: Icons.receipt_long_outlined,
        color: AppColors.textSecondary,
        title: 'Resume du retrait',
        message: 'Montant, frais et total apparaitront ici.',
      );
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        children: [
          _SummaryRow('Montant', CurrencyFormatter.format(amount)),
          const SizedBox(height: 10),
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
      ),
    );
  }
}

class _ManualCashOutPinStep extends StatelessWidget {
  final double amount;
  final double fee;
  final double total;
  final String agentPhone;
  final PinTheme pinTheme;
  final String pin;
  final String? error;
  final bool isProcessing;
  final ValueChanged<String> onPinChanged;
  final VoidCallback? onConfirm;
  final VoidCallback onBack;

  const _ManualCashOutPinStep({
    required this.amount,
    required this.fee,
    required this.total,
    required this.agentPhone,
    required this.pinTheme,
    required this.pin,
    required this.error,
    required this.isProcessing,
    required this.onPinChanged,
    required this.onConfirm,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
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
              _SummaryRow('Agent', agentPhone),
              const SizedBox(height: 10),
              _SummaryRow('Montant', CurrencyFormatter.format(amount)),
              const SizedBox(height: 10),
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
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'Entrez votre PIN',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Le retrait manuel reste disponible tant que le flow agent QR n est pas termine.',
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 18),
        Center(
          child: Pinput(
            length: 4,
            obscureText: true,
            defaultPinTheme: pinTheme,
            focusedPinTheme: pinTheme.copyDecorationWith(
              border: Border.all(color: AppColors.withdrawColor, width: 2),
            ),
            errorPinTheme: pinTheme.copyDecorationWith(
              border: Border.all(color: AppColors.error, width: 2),
            ),
            onChanged: onPinChanged,
            onCompleted: (_) {
              if (!isProcessing && onConfirm != null) onConfirm!();
            },
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 14),
          _ErrorCard(message: error!),
        ],
        const SizedBox(height: 16),
        AppButton(
          label: 'Confirmer le retrait',
          onPressed: onConfirm,
          isLoading: isProcessing,
          color: AppColors.withdrawColor,
          icon: Icons.check_circle_outline_rounded,
        ),
        const SizedBox(height: 12),
        AppButton(
          label: 'Modifier les informations',
          onPressed: onBack,
          isOutlined: true,
        ),
      ],
    );
  }
}

class _QrCashOutConfirmationStep extends StatelessWidget {
  final double amount;
  final double fee;
  final double total;
  final String agentLabel;
  final int secondsRemaining;
  final PinTheme pinTheme;
  final String pin;
  final String? error;
  final bool isProcessing;
  final ValueChanged<String> onPinChanged;
  final VoidCallback? onConfirm;

  const _QrCashOutConfirmationStep({
    required this.amount,
    required this.fee,
    required this.total,
    required this.agentLabel,
    required this.secondsRemaining,
    required this.pinTheme,
    required this.pin,
    required this.error,
    required this.isProcessing,
    required this.onPinChanged,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _InfoCard(
          icon: Icons.verified_user_outlined,
          color: AppColors.withdrawColor,
          title: 'Agent pret pour le retrait',
          message:
              'Verifiez l agent et le montant, puis confirmez avec votre PIN pour debiter votre compte.',
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.divider),
          ),
          child: Column(
            children: [
              _SummaryRow('Agent', agentLabel),
              const SizedBox(height: 10),
              _SummaryRow('Montant', CurrencyFormatter.format(amount)),
              const SizedBox(height: 10),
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
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.withdrawColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  secondsRemaining > 0
                      ? 'Confirmation expire dans ${_formatTimer(secondsRemaining)}'
                      : 'Confirmation expiree',
                  style: const TextStyle(
                    color: AppColors.withdrawColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'Entrez votre PIN',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Le debit n est effectue qu apres votre confirmation.',
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 18),
        Center(
          child: Pinput(
            length: 4,
            obscureText: true,
            defaultPinTheme: pinTheme,
            focusedPinTheme: pinTheme.copyDecorationWith(
              border: Border.all(color: AppColors.withdrawColor, width: 2),
            ),
            errorPinTheme: pinTheme.copyDecorationWith(
              border: Border.all(color: AppColors.error, width: 2),
            ),
            onChanged: onPinChanged,
            onCompleted: (_) {
              if (!isProcessing && onConfirm != null) onConfirm!();
            },
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 14),
          _ErrorCard(message: error!),
        ],
        const SizedBox(height: 16),
        AppButton(
          label: 'Confirmer le retrait',
          onPressed: onConfirm,
          isLoading: isProcessing,
          color: AppColors.withdrawColor,
          icon: Icons.check_circle_outline_rounded,
        ),
      ],
    );
  }

  String _formatTimer(int seconds) {
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final rest = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$rest';
  }
}

class _ManualCashOutSuccessSheet extends StatelessWidget {
  final double amount;
  final double fee;
  final double total;
  final String agentPhone;
  final String? reference;
  final DateTime completedAt;
  final VoidCallback onDone;
  final VoidCallback onHistory;

  const _ManualCashOutSuccessSheet({
    required this.amount,
    required this.fee,
    required this.total,
    required this.agentPhone,
    this.reference,
    required this.completedAt,
    required this.onDone,
    required this.onHistory,
  });

  @override
  Widget build(BuildContext context) {
    final normalizedReference = reference?.trim();
    final hasReference = normalizedReference?.isNotEmpty == true;

    return SafeArea(
      top: false,
      child: Container(
        padding: EdgeInsets.only(
          left: 28,
          right: 28,
          top: 28,
          bottom: MediaQuery.of(context).viewInsets.bottom + 28,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: AppColors.withdrawColor,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 40,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Retrait effectue',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                '${CurrencyFormatter.format(amount)} retire chez l agent $agentPhone',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 22),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    _SummaryRow('Agent', agentPhone),
                    const SizedBox(height: 10),
                    _SummaryRow('Montant', CurrencyFormatter.format(amount)),
                    const SizedBox(height: 10),
                    _SummaryRow(
                      'Frais',
                      CurrencyFormatter.format(fee),
                      valueColor: AppColors.textSecondary,
                    ),
                    const SizedBox(height: 10),
                    _SummaryRow(
                      'Total debite',
                      CurrencyFormatter.format(total),
                      bold: true,
                    ),
                    const SizedBox(height: 10),
                    if (hasReference) ...[
                      _CopyableSummaryRow(
                        label: 'Reference',
                        value: normalizedReference!,
                      ),
                      const SizedBox(height: 10),
                    ] else ...[
                      _SummaryRow(
                        'Reference',
                        'Non disponible',
                        valueColor: AppColors.textHint,
                      ),
                      const SizedBox(height: 10),
                    ],
                    _SummaryRow(
                      'Date',
                      DateFormatter.formatDateTime(completedAt),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              AppButton(label: "Retour a l'accueil", onPressed: onDone),
              const SizedBox(height: 12),
              AppButton(
                label: 'Voir historique',
                onPressed: onHistory,
                isOutlined: true,
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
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

class _ErrorCard extends StatelessWidget {
  final String message;

  const _ErrorCard({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.error,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppColors.error, fontSize: 13),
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
  final bool bold;
  final Color? valueColor;

  const _SummaryRow(
    this.label,
    this.value, {
    this.bold = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
              color: valueColor ?? AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

enum _CashOutMode { qr, manual }

class _CopyableSummaryRow extends StatelessWidget {
  final String label;
  final String value;

  const _CopyableSummaryRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.right,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: () {
                  Clipboard.setData(ClipboardData(text: value));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Reference copiee'),
                      behavior: SnackBarBehavior.floating,
                      duration: Duration(seconds: 1),
                    ),
                  );
                },
                child: const Icon(
                  Icons.copy_rounded,
                  size: 16,
                  color: AppColors.withdrawColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
