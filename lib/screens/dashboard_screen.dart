import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../providers/app_provider.dart';
import '../widgets/app_logo_widget.dart';

class DashboardScreen extends StatelessWidget {
  final ValueChanged<int> onNavigateTab;
  final VoidCallback onOpenNewSale;
  final VoidCallback onOpenNewPurchase;
  final VoidCallback onOpenNewVoucher;

  const DashboardScreen({
    super.key,
    required this.onNavigateTab,
    required this.onOpenNewSale,
    required this.onOpenNewPurchase,
    required this.onOpenNewVoucher,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final summary = provider.summary;
    final symbol = provider.baseCurrency.symbol;

    if (provider.isLoading && summary == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final netSales = summary?.netSales ?? 0;
    final netPurchases = summary?.netPurchases ?? 0;
    final cashBalance = summary?.cashAndBankBalance ?? 0;
    final receivables = summary?.receivablesBalance ?? 0;
    final payables = summary?.payablesBalance ?? 0;
    final netProfit = summary?.netProfit ?? 0;
    final invValue = summary?.inventoryValue ?? 0;
    final lowStockCount = summary?.lowStockCount ?? 0;
    final expenses = summary?.totalExpenses ?? 0;

    return RefreshIndicator(
      onRefresh: provider.refreshAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primary, AppColors.primaryLight],
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppLogoWidget(
                      logoPath: provider.settings.logoPath,
                      size: 46,
                      borderRadius: 10,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            provider.settings.appTitle,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            provider.settings.companyName,
                            style: const TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'صافي الربح التقديري: ${AppFormatters.money(netProfit, symbol: symbol)}',
                  style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _QuickActionChip(
                      icon: Icons.point_of_sale,
                      label: 'فاتورة مبيعات',
                      onTap: onOpenNewSale,
                    ),
                    _QuickActionChip(
                      icon: Icons.shopping_cart,
                      label: 'فاتورة مشتريات',
                      onTap: onOpenNewPurchase,
                    ),
                    _QuickActionChip(
                      icon: Icons.receipt_long,
                      label: 'سند قبض / صرف',
                      onTap: onOpenNewVoucher,
                    ),
                    _QuickActionChip(
                      icon: Icons.analytics_outlined,
                      label: 'التقارير التجميعية',
                      onTap: () => onNavigateTab(5),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final crossAxisCount = constraints.maxWidth >= 900
                  ? 4
                  : constraints.maxWidth >= 560
                      ? 3
                      : 2;
              return GridView.count(
                crossAxisCount: crossAxisCount,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.55,
                children: [
                  _KpiCard(
                    title: 'صافي المبيعات',
                    value: AppFormatters.money(netSales, symbol: symbol),
                    icon: Icons.trending_up,
                    color: AppColors.success,
                    onTap: () => onNavigateTab(1),
                  ),
                  _KpiCard(
                    title: 'صافي المشتريات',
                    value: AppFormatters.money(netPurchases, symbol: symbol),
                    icon: Icons.shopping_bag_outlined,
                    color: AppColors.secondary,
                    onTap: () => onNavigateTab(1),
                  ),
                  _KpiCard(
                    title: 'النقدية والبنك',
                    value: AppFormatters.money(cashBalance, symbol: symbol),
                    icon: Icons.account_balance_wallet_outlined,
                    color: AppColors.primary,
                    onTap: () => onNavigateTab(4),
                  ),
                  _KpiCard(
                    title: 'ذمم العملاء (لنا)',
                    value: AppFormatters.money(receivables, symbol: symbol),
                    icon: Icons.people_outline,
                    color: AppColors.accent,
                    onTap: () => onNavigateTab(3),
                  ),
                  _KpiCard(
                    title: 'ذمم الموردين (علينا)',
                    value: AppFormatters.money(payables, symbol: symbol),
                    icon: Icons.local_shipping_outlined,
                    color: AppColors.warning,
                    onTap: () => onNavigateTab(3),
                  ),
                  _KpiCard(
                    title: 'قيمة المخزون',
                    value: AppFormatters.money(invValue, symbol: symbol),
                    icon: Icons.inventory_2_outlined,
                    color: const Color(0xFF6366F1),
                    onTap: () => onNavigateTab(2),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'ملخص الأداء المالي',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 170,
                    child: CustomPaint(
                      painter: _ComparisonBarPainter(
                        bars: [
                          _BarDatum('المبيعات', netSales, AppColors.success),
                          _BarDatum('المشتريات', netPurchases, AppColors.secondary),
                          _BarDatum('المصروفات', expenses, AppColors.danger),
                          _BarDatum('صافي الربح', math.max(0, netProfit), AppColors.primary),
                        ],
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (lowStockCount > 0)
            Card(
              color: const Color(0xFFFFFBEB),
              child: ListTile(
                leading: const Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 30),
                title: Text('تنبيه نقص المخزون ($lowStockCount أصناف)'),
                subtitle: const Text('يوجد أصناف وصلت إلى حد إعادة الطلب أو أقل'),
                trailing: TextButton(
                  onPressed: () => onNavigateTab(2),
                  child: const Text('عرض المخزون'),
                ),
              ),
            ),
          const SizedBox(height: 10),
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
                        'أحدث الفواتير',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      TextButton(
                        onPressed: () => onNavigateTab(1),
                        child: const Text('عرض الكل'),
                      ),
                    ],
                  ),
                  if (provider.invoices.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(child: Text('لا توجد فواتير مسجلة بعد')),
                    )
                  else
                    ...provider.invoices.take(5).map((inv) {
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                          child: Icon(
                            inv.type.startsWith('sale') ? Icons.call_made : Icons.call_received,
                            color: AppColors.primary,
                            size: 18,
                          ),
                        ),
                        title: Text('${inv.typeArabic} - ${inv.invoiceNumber}'),
                        subtitle: Text('${inv.partyName ?? 'عميل نقدي'} • ${AppFormatters.dateFromIso(inv.date)}'),
                        trailing: Text(
                          AppFormatters.money(inv.totalAmount, symbol: inv.currencyCode),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Center(
            child: Text(
              'تطوير المهندس أنس عادل',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 17),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _KpiCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(icon, color: color, size: 20),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BarDatum {
  final String label;
  final double value;
  final Color color;

  const _BarDatum(this.label, this.value, this.color);
}

class _ComparisonBarPainter extends CustomPainter {
  final List<_BarDatum> bars;

  _ComparisonBarPainter({required this.bars});

  @override
  void paint(Canvas canvas, Size size) {
    final maxVal = bars.fold<double>(1, (m, b) => math.max(m, b.value));
    final chartHeight = size.height - 34;
    final slotWidth = size.width / bars.length;
    final barWidth = math.min(44.0, slotWidth * 0.45);

    final basePaint = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, chartHeight), Offset(size.width, chartHeight), basePaint);

    for (var i = 0; i < bars.length; i++) {
      final b = bars[i];
      final ratio = (b.value / maxVal).clamp(0.0, 1.0);
      final barHeight = math.max(4.0, ratio * (chartHeight - 24));
      final left = i * slotWidth + (slotWidth - barWidth) / 2;
      final top = chartHeight - barHeight;

      final paint = Paint()..color = b.color;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(left, top, barWidth, barHeight),
          topLeft: const Radius.circular(6),
          topRight: const Radius.circular(6),
        ),
        paint,
      );

      final labelPainter = TextPainter(
        text: TextSpan(
          text: b.label,
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
        ),
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: slotWidth);
      labelPainter.paint(
        canvas,
        Offset(i * slotWidth + (slotWidth - labelPainter.width) / 2, chartHeight + 6),
      );

      final valPainter = TextPainter(
        text: TextSpan(
          text: AppFormatters.qty(b.value),
          style: TextStyle(color: b.color, fontSize: 10, fontWeight: FontWeight.bold),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: slotWidth);
      valPainter.paint(
        canvas,
        Offset(i * slotWidth + (slotWidth - valPainter.width) / 2, top - 16),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ComparisonBarPainter oldDelegate) => true;
}
