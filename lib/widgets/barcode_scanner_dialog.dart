import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class BarcodeScannerDialog extends StatefulWidget {
  const BarcodeScannerDialog({super.key});

  static Future<String?> show(BuildContext context) {
    return showDialog<String>(
      context: context,
      builder: (_) => const BarcodeScannerDialog(),
    );
  }

  @override
  State<BarcodeScannerDialog> createState() => _BarcodeScannerDialogState();
}

class _BarcodeScannerDialogState extends State<BarcodeScannerDialog> {
  final TextEditingController _manualController = TextEditingController();
  bool _handled = false;

  bool get _cameraSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  void dispose() {
    _manualController.dispose();
    super.dispose();
  }

  void _submitCode(String code) {
    final trimmed = code.trim();
    if (trimmed.isEmpty || _handled) return;
    _handled = true;
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('مسح أو إدخال الباركود'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_cameraSupported)
              SizedBox(
                height: 220,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: MobileScanner(
                    onDetect: (capture) {
                      for (final barcode in capture.barcodes) {
                        final raw = barcode.rawValue;
                        if (raw != null && raw.isNotEmpty) {
                          _submitCode(raw);
                          break;
                        }
                      }
                    },
                  ),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.qr_code_scanner, size: 28),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'استخدم قارئ الباركود USB أو اكتب رمز الباركود يدوياً أدناه.',
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _manualController,
              autofocus: !_cameraSupported,
              decoration: const InputDecoration(
                labelText: 'رمز الباركود / SKU',
                prefixIcon: Icon(Icons.qr_code),
              ),
              onSubmitted: _submitCode,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: () => _submitCode(_manualController.text),
          child: const Text('تأكيد'),
        ),
      ],
    );
  }
}
