import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../models/report_models.dart';
import '../providers/app_provider.dart';
import '../services/backup_export_service.dart';
import '../services/pdf_service.dart';
import '../widgets/share_options_sheet.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTime? _fromDate;
  DateTime? _toDate;
  FinancialSummary? _customSummary;
  bool _loading = false;

  Future<void> _loadFilteredSummary(AppProvider provider) async {
    setState(() => _loading = true);
    try {
      _customSummary = await provider.engine.buildFinancialSummary(
        fromDate: _fromDate,
        toDate: _toDate,
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final summary = _customSummary ?? provider.summary;
    final symbol = provider.baseCurrency.symbol;

    if (summary == null || _loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final totalTbDebit = summary.trialBalance.fold<double>(0, (s, r) => s + r.totalDebit);
    final totalTbCredit = summary.trialBalance.fold<double>(0, (s, r) => s + r.totalCredit);
    final totalNetDebit = summary.trialBalance.fold<double>(0, (s, r) => s + r.netDebit);
    final totalNetCredit = summary.trialBalance.fold<double>(0, (s, r) => s + r.netCredit);

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.date_range, size: 18),
                    label: Text(_fromDate == null ? 'من تاريخ: الكل' : 'من: ${AppFormatters.date(_fromDate!)}'),
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _fromDate ?? DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (d != null) {
                        _fromDate = d;
                        await _loadFilteredSummary(provider);
                      }
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.date_range, size: 18),
                    label: Text(_toDate == null ? 'إلى تاريخ: الآن' : 'إلى: ${AppFormatters.date(_toDate!)}'),
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _toDate ?? DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (d != null) {
                        _toDate = d;
                        await _loadFilteredSummary(provider);
                      }
                    },
                  ),
                  if (_fromDate != null || _toDate != null)
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _fromDate = null;
                          _toDate = null;
                          _customSummary = null;
                        });
                      },
                      child: const Text('إعادة ضبط'),
                    ),
                  ElevatedButton.icon(
                    onPressed: () {
                      ShareOptionsSheet.show(
                        context,
                        title: 'مشاركة التقارير التجميعية',
                        fileName: 'trial_balance_${DateTime.now().millisecondsSinceEpoch}.pdf',
                        buildPdf: () => PdfService.generateTrialBalancePdf(
                          summary: summary,
                          currencySymbol: symbol,
                          settings: provider.settings,
                        ),
                        textSummary:
                            'ملخص ${provider.settings.companyName}\nصافي المبيعات: ${AppFormatters.money(summary.netSales, symbol: symbol)}\nصافي المشتريات: ${AppFormatters.money(summary.netPurchases, symbol: symbol)}\nصافي الربح: ${AppFormatters.money(summary.netProfit, symbol: symbol)}',
                      );
                    },
                    icon: const Icon(Icons.picture_as_pdf),
                    label: const Text('تصدير PDF / مشاركة'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final path = await BackupExportService.exportExcelReport(
                        invoices: provider.invoices,
                        items: provider.items,
                        parties: provider.parties,
                        summary: summary,
                      );
                      messenger.showSnackBar(
                        SnackBar(content: Text('تم تصدير تقرير Excel إلى: $path')),
                      );
                    },
                    icon: const Icon(Icons.table_chart_outlined),
                    label: const Text('تصدير Excel'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '1. قائمة الدخل (الأرباح والخسائر التجميعية)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary),
                  ),
                  const Divider(),
                  _reportRow('إجمالي المبيعات', AppFormatters.money(summary.totalSales, symbol: symbol)),
                  _reportRow('(-) مردودات المبيعات', AppFormatters.money(summary.totalSalesReturns, symbol: symbol)),
                  _reportRow('صافي المبيعات', AppFormatters.money(summary.netSales, symbol: symbol), bold: true),
                  _reportRow('(+) إيرادات أخرى', AppFormatters.money(summary.otherRevenue, symbol: symbol)),
                  const Divider(),
                  _reportRow('إجمالي المشتريات', AppFormatters.money(summary.totalPurchases, symbol: symbol)),
                  _reportRow('(-) مردودات المشتريات', AppFormatters.money(summary.totalPurchaseReturns, symbol: symbol)),
                  _reportRow('صافي المشتريات', AppFormatters.money(summary.netPurchases, symbol: symbol), bold: true),
                  _reportRow('المصروفات التشغيلية والعمومية', AppFormatters.money(summary.totalExpenses, symbol: symbol)),
                  const Divider(),
                  _reportRow(
                    'صافي الربح / الخسارة',
                    AppFormatters.money(summary.netProfit, symbol: symbol),
                    bold: true,
                    color: summary.netProfit >= 0 ? AppColors.success : AppColors.danger,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '2. ملخص ضريبة القيمة المضافة (VAT)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary),
                  ),
                  const Divider(),
                  _reportRow('ضريبة المخرجات (المبيعات)', AppFormatters.money(summary.vatOutput, symbol: symbol)),
                  _reportRow('ضريبة المدخلات (المشتريات)', AppFormatters.money(summary.vatInput, symbol: symbol)),
                  _reportRow(
                    'صافي الضريبة المستحقة',
                    AppFormatters.money(summary.netVatPayable, symbol: symbol),
                    bold: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '3. ميزان المراجعة الآلي',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary),
                      ),
                      Chip(
                        label: Text(
                          (totalTbDebit - totalTbCredit).abs() < 0.05 ? 'متزن ✓' : 'غير متزن',
                        ),
                        backgroundColor: AppColors.success.withValues(alpha: 0.14),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (summary.trialBalance.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: Text('لا توجد حركات مالية بعد')),
                    )
                  else
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        columns: const [
                          DataColumn(label: Text('الرمز')),
                          DataColumn(label: Text('اسم الحساب')),
                          DataColumn(label: Text('مجموع مدين'), numeric: true),
                          DataColumn(label: Text('مجموع دائن'), numeric: true),
                          DataColumn(label: Text('رصيد مدين'), numeric: true),
                          DataColumn(label: Text('رصيد دائن'), numeric: true),
                        ],
                        rows: [
                          ...summary.trialBalance.map(
                            (r) => DataRow(cells: [
                              DataCell(Text(r.code)),
                              DataCell(Text(r.name)),
                              DataCell(Text(AppFormatters.money(r.totalDebit))),
                              DataCell(Text(AppFormatters.money(r.totalCredit))),
                              DataCell(Text(AppFormatters.money(r.netDebit))),
                              DataCell(Text(AppFormatters.money(r.netCredit))),
                            ]),
                          ),
                          DataRow(
                            color: WidgetStateProperty.all(AppColors.background),
                            cells: [
                              const DataCell(Text('—')),
                              const DataCell(Text('الإجمالي', style: TextStyle(fontWeight: FontWeight.bold))),
                              DataCell(Text(AppFormatters.money(totalTbDebit), style: const TextStyle(fontWeight: FontWeight.bold))),
                              DataCell(Text(AppFormatters.money(totalTbCredit), style: const TextStyle(fontWeight: FontWeight.bold))),
                              DataCell(Text(AppFormatters.money(totalNetDebit), style: const TextStyle(fontWeight: FontWeight.bold))),
                              DataCell(Text(AppFormatters.money(totalNetCredit), style: const TextStyle(fontWeight: FontWeight.bold))),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _reportRow(String label, String value, {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
