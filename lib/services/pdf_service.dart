import 'dart:io';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../core/utils/formatters.dart';
import '../models/invoice_model.dart';
import '../models/journal_voucher_model.dart';
import '../models/report_models.dart';
import '../models/settings_model.dart';

class PdfService {
  static pw.Font? _cachedRegular;
  static pw.Font? _cachedBold;

  static Future<pw.ThemeData> _getArabicTheme() async {
    if (_cachedRegular != null && _cachedBold != null) {
      return pw.ThemeData.withFont(base: _cachedRegular!, bold: _cachedBold!);
    }

    // 1) Prefer bundled local offline font if available in assets/fonts/Cairo.ttf
    try {
      final fontData = await rootBundle.load('assets/fonts/Cairo.ttf');
      _cachedRegular = pw.Font.ttf(fontData);
      _cachedBold = _cachedRegular;
      return pw.ThemeData.withFont(base: _cachedRegular!, bold: _cachedBold!);
    } catch (_) {}

    // 2) Try Windows system font offline
    if (Platform.isWindows) {
      final arial = File(r'C:\Windows\Fonts\arial.ttf');
      final arialBold = File(r'C:\Windows\Fonts\arialbd.ttf');
      if (await arial.exists()) {
        final bytes = await arial.readAsBytes();
        _cachedRegular = pw.Font.ttf(bytes.buffer.asByteData());
        if (await arialBold.exists()) {
          final bBytes = await arialBold.readAsBytes();
          _cachedBold = pw.Font.ttf(bBytes.buffer.asByteData());
        } else {
          _cachedBold = _cachedRegular;
        }
        return pw.ThemeData.withFont(base: _cachedRegular!, bold: _cachedBold!);
      }
    }

    // 3) Fallback to PdfGoogleFonts (cached automatically once loaded online)
    try {
      _cachedRegular = await PdfGoogleFonts.cairoRegular();
      _cachedBold = await PdfGoogleFonts.cairoBold();
      return pw.ThemeData.withFont(base: _cachedRegular!, bold: _cachedBold!);
    } catch (_) {
      return pw.ThemeData.base();
    }
  }

