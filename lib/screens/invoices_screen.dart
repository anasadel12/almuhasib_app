import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../models/invoice_model.dart';
import '../providers/app_provider.dart';
import '../services/pdf_service.dart';
import '../services/share_bluetooth_service.dart';
import '../widgets/search_sort_bar.dart';
import '../widgets/share_options_sheet.dart';
import 'invoice_form_screen.dart';

class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String _filterType = 'all';
  String _sortBy = 'date_desc';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<InvoiceModel> _filtered(List<InvoiceModel> source) {
    final q = _query.trim().toLowerCase();
    final list = source.where((inv) {
      if (_filterType != 'all' && inv.type != _filterType) return false;
      if (q.isNotEmpty) {
        final matchNo = inv.invoiceNumber.toLowerCase().contains(q);
        final matchParty = (inv.partyName ?? '').toLowerCase().contains(q);
        final matchNotes = inv.notes.toLowerCase().contains(q);
        if (!matchNo && !matchParty && !matchNotes) return false;
      }
      return true;
    }).toList();

    list.sort((a, b) {
      switch (_sortBy) {
        case 'date_asc':
          return a.date.compareTo(b.date);
        case 'total_desc':
          return b.totalAmount.compareTo(a.totalAmount);
        case 'total_asc':
          return a.totalAmount.compareTo(b.totalAmount);
        default:
          return b.date.compareTo(a.date);
      }
    });
    return list;
  }

  Future<void> _openForm([String initialType = 'sale']) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InvoiceFormScreen(initialType: initialType),
      ),
    );
  }

  void _showInvoiceDetails(InvoiceModel inv, AppProvider provider) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.7,
          maxChildSize: 0.92,
          minChildSize: 0.45,
          expand: false,
          builder: (_, scrollController) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: ListView(
                controller: scrollController,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${inv.typeArabic} #${inv.invoiceNumber}',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            '${inv.partyName ?? 'عميل نقدي'} • ${AppFormatters.dateFromIso(inv.date)}',
                            style: const TextStyle(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.share, color: AppColors.primary),
                            tooltip: 'مشاركة / طباعة / بلوتوث',
                            onPressed: () {
                              Navigator.pop(ctx);
                              _shareInvoice(inv, provider);
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                            tooltip: 'حذف الفاتورة',
                            onPressed: () async {
                              final confirm = await showDialog<bool>(
                                context: context,
                                builder: (dCtx) => AlertDialog(
                                  title: const Text('تأكيد الحذف'),
                                  content: Text('هل تريد حذف ${inv.invoiceNumber} وعكس أثرها المخزني والمحاسبي؟'),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(dCtx, false),
                                      child: const Text('إلغاء'),
                                    ),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
                                      onPressed: () => Navigator.pop(dCtx, true),
                                      child: const Text('حذف'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirm == true && inv.id != null) {
                                await provider.deleteInvoice(inv.id!);
                                if (ctx.mounted) Navigator.pop(ctx);
                              }
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  ...inv.items.map((item) {
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(item.itemName, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        '${AppFormatters.qty(item.quantity)} × ${AppFormatters.money(item.unitPrice)} | ضريبة: ${AppFormatters.money(item.vatAmount)}',
                      ),
                      trailing: Text(
                        AppFormatters.money(item.lineTotal, symbol: inv.currencyCode),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    );
                  }),
                  const Divider(height: 20),
                  _detailRow('المجموع الفرعي', AppFormatters.money(inv.subtotal, symbol: inv.currencyCode)),
                  _detailRow('الخصم', AppFormatters.money(inv.discountAmount, symbol: inv.currencyCode)),
                  _detailRow('ضريبة القيمة المضافة', AppFormatters.money(inv.vatAmount, symbol: inv.currencyCode)),
                  _detailRow(
                    'الإجمالي النهائي',
                    AppFormatters.money(inv.totalAmount, symbol: inv.currencyCode),
                    bold: true,
                  ),
                  _detailRow('المدفوع', AppFormatters.money(inv.paidAmount, symbol: inv.currencyCode)),
                  _detailRow('المتبقي', AppFormatters.money(inv.remainingAmount, symbol: inv.currencyCode)),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _shareInvoice(inv, provider);
                    },
                    icon: const Icon(Icons.share),
                    label: const Text('طباعة PDF / مشاركة عبر البلوتوث أو واتساب'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _shareInvoice(InvoiceModel inv, AppProvider provider) {
    String? phone;
    if (inv.partyId != null) {
      final match = provider.parties.where((p) => p.id == inv.partyId);
      if (match.isNotEmpty) phone = match.first.phone;
    }

    ShareOptionsSheet.show(
      context,
      title: 'مشاركة ${inv.typeArabic} ${inv.invoiceNumber}',
      fileName: '${inv.invoiceNumber}.pdf',
      whatsappPhone: phone,
      buildPdf: () => PdfService.generateInvoicePdf(
        invoice: inv,
        settings: provider.settings,
      ),
      textSummary: ShareBluetoothService.formatInvoiceText(inv, provider.settings),
      onBluetoothThermalPrint: () => ShareBluetoothService.printInvoiceThermal(
        invoice: inv,
        settings: provider.settings,
        macAddress: provider.settings.printerMac,
      ),
    );
  }

  Widget _detailRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          Text(value, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.w600)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final items = _filtered(provider.invoices);

    return Scaffold(
      body: Column(
        children: [
          SearchSortBar(
            controller: _searchController,
            hintText: 'ابحث برقم الفاتورة أو العميل/المورد...',
            onSearchChanged: (val) => setState(() => _query = val),
            currentSort: _sortBy,
            onSortChanged: (val) => setState(() => _sortBy = val),
            sortOptions: const [
              SortOption('date_desc', 'الأحدث أولاً'),
              SortOption('date_asc', 'الأقدم أولاً'),
              SortOption('total_desc', 'الأعلى قيمة'),
              SortOption('total_asc', 'الأقل قيمة'),
            ],
            currentFilter: _filterType,
            onFilterChanged: (val) => setState(() => _filterType = val),
            filterOptions: const [
              FilterOption('all', 'الكل'),
              FilterOption('sale', 'مبيعات'),
              FilterOption('purchase', 'مشتريات'),
              FilterOption('sale_return', 'مرتجع مبيعات'),
              FilterOption('purchase_return', 'مرتجع مشتريات'),
            ],
          ),
          Expanded(
            child: items.isEmpty
                ? const Center(child: Text('لا توجد فواتير مطابقة للبحث'))
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final inv = items[index];
                      final isSale = inv.type == 'sale' || inv.type == 'purchase_return';
                      final color = isSale ? AppColors.success : AppColors.secondary;

                      return Card(
                        child: ListTile(
                          onTap: () => _showInvoiceDetails(inv, provider),
                          leading: CircleAvatar(
                            backgroundColor: color.withValues(alpha: 0.12),
                            child: Icon(
                              inv.type.startsWith('sale') ? Icons.point_of_sale : Icons.shopping_cart,
                              color: color,
                            ),
                          ),
                          title: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '${inv.invoiceNumber} • ${inv.partyName ?? 'نقدي'}',
                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                AppFormatters.money(inv.totalAmount, symbol: inv.currencyCode),
                                style: TextStyle(fontWeight: FontWeight.bold, color: color),
                              ),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('${inv.typeArabic} • ${inv.paymentMethodArabic}'),
                                Text(
                                  AppFormatters.dateFromIso(inv.date),
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.share_outlined),
                            onPressed: () => _shareInvoice(inv, provider),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: PopupMenuButton<String>(
        onSelected: _openForm,
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'sale', child: Text('فاتورة مبيعات جديدة')),
          PopupMenuItem(value: 'purchase', child: Text('فاتورة مشتريات جديدة')),
          PopupMenuItem(value: 'sale_return', child: Text('مرتجع مبيعات')),
          PopupMenuItem(value: 'purchase_return', child: Text('مرتجع مشتريات')),
        ],
        child: FloatingActionButton.extended(
          onPressed: null,
          icon: const Icon(Icons.add),
          label: const Text('فاتورة جديدة'),
        ),
      ),
    );
  }
}
