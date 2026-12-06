import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../models/report_models.dart';
import '../providers/app_provider.dart';
import '../services/pdf_service.dart';
import '../services/share_bluetooth_service.dart';
import '../widgets/share_options_sheet.dart';

class StatementScreen extends StatefulWidget {
  final String title;
  final String subtitle;
  final String? whatsappPhone;
  final Future<List<StatementRow>> Function() loadRows;

  const StatementScreen({
    super.key,
    required this.title,
    required this.subtitle,
    this.whatsappPhone,
    required this.loadRows,
  });

  @override
  State<StatementScreen> createState() => _StatementScreenState();
}

class _StatementScreenState extends State<StatementScreen> {
  late Future<List<StatementRow>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.loadRows();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final symbol = provider.baseCurrency.symbol;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          FutureBuilder<List<StatementRow>>(
            future: _future,
            builder: (context, snapshot) {
              final rows = snapshot.data ?? [];
              return IconButton(
                icon: const Icon(Icons.share),
                tooltip: 'مشاركة / طباعة كشف الحساب',
                onPressed: () {
                  ShareOptionsSheet.show(
                    context,
                    title: 'مشاركة ${widget.title}',
                    fileName: 'statement_${DateTime.now().millisecondsSinceEpoch}.pdf',
                    whatsappPhone: widget.whatsappPhone,
                    buildPdf: () => PdfService.generateStatementPdf(
                      title: widget.title,
                      subtitle: widget.subtitle,
                      rows: rows,
                      currencySymbol: symbol,
                      settings: provider.settings,
                    ),
                    textSummary: ShareBluetoothService.formatStatementText(
                      title: '${widget.title} (${widget.subtitle})',
                      rows: rows,
                      symbol: symbol,
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
      body: FutureBuilder<List<StatementRow>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('خطأ: ${snapshot.error}'));
          }
          final rows = snapshot.data ?? [];
          if (rows.isEmpty) {
            return const Center(child: Text('لا توجد حركات مالية مسجلة حتى الآن'));
          }

          final totalDebit = rows.fold<double>(0, (s, r) => s + r.debit);
          final totalCredit = rows.fold<double>(0, (s, r) => s + r.credit);
          final finalBalance = rows.last.runningBalance;

          return Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                color: Colors.white,
                child: Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceAround,
                  children: [
                    _summaryMetric('إجمالي المدين', AppFormatters.money(totalDebit, symbol: symbol), AppColors.primary),
                    _summaryMetric('إجمالي الدائن', AppFormatters.money(totalCredit, symbol: symbol), AppColors.secondary),
                    _summaryMetric(
                      'الرصيد النهائي',
                      AppFormatters.money(finalBalance, symbol: symbol),
                      finalBalance >= 0 ? AppColors.success : AppColors.danger,
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final r = rows[index];
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  r.entryNumber,
                                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary),
                                ),
                                Text(
                                  AppFormatters.dateFromIso(r.date),
                                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(r.description),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('مدين: ${AppFormatters.money(r.debit)}', style: const TextStyle(color: AppColors.success)),
                                Text('دائن: ${AppFormatters.money(r.credit)}', style: const TextStyle(color: AppColors.danger)),
                                Text(
                                  'الرصيد: ${AppFormatters.money(r.runningBalance, symbol: symbol)}',
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _summaryMetric(String label, String value, Color color) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 15)),
      ],
    );
  }
}
