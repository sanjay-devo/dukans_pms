import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Camera scanner (permission requested only when opened) with manual entry fallback.
/// Pops with the scanned code once (duplicates ignored).
class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});
  static Future<String?> scan(BuildContext c) => Navigator.push<String>(c, MaterialPageRoute(builder: (_) => const ScannerScreen()));
  @override
  State<ScannerScreen> createState() => _ScannerState();
}

class _ScannerState extends State<ScannerScreen> {
  final _ctl = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates, formats: const [
    BarcodeFormat.ean13, BarcodeFormat.ean8, BarcodeFormat.upcA, BarcodeFormat.upcE, BarcodeFormat.code128, BarcodeFormat.code39, BarcodeFormat.qrCode, BarcodeFormat.itf,
  ]);
  bool _done = false;

  void _finish(String? v) {
    if (_done || v == null || v.trim().isEmpty) return;
    _done = true;
    Navigator.pop(context, v.trim());
  }

  Future<void> _manual() async {
    final ctl = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Enter barcode'),
        content: TextField(controller: ctl, autofocus: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Barcode / SKU')),
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(d, ctl.text), child: const Text('Use'))],
      ),
    );
    _finish(v);
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: const Text('Scan barcode'), actions: [
          IconButton(tooltip: 'Torch', icon: const Icon(Icons.flashlight_on_outlined), onPressed: () => _ctl.toggleTorch()),
          IconButton(tooltip: 'Switch camera', icon: const Icon(Icons.cameraswitch_outlined), onPressed: () => _ctl.switchCamera()),
        ]),
        body: Stack(children: [
          MobileScanner(
            controller: _ctl,
            onDetect: (c) => _finish(c.barcodes.isEmpty ? null : c.barcodes.first.rawValue),
            errorBuilder: (c, e, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  e.errorCode == MobileScannerErrorCode.permissionDenied
                      ? 'Camera permission denied. Allow camera access in Android settings, or enter the barcode manually.'
                      : 'Camera unavailable (${e.errorCode.name}). Enter the barcode manually.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
          Center(child: Container(width: 260, height: 160, decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 2), borderRadius: BorderRadius.circular(16)))),
          Positioned(
            left: 24, right: 24, bottom: 32,
            child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black), onPressed: _manual, child: const Text('Enter manually')),
          ),
        ]),
      );
}