  static Future<pw.MemoryImage?> _loadLogo(AppSettings settings) async {
    try {
      if (settings.logoPath.isNotEmpty) {
        final customFile = File(settings.logoPath);
        if (await customFile.exists()) {
          return pw.MemoryImage(await customFile.readAsBytes());
        }
      }
      final assetBytes = await rootBundle.load('assets/images/default_logo.png');
      return pw.MemoryImage(assetBytes.buffer.asUint8List());
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List> generateInvoicePdf({
    required InvoiceModel invoice,
    required AppSettings settings,
  }) async {
    final theme = await _getArabicTheme();
    final logo = await _loadLogo(settings);
    final pdf = pw.Document(theme: theme);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          _buildCompanyHeader(settings, invoice.typeArabic, invoice.invoiceNumber, logo),
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('الطرف: ${invoice.partyName ?? 'عميل نقدي'}'),
                    pw.Text('طريقة الدفع: ${invoice.paymentMethodArabic}'),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('التاريخ: ${AppFormatters.dateFromIso(invoice.date)}'),
                    pw.Text('العملة: ${invoice.currencyCode}'),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          pw.TableHelper.fromTextArray(
            headers: ['الإجمالي', 'الضريبة', 'الخصم', 'السعر', 'الكمية', 'الصنف'],
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0F4C5C)),
            cellAlignment: pw.Alignment.center,
            data: invoice.items.map((item) {
              return [
                AppFormatters.money(item.lineTotal),
                AppFormatters.money(item.vatAmount),
                AppFormatters.money(item.discount),
                AppFormatters.money(item.unitPrice),
                AppFormatters.qty(item.quantity),
                item.itemName,
              ];
            }).toList(),
          ),
          pw.SizedBox(height: 16),
          pw.Align(
            alignment: pw.Alignment.centerLeft,
            child: pw.Container(
              width: 240,
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                children: [
                  _totalRow('المجموع الفرعي', AppFormatters.money(invoice.subtotal, symbol: invoice.currencyCode)),
                  _totalRow('الخصم', AppFormatters.money(invoice.discountAmount, symbol: invoice.currencyCode)),
                  _totalRow('ضريبة القيمة المضافة', AppFormatters.money(invoice.vatAmount, symbol: invoice.currencyCode)),
                  pw.Divider(),
                  _totalRow(
                    'الإجمالي النهائي',
                    AppFormatters.money(invoice.totalAmount, symbol: invoice.currencyCode),
                    bold: true,
                  ),
                  _totalRow('المدفوع', AppFormatters.money(invoice.paidAmount, symbol: invoice.currencyCode)),
                  _totalRow('المتبقي', AppFormatters.money(invoice.remainingAmount, symbol: invoice.currencyCode)),
                ],
              ),
            ),
          ),
          if (invoice.notes.isNotEmpty) ...[
            pw.SizedBox(height: 14),
            pw.Text('ملاحظات: ${invoice.notes}'),
          ],
        ],
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> generateVoucherPdf({
    required VoucherModel voucher,
    required AppSettings settings,
  }) async {
    final theme = await _getArabicTheme();
    final logo = await _loadLogo(settings);
    final pdf = pw.Document(theme: theme);

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _buildCompanyHeader(settings, voucher.typeArabic, voucher.voucherNumber, logo),
            pw.SizedBox(height: 20),
            pw.Container(
              padding: const pw.EdgeInsets.all(16),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400),
                borderRadius: pw.BorderRadius.circular(8),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _totalRow('التاريخ', AppFormatters.dateFromIso(voucher.date)),
                  pw.SizedBox(height: 8),
                  _totalRow(
                    'المبلغ',
                    AppFormatters.money(voucher.amount, symbol: voucher.currencyCode),
                    bold: true,
                  ),
                  pw.SizedBox(height: 8),
                  _totalRow('الجهة', voucher.partyName ?? 'غير محدد'),
                  pw.SizedBox(height: 8),
                  _totalRow('الصندوق / البنك', voucher.cashAccountName ?? ''),
                  pw.SizedBox(height: 8),
                  _totalRow('الحساب المقابل', voucher.counterAccountName ?? ''),
                  pw.SizedBox(height: 8),
                  _totalRow('طريقة الدفع', voucher.paymentMethodArabic),
                  pw.Divider(height: 24),
                  pw.Text('البيان: ${voucher.description}'),
                ],
              ),
            ),
            pw.SizedBox(height: 40),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('توقيع المستلم: ___________________'),
                pw.Text('اعتماد المحاسب: ___________________'),
              ],
            ),
          ],
        ),
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> generateStatementPdf({
    required String title,
    required String subtitle,
    required List<StatementRow> rows,
    required String currencySymbol,
    required AppSettings settings,
  }) async {
    final theme = await _getArabicTheme();
    final logo = await _loadLogo(settings);
    final pdf = pw.Document(theme: theme);

    final totalDebit = rows.fold<double>(0, (s, r) => s + r.debit);
    final totalCredit = rows.fold<double>(0, (s, r) => s + r.credit);
    final finalBalance = rows.isEmpty ? 0.0 : rows.last.runningBalance;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(20),
        build: (context) => [
          _buildCompanyHeader(settings, title, subtitle, logo),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headers: ['الرصيد', 'دائن', 'مدين', 'البيان', 'رقم القيد', 'التاريخ'],
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10),
            headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0F4C5C)),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellAlignment: pw.Alignment.center,
            data: rows.map((r) {
              return [
                AppFormatters.money(r.runningBalance),
                AppFormatters.money(r.credit),
                AppFormatters.money(r.debit),
                r.description,
                r.entryNumber,
                AppFormatters.dateFromIso(r.date),
              ];
            }).toList(),
          ),
          pw.SizedBox(height: 14),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            color: PdfColors.grey100,
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                pw.Text('إجمالي المدين: ${AppFormatters.money(totalDebit, symbol: currencySymbol)}'),
                pw.Text('إجمالي الدائن: ${AppFormatters.money(totalCredit, symbol: currencySymbol)}'),
                pw.Text(
                  'الرصيد النهائي: ${AppFormatters.money(finalBalance, symbol: currencySymbol)}',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static Future<Uint8List> generateTrialBalancePdf({
    required FinancialSummary summary,
    required String currencySymbol,
    required AppSettings settings,
  }) async {
    final theme = await _getArabicTheme();
    final logo = await _loadLogo(settings);
    final pdf = pw.Document(theme: theme);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(20),
        build: (context) => [
          _buildCompanyHeader(
            settings,
            'ميزان المراجعة والتقارير التجميعية',
            AppFormatters.date(DateTime.now()),
            logo,
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: ['رصيد دائن', 'رصيد مدين', 'حركة دائنة', 'حركة مدينة', 'الحساب', 'الرمز'],
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10),
            headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0F4C5C)),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellAlignment: pw.Alignment.center,
            data: summary.trialBalance.map((row) {
              return [
                AppFormatters.money(row.netCredit),
                AppFormatters.money(row.netDebit),
                AppFormatters.money(row.totalCredit),
                AppFormatters.money(row.totalDebit),
                row.name,
                row.code,
              ];
            }).toList(),
          ),
          pw.SizedBox(height: 16),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300)),
            child: pw.Column(
              children: [
                _totalRow('صافي المبيعات', AppFormatters.money(summary.netSales, symbol: currencySymbol)),
                _totalRow('صافي المشتريات', AppFormatters.money(summary.netPurchases, symbol: currencySymbol)),
                _totalRow('إجمالي المصروفات', AppFormatters.money(summary.totalExpenses, symbol: currencySymbol)),
                _totalRow('صافي الربح / الخسارة', AppFormatters.money(summary.netProfit, symbol: currencySymbol), bold: true),
                _totalRow('صافي الضريبة المستحقة', AppFormatters.money(summary.netVatPayable, symbol: currencySymbol)),
              ],
            ),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  static Future<void> printOrPreview(Uint8List pdfBytes, String jobName) async {
    await Printing.layoutPdf(
      name: jobName,
      onLayout: (_) async => pdfBytes,
    );
  }

  static pw.Widget _buildCompanyHeader(
    AppSettings settings,
    String docTitle,
    String docRef,
    pw.MemoryImage? logo,
  ) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          children: [
            if (logo != null) ...[
              pw.ClipRRect(
                horizontalRadius: 6,
                verticalRadius: 6,
                child: pw.Image(logo, width: 46, height: 46, fit: pw.BoxFit.cover),
              ),
              pw.SizedBox(width: 10),
            ],
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  settings.companyName,
                  style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
                ),
                if (settings.taxNumber.isNotEmpty) pw.Text('الرقم الضريبي: ${settings.taxNumber}'),
                if (settings.phone.isNotEmpty) pw.Text('هاتف: ${settings.phone}'),
                if (settings.address.isNotEmpty) pw.Text(settings.address),
              ],
            ),
          ],
        ),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: pw.BoxDecoration(
            color: const PdfColor.fromInt(0xFF0F4C5C),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Column(
            children: [
              pw.Text(
                docTitle,
                style: pw.TextStyle(color: PdfColors.white, fontSize: 13, fontWeight: pw.FontWeight.bold),
              ),
              pw.Text(
                docRef,
                style: const pw.TextStyle(color: PdfColors.white, fontSize: 10),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _totalRow(String label, String value, {bool bold = false}) {
    final style = pw.TextStyle(
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      fontSize: bold ? 12 : 10,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(value, style: style),
          pw.Text(label, style: style),
        ],
      ),
    );
  }
}
