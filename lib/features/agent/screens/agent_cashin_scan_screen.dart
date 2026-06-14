import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/theme/app_colors.dart';

class AgentCashInScanScreen extends StatefulWidget {
  const AgentCashInScanScreen({super.key});

  @override
  State<AgentCashInScanScreen> createState() => _AgentCashInScanScreenState();
}

class _AgentCashInScanScreenState extends State<AgentCashInScanScreen> {
  final MobileScannerController _controller = MobileScannerController();
  final TextEditingController _manualEntryCtrl = TextEditingController();
  bool _scanned = false;

  @override
  void dispose() {
    _manualEntryCtrl.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_scanned) return;
    final barcode = capture.barcodes.firstOrNull;
    final rawValue = barcode?.rawValue?.trim();
    if (rawValue == null || rawValue.isEmpty) return;
    _handleRawValue(rawValue);
  }

  void _handleRawValue(String rawValue) {
    final value = rawValue.trim();
    final phoneRegex = RegExp(r'^\+?[0-9]{8,15}$');

    if (!phoneRegex.hasMatch(value)) {
      _showError('Ce QR client ne contient pas un numéro valide');
      return;
    }

    setState(() => _scanned = true);
    _controller.stop();
    context.pop(value);
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
    _resumeScanner();
  }

  Future<void> _showManualEntryDialog() async {
    await _controller.stop();
    if (!mounted) return;

    setState(() => _scanned = true);
    _manualEntryCtrl.clear();

    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Coller un QR client'),
        content: TextField(
          controller: _manualEntryCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Collez le numéro ou le contenu du QR',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(_manualEntryCtrl.text.trim()),
            child: const Text('Continuer'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      await _resumeScanner();
      return;
    }

    _handleRawValue(trimmed);
  }

  Future<void> _resumeScanner() async {
    if (!mounted) return;
    setState(() => _scanned = false);
    await _controller.start();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text(
          'Scanner QR client',
          style: TextStyle(color: Colors.white),
        ),
        actions: [
          IconButton(
            onPressed: () => _controller.toggleTorch(),
            icon: const Icon(Icons.flash_on_rounded, color: Colors.white),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(controller: _controller, onDetect: _onDetect),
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
                  Positioned(top: -1, left: -1, child: _Corner()),
                  Positioned(top: -1, right: -1, child: _Corner(flipX: true)),
                  Positioned(bottom: -1, left: -1, child: _Corner(flipY: true)),
                  Positioned(
                    bottom: -1,
                    right: -1,
                    child: _Corner(flipX: true, flipY: true),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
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
                    'Scannez le QR du client pour récupérer son numéro et préparer le dépôt.',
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
                          label: const Text('Coller un code'),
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
                            backgroundColor: AppColors.depositColor,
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
      ),
    );
  }
}

class _Corner extends StatelessWidget {
  final bool flipX;
  final bool flipY;

  const _Corner({this.flipX = false, this.flipY = false});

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
            top: BorderSide(color: AppColors.depositColor, width: 4),
            left: BorderSide(color: AppColors.depositColor, width: 4),
          ),
          borderRadius: BorderRadius.only(topLeft: Radius.circular(6)),
        ),
      ),
    );
  }
}
