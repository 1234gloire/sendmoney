import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:pinput/pinput.dart';

import '../../../app/routes.dart';
import '../../../core/models/transaction_model.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/services/transaction_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/security_utils.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/transaction_receipt_sheet.dart';
import '../providers/agent_provider.dart';
import '../../wallet/providers/wallet_provider.dart';

class AgentCashOutScanScreen extends ConsumerStatefulWidget {
  const AgentCashOutScanScreen({super.key});

  @override
  ConsumerState<AgentCashOutScanScreen> createState() =>
      _AgentCashOutScanScreenState();
}

class _AgentCashOutScanScreenState
    extends ConsumerState<AgentCashOutScanScreen> {
  final MobileScannerController _scannerController = MobileScannerController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _amountCtrl = TextEditingController();

  _AgentCashOutStep _step = _AgentCashOutStep.scan;
  bool _scanned = false;
  bool _isProcessing = false;
  bool _hasShownSuccess = false;
  String _loadingMessage = 'Traitement du retrait...';
  String _pin = '';
  String? _error;
  CashOutQrPayload? _payload;
  String? _requestId;
  String? _customerName;
  String? _customerPhone;
  String? _agentName;
  double? _amount;
  double? _fee;
  double? _total;
  DateTime? _expiresAt;
  Timer? _statusTimer;
  Timer? _countdownTimer;
  int _pollFailures = 0;
  static const _maxPollFailures = 3;

  @override
  void dispose() {
    _statusTimer?.cancel();
    _countdownTimer?.cancel();
    _scannerController.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_scanned) return;
    final barcode = capture.barcodes.firstOrNull;
    if (barcode?.rawValue == null) return;
    _handleRawQr(barcode!.rawValue!);
  }

  void _handleRawQr(String rawValue) {
    final payload = SecurityUtils.parseCashOutQrPayload(rawValue);
    if (payload == null) {
      _showScanError('QR de retrait invalide');
      return;
    }

    if (payload.expiresAt.toLocal().isBefore(DateTime.now())) {
      _showScanError('Ce QR de retrait a deja expire');
      return;
    }

    setState(() {
      _scanned = true;
      _payload = payload;
      _error = null;
      _step = _AgentCashOutStep.prepare;
      _amountCtrl.clear();
      _pin = '';
      _hasShownSuccess = false;
    });
    _scannerController.stop();
  }

  void _showScanError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
    _resumeScanner();
  }

  Future<void> _showManualEntryDialog() async {
    final controller = TextEditingController();

    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Coller un QR de retrait'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Collez le payload complet du QR',
            ),
            maxLines: 4,
            minLines: 2,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('Continuer'),
            ),
          ],
        );
      },
    );

    controller.dispose();
    if (!mounted) return;
    if (value != null && value.isNotEmpty) {
      _handleRawQr(value);
    }
  }

  Future<void> _resumeScanner() async {
    _statusTimer?.cancel();
    _countdownTimer?.cancel();
    _amountCtrl.clear();
    if (!mounted) return;

    setState(() {
      _scanned = false;
      _isProcessing = false;
      _pin = '';
      _error = null;
      _payload = null;
      _requestId = null;
      _customerName = null;
      _customerPhone = null;
      _agentName = null;
      _amount = null;
      _fee = null;
      _total = null;
      _expiresAt = null;
      _step = _AgentCashOutStep.scan;
      _hasShownSuccess = false;
    });

    await _scannerController.start();
  }

  double _parseAmount() {
    return double.tryParse(
          _amountCtrl.text.replaceAll(' ', '').replaceAll(',', '.'),
        ) ??
        0;
  }

  Future<void> _prepareRequest() async {
    if (_isProcessing ||
        !_formKey.currentState!.validate() ||
        _payload == null) {
      return;
    }

    final agentId = SupabaseService.client.auth.currentUser?.id;
    if (agentId == null) {
      setState(() => _error = 'Session expiree');
      return;
    }

    setState(() {
      _isProcessing = true;
      _loadingMessage = 'Preparation du retrait...';
      _error = null;
    });

    final result = await TransactionService.prepareCashOutRequest(
      agentUserId: agentId,
      qrPayload: _payload!.rawPayload,
      amount: _parseAmount(),
      transactionPin: _pin,
    );

    if (!mounted) return;

    if (result['success'] == true) {
      final expiresAtRaw = result['expires_at'] as String?;
      setState(() {
        _isProcessing = false;
        _step = _AgentCashOutStep.waitingCustomer;
        _requestId = result['request_id'] as String?;
        _customerName = result['customer_name'] as String?;
        _customerPhone = result['customer_phone'] as String?;
        _agentName = result['agent_name'] as String?;
        _amount = (result['amount'] as num?)?.toDouble() ?? _parseAmount();
        _fee = (result['fee'] as num?)?.toDouble() ?? 0;
        _total =
            (result['total_debit'] as num?)?.toDouble() ??
            ((_amount ?? 0) + (_fee ?? 0));
        _expiresAt = expiresAtRaw != null
            ? DateTime.tryParse(expiresAtRaw)?.toLocal()
            : null;
        _pin = '';
      });
      _startStatusPolling();
      return;
    }

    setState(() {
      _isProcessing = false;
      _error =
          result['error'] as String? ?? 'Impossible de preparer le retrait';
    });
  }

  void _startStatusPolling() {
    _statusTimer?.cancel();
    _countdownTimer?.cancel();
    _pollFailures = 0;
    _statusTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _pollRequestStatus(),
    );
    _countdownTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) { if (mounted) setState(() {}); },
    );
    _pollRequestStatus();
  }

  Future<void> _pollRequestStatus() async {
    final requestId = _requestId;
    if (requestId == null) return;

    final result = await TransactionService.getCashOutRequestStatus(
      requestId: requestId,
    );

    if (!mounted || requestId != _requestId) return;
    if (result['success'] != true) {
      _pollFailures++;
      if (_pollFailures >= _maxPollFailures) {
        _statusTimer?.cancel();
        _countdownTimer?.cancel();
        setState(() {
          _error = result['error'] as String? ??
              'Impossible de joindre le serveur. Verifiez votre connexion.';
        });
      }
      return;
    }
    _pollFailures = 0;

    final expiresAtRaw = result['expires_at'] as String?;
    if (expiresAtRaw != null) {
      final parsed = DateTime.tryParse(expiresAtRaw)?.toLocal();
      if (parsed != null) {
        setState(() => _expiresAt = parsed);
      }
    }

    final status = result['status'] as String?;
    if (status == 'completed') {
      _statusTimer?.cancel();
      _countdownTimer?.cancel();
      await _showSuccessReceipt(result);
      return;
    }

    if (status == 'expired' || status == 'cancelled') {
      _statusTimer?.cancel();
      _countdownTimer?.cancel();
      setState(() {
        _error = status == 'expired'
            ? 'La demande a expire avant la confirmation client'
            : 'La demande a ete annulee';
      });
    }
  }

  Future<void> _showSuccessReceipt(Map<String, dynamic> result) async {
    if (_hasShownSuccess) return;
    _hasShownSuccess = true;

    final amount = (result['amount'] as num?)?.toDouble() ?? (_amount ?? 0);
    final fee = (result['fee'] as num?)?.toDouble() ?? (_fee ?? 0);
    final tx = TransactionModel(
      id: result['transaction_id'] as String? ?? '',
      walletId: SupabaseService.client.auth.currentUser?.id ?? '',
      type: TransactionType.withdrawal,
      status: TransactionStatus.success,
      direction: TransactionDirection.received,
      amount: amount,
      fee: fee,
      currency: 'XAF',
      createdAt: DateTime.now(),
      senderName: _customerName,
      senderPhone: _customerPhone,
      receiverName: _agentName,
      reference: result['reference'] as String?,
      agentName: _agentName,
    );

    await showTransactionReceiptSheet(context, tx);
    if (!mounted) return;

    ref.read(walletProvider.notifier).loadWallet();
    ref.read(agentProvider.notifier).refresh();
    context.go(AppRoutes.home);
  }

  @override
  Widget build(BuildContext context) {
    final pinTheme = PinTheme(
      width: 52,
      height: 56,
      textStyle: const TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
    );

    return Scaffold(
      backgroundColor: _step == _AgentCashOutStep.scan
          ? Colors.black
          : AppColors.background,
      appBar: AppBar(
        backgroundColor: _step == _AgentCashOutStep.scan
            ? Colors.black
            : AppColors.background,
        foregroundColor: _step == _AgentCashOutStep.scan
            ? Colors.white
            : AppColors.textPrimary,
        title: const Text('Retrait QR agent'),
        actions: [
          if (_step == _AgentCashOutStep.scan)
            IconButton(
              onPressed: () => _scannerController.toggleTorch(),
              icon: const Icon(Icons.flash_on_rounded),
            ),
          if (_step != _AgentCashOutStep.scan)
            IconButton(
              onPressed: _resumeScanner,
              icon: const Icon(Icons.restart_alt_rounded),
            ),
        ],
      ),
      body: Stack(
        children: [
          if (_step == _AgentCashOutStep.scan) _buildScanStep(),
          if (_step == _AgentCashOutStep.prepare) _buildPrepareStep(pinTheme),
          if (_step == _AgentCashOutStep.waitingCustomer) _buildWaitingStep(),
          if (_isProcessing) LoadingOverlay(message: _loadingMessage),
        ],
      ),
    );
  }

  Widget _buildScanStep() {
    return Stack(
      children: [
        MobileScanner(controller: _scannerController, onDetect: _onDetect),
        Center(
          child: Container(
            width: 260,
            height: 260,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 2),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Stack(
              children: const [
                Positioned(top: -1, left: -1, child: _ScanCorner()),
                Positioned(top: -1, right: -1, child: _ScanCorner(flipX: true)),
                Positioned(
                  bottom: -1,
                  left: -1,
                  child: _ScanCorner(flipY: true),
                ),
                Positioned(
                  bottom: -1,
                  right: -1,
                  child: _ScanCorner(flipX: true, flipY: true),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 34),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [Colors.black87, Colors.transparent],
              ),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.qr_code_scanner_rounded,
                  color: Colors.white54,
                  size: 28,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Scannez le QR de retrait du client pour preparer le montant et lancer la confirmation.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _showManualEntryDialog,
                        icon: const Icon(Icons.paste_rounded),
                        label: const Text('Coller un QR'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white38),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _resumeScanner,
                        icon: const Icon(Icons.restart_alt_rounded),
                        label: const Text('Rescanner'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.withdrawColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPrepareStep(PinTheme pinTheme) {
    final payload = _payload;
    if (payload == null) {
      return const SizedBox.shrink();
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AgentInfoCard(
                icon: Icons.qr_code_2_rounded,
                color: AppColors.withdrawColor,
                title: 'Client detecte',
                message:
                    'Numero: ${payload.phone.isNotEmpty ? payload.phone : 'non renseigne'}\nCode: ${payload.code}',
              ),
              const SizedBox(height: 22),
              const Text(
                'Montant du retrait',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              AppTextField(
                label: 'Montant (FCFA)',
                hint: 'Ex: 10000',
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                prefixIcon: const Icon(
                  Icons.wallet_outlined,
                  color: AppColors.textHint,
                ),
                validator: (value) => Validators.amount(value, min: 500),
              ),
              const SizedBox(height: 20),
              const Text(
                'PIN agent',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Le client confirmera ensuite le debit sur son propre telephone.',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 18),
              Center(
                child: Pinput(
                  length: 4,
                  obscureText: true,
                  defaultPinTheme: pinTheme,
                  focusedPinTheme: pinTheme.copyDecorationWith(
                    border: Border.all(
                      color: AppColors.withdrawColor,
                      width: 2,
                    ),
                  ),
                  errorPinTheme: pinTheme.copyDecorationWith(
                    border: Border.all(color: AppColors.error, width: 2),
                  ),
                  onChanged: (value) => setState(() {
                    _pin = value;
                    _error = null;
                  }),
                  onCompleted: (_) {
                    if (!_isProcessing && _pin.length == 4) {
                      _prepareRequest();
                    }
                  },
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                _AgentErrorCard(message: _error!),
              ],
              const SizedBox(height: 22),
              AppButton(
                label: 'Preparer le retrait',
                onPressed: _pin.length == 4 && !_isProcessing
                    ? _prepareRequest
                    : null,
                isLoading: _isProcessing,
                color: AppColors.withdrawColor,
                icon: Icons.arrow_forward_rounded,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWaitingStep() {
    final remaining = _expiresAt?.difference(DateTime.now()).inSeconds ?? 0;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _AgentInfoCard(
              icon: Icons.hourglass_top_rounded,
              color: AppColors.warning,
              title: 'Confirmation client en attente',
              message:
                  'Le client doit maintenant valider le montant sur son propre telephone avec son PIN.',
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.divider),
              ),
              child: Column(
                children: [
                  _WaitingRow('Client', _customerName ?? 'Client'),
                  if ((_customerPhone ?? '').isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _WaitingRow('Numero', _customerPhone!),
                  ],
                  const SizedBox(height: 10),
                  _WaitingRow(
                    'Montant',
                    CurrencyFormatter.format(_amount ?? 0),
                  ),
                  const SizedBox(height: 10),
                  _WaitingRow(
                    'Frais client',
                    CurrencyFormatter.format(_fee ?? 0),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(height: 1),
                  ),
                  _WaitingRow(
                    'Total debite',
                    CurrencyFormatter.format(_total ?? 0),
                    bold: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                remaining > 0
                    ? 'Expire dans ${_formatTimer(remaining)}'
                    : 'Demande expiree',
                style: const TextStyle(
                  color: AppColors.warning,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              _AgentErrorCard(message: _error!),
            ],
            const SizedBox(height: 22),
            AppButton(
              label: 'Scanner un autre QR',
              onPressed: _resumeScanner,
              isOutlined: true,
            ),
          ],
        ),
      ),
    );
  }

  String _formatTimer(int seconds) {
    final normalized = seconds.clamp(0, 999999).toInt();
    final minutes = (normalized ~/ 60).toString().padLeft(2, '0');
    final rest = (normalized % 60).toString().padLeft(2, '0');
    return '$minutes:$rest';
  }
}

class _AgentInfoCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String message;

  const _AgentInfoCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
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

class _AgentErrorCard extends StatelessWidget {
  final String message;

  const _AgentErrorCard({required this.message});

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
            child: Text(
              message,
              style: const TextStyle(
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

class _WaitingRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;

  const _WaitingRow(this.label, this.value, {this.bold = false});

  @override
  Widget build(BuildContext context) {
    return Row(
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
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _ScanCorner extends StatelessWidget {
  final bool flipX;
  final bool flipY;

  const _ScanCorner({this.flipX = false, this.flipY = false});

  @override
  Widget build(BuildContext context) {
    return Transform.scale(
      scaleX: flipX ? -1 : 1,
      scaleY: flipY ? -1 : 1,
      child: Container(
        width: 28,
        height: 28,
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: AppColors.withdrawColor, width: 4),
            left: BorderSide(color: AppColors.withdrawColor, width: 4),
          ),
          borderRadius: BorderRadius.only(topLeft: Radius.circular(6)),
        ),
      ),
    );
  }
}

enum _AgentCashOutStep { scan, prepare, waitingCustomer }
