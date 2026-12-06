import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../services/pdf_service.dart';
import '../services/share_bluetooth_service.dart';

class ShareOptionsSheet extends StatelessWidget {
  final String title;
  final String fileName;
  final Future<Uint8List> Function() buildPdf;
  final String textSummary;
  final String? whatsappPhone;
  final Future<bool> Function()? onBluetoothThermalPrint;

  const ShareOptionsSheet({
    super.key,
    required this.title,
    required this.fileName,
    required this.buildPdf,
    required this.textSummary,
    this.whatsappPhone,
    this.onBluetoothThermalPrint,
  });

  static Future<void> show(
    BuildContext context, {
    required String title,
    required String fileName,
    required Future<Uint8List> Function() buildPdf,
    required String textSummary,
    String? whatsappPhone,
    Future<bool> Function()? onBluetoothThermalPrint,
  }) {
    return showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => ShareOptionsSheet(
        title: title,
        fileName: fileName,
        buildPdf: buildPdf,
        textSummary: textSummary,
        whatsappPhone: whatsappPhone,
        onBluetoothThermalPrint: onBluetoothThermalPrint,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFE0F2FE),
                child: Icon(Icons.picture_as_pdf, color: AppColors.primary),
              ),
              title: const Text('معاينة وطباعة PDF'),
              subtitle: const Text('حفظ أو طباعة المستند بصيغة PDF'),
              onTap: () async {
                Navigator.pop(context);
                final bytes = await buildPdf();
                await PdfService.printOrPreview(bytes, fileName);
              },
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFDCFCE7),
                child: Icon(Icons.bluetooth_searching, color: AppColors.success),
              ),
              title: const Text('مشاركة PDF عبر البلوتوث أو التطبيقات'),
              subtitle: const Text('إرسال ملف PDF عبر البلوتوث، تيليجرام، البريد، إلخ'),
              onTap: () async {
                Navigator.pop(context);
                final bytes = await buildPdf();
                await ShareBluetoothService.sharePdfFile(
                  bytes: bytes,
                  fileName: fileName,
                  text: textSummary,
                );
              },
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFD1FAE5),
                child: Icon(Icons.chat, color: Color(0xFF15803D)),
              ),
              title: const Text('مشاركة نصية عبر واتساب / التواصل الاجتماعي'),
              subtitle: const Text('إرسال تفاصيل المستند كرسالة نصية فورية'),
              onTap: () async {
                Navigator.pop(context);
                await ShareBluetoothService.shareToWhatsApp(
                  message: textSummary,
                  phone: whatsappPhone,
                );
              },
            ),
            if (onBluetoothThermalPrint != null &&
                ShareBluetoothService.isBluetoothThermalSupported)
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFFFEDD5),
                  child: Icon(Icons.print, color: AppColors.secondary),
                ),
                title: const Text('طباعة حرارية مباشرة (بلوتوث)'),
                subtitle: const Text('إرسال إلى طابعة الإيصالات المقترنة بالبلوتوث'),
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  Navigator.pop(context);
                  final ok = await onBluetoothThermalPrint!();
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        ok
                            ? 'تمت الطباعة عبر البلوتوث بنجاح'
                            : 'يرجى توصيل طابعة البلوتوث أولاً من الإعدادات',
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
