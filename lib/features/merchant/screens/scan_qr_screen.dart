import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../app/routes.dart';
import '../../../core/theme/app_colors.dart';

class ScanQrScreen extends ConsumerStatefulWidget {
  const ScanQrScreen({super.key});

  @override
  ConsumerState<ScanQrScreen> createState() => _ScanQrScreenState();
}

class _ScanQrScreenState extends ConsumerState<ScanQrScreen> {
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
    if (barcode?.rawValue == null) return;
    setState(() => _scanned = true);
    _controller.stop();
    _handleQrData(barcode!.rawValue!);
  }

  void _handleQrData(String data) {
    final trimmed = data.trim();

    if (trimmed.isEmpty) {
      _resumeScanner();
      return;
    }

    if (trimmed.startsWith('merchant:')) {
      context.push(AppRoutes.merchantPay, extra: {'qrData': trimmed});
      return;
    }

    final phoneRegex = RegExp(r'^\+?[0-9]{8,15}$');
    if (phoneRegex.hasMatch(trimmed)) {
      context.push(AppRoutes.transfer, extra: {'prefillPhone': trimmed});
      return;
    }

    context.push(AppRoutes.merchantPay, extra: {'qrData': trimmed});
  }

  Future<void> _showManualEntryDialog() async {
    await _controller.stop();
    if (!mounted) return;

    setState(() => _scanned = true);
    _manualEntryCtrl.clear();

    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Coller un code'),
          content: TextField(
            controller: _manualEntryCtrl,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Code marchand ou numero de telephone',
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
        );
      },
    );

    if (!mounted) return;

    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      await _resumeScanner();
      return;
    }

    _handleQrData(trimmed);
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
          'Scanner pour payer',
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
                    'Scannez un QR marchand valide pour payer,\nou un numero pour envoyer de l argent.',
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
                            backgroundColor: AppColors.primary,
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
            top: BorderSide(color: AppColors.primary, width: 4),
            left: BorderSide(color: AppColors.primary, width: 4),
          ),
          borderRadius: BorderRadius.only(topLeft: Radius.circular(6)),
        ),
      ),
    );
  }
}
