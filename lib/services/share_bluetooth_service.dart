import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/utils/formatters.dart';
import '../models/invoice_model.dart';
import '../models/journal_voucher_model.dart';
import '../models/report_models.dart';
import '../models/settings_model.dart';

class ShareBluetoothService {
  /// Shares a PDF document via Android/Windows system share sheet
  /// (supports Bluetooth file transfer, WhatsApp, Telegram, Email, etc.).
  static Future<void> sharePdfFile({
    required Uint8List bytes,
    required String fileName,
    required String text,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final file = File(p.join(tempDir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);

    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'application/pdf')],
      text: text,
      subject: fileName,
    );
  }

  static Future<void> shareText(String text, {String? subject}) async {
    await Share.share(text, subject: subject);
  }

  static Future<bool> shareToWhatsApp({
    required String message,
    String? phone,
  }) async {
    final cleanPhone = (phone ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    final encoded = Uri.encodeComponent(message);
    final url = cleanPhone.isNotEmpty
        ? Uri.parse('https://wa.me/$cleanPhone?text=$encoded')
        : Uri.parse('https://wa.me/?text=$encoded');

    if (await canLaunchUrl(url)) {
      return launchUrl(url, mode: LaunchMode.externalApplication);
    }
    await Share.share(message);
    return true;
  }

  static String formatInvoiceText(InvoiceModel inv, AppSettings settings) {
    final buf = StringBuffer();
    buf.writeln('*${settings.companyName}*');
    buf.writeln('${inv.typeArabic} رقم: ${inv.invoiceNumber}');
    buf.writeln('التاريخ: ${AppFormatters.dateFromIso(inv.date)}');
    if (inv.partyName != null) {
      buf.writeln('الجهة: ${inv.partyName}');
    }
    buf.writeln('------------------------');
    for (final item in inv.items) {
      buf.writeln(
        '• ${item.itemName} (${AppFormatters.qty(item.quantity)} × ${AppFormatters.money(item.unitPrice)}) = ${AppFormatters.money(item.lineTotal)}',
      );
    }
    buf.writeln('------------------------');
    buf.writeln('الضريبة: ${AppFormatters.money(inv.vatAmount, symbol: inv.currencyCode)}');
    buf.writeln('الإجمالي: ${AppFormatters.money(inv.totalAmount, symbol: inv.currencyCode)}');
    buf.writeln('المدفوع: ${AppFormatters.money(inv.paidAmount, symbol: inv.currencyCode)}');
    if (inv.remainingAmount > 0) {
      buf.writeln('المتبقي: ${AppFormatters.money(inv.remainingAmount, symbol: inv.currencyCode)}');
    }
    return buf.toString();
  }

  static String formatVoucherText(VoucherModel v, AppSettings settings) {
    final buf = StringBuffer();
    buf.writeln('*${settings.companyName}*');
    buf.writeln('${v.typeArabic} رقم: ${v.voucherNumber}');
    buf.writeln('التاريخ: ${AppFormatters.dateFromIso(v.date)}');
    if (v.partyName != null) buf.writeln('الجهة: ${v.partyName}');
    buf.writeln('المبلغ: ${AppFormatters.money(v.amount, symbol: v.currencyCode)}');
    buf.writeln('طريقة الدفع: ${v.paymentMethodArabic}');
    buf.writeln('البيان: ${v.description}');
    return buf.toString();
  }

  static String formatStatementText({
    required String title,
    required List<StatementRow> rows,
    required String symbol,
  }) {
    final buf = StringBuffer();
    buf.writeln('*$title*');
    buf.writeln('عدد الحركات: ${rows.length}');
    for (final r in rows.take(15)) {
      buf.writeln(
        '${AppFormatters.dateFromIso(r.date)} | ${r.description} | مدين: ${AppFormatters.money(r.debit)} | دائن: ${AppFormatters.money(r.credit)} | الرصيد: ${AppFormatters.money(r.runningBalance)}',
      );
    }
    if (rows.isNotEmpty) {
      buf.writeln('الرصيد النهائي: ${AppFormatters.money(rows.last.runningBalance, symbol: symbol)}');
    }
    return buf.toString();
  }

  // ===================== ANDROID BLUETOOTH THERMAL PRINTER =====================

  static bool get isBluetoothThermalSupported => Platform.isAndroid;

  static Future<bool> ensureBluetoothPermissions() async {
    if (!Platform.isAndroid) return false;
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();
    return statuses[Permission.bluetoothConnect]?.isGranted ?? true;
  }

  static Future<List<BluetoothInfo>> getPairedPrinters() async {
    if (!Platform.isAndroid) return [];
    final granted = await ensureBluetoothPermissions();
    if (!granted) return [];
    final enabled = await PrintBluetoothThermal.bluetoothEnabled;
    if (!enabled) return [];
    return PrintBluetoothThermal.pairedBluetooths;
  }

  static Future<bool> connectPrinter(String macAddress) async {
    if (!Platform.isAndroid) return false;
    await ensureBluetoothPermissions();
    final isConnected = await PrintBluetoothThermal.connectionStatus;
    if (isConnected) {
      await PrintBluetoothThermal.disconnect;
    }
    return PrintBluetoothThermal.connect(macPrinterAddress: macAddress);
  }

  static Future<bool> printInvoiceThermal({
    required InvoiceModel invoice,
    required AppSettings settings,
    String? macAddress,
  }) async {
    if (!Platform.isAndroid) return false;

    var connected = await PrintBluetoothThermal.connectionStatus;
    if (!connected && macAddress != null && macAddress.isNotEmpty) {
      connected = await connectPrinter(macAddress);
    }
    if (!connected) return false;

    final bytes = <int>[
      0x1B, 0x40, // ESC @ Initialize
      0x1B, 0x61, 0x01, // Center align
    ];
    bytes.addAll(utf8.encode('${settings.companyName}\n'));
    bytes.addAll(utf8.encode('${invoice.typeArabic} #${invoice.invoiceNumber}\n'));
    bytes.addAll(utf8.encode('Date: ${AppFormatters.dateFromIso(invoice.date)}\n'));
    bytes.addAll(utf8.encode('--------------------------------\n'));
    bytes.addAll([0x1B, 0x61, 0x00]); // Left align
    for (final item in invoice.items) {
      bytes.addAll(utf8.encode(
        '${item.itemName}\n  ${AppFormatters.qty(item.quantity)} x ${AppFormatters.money(item.unitPrice)} = ${AppFormatters.money(item.lineTotal)}\n',
      ));
    }
    bytes.addAll(utf8.encode('--------------------------------\n'));
    bytes.addAll(utf8.encode('VAT: ${AppFormatters.money(invoice.vatAmount)}\n'));
    bytes.addAll(utf8.encode('TOTAL: ${AppFormatters.money(invoice.totalAmount)} ${invoice.currencyCode}\n'));
    bytes.addAll(utf8.encode('PAID: ${AppFormatters.money(invoice.paidAmount)}\n'));
    bytes.addAll(utf8.encode('REMAINING: ${AppFormatters.money(invoice.remainingAmount)}\n'));
    bytes.addAll(utf8.encode('\n\n\n'));

    return PrintBluetoothThermal.writeBytes(bytes);
  }
}
