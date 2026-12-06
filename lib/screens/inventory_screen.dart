import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../models/inventory_model.dart';
import '../providers/app_provider.dart';
import '../widgets/barcode_scanner_dialog.dart';
import '../widgets/search_sort_bar.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String _filter = 'all';
  String _sortBy = 'name_asc';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  List<ItemModel> _filteredItems(List<ItemModel> source) {
    final q = _query.trim().toLowerCase();
    final list = source.where((item) {
      if (_filter == 'low' && !item.isLowStock) return false;
      if (_filter == 'out' && item.stockQty > 0) return false;
      if (q.isNotEmpty) {
        final match = item.name.toLowerCase().contains(q) ||
            item.sku.toLowerCase().contains(q) ||
            item.barcode.toLowerCase().contains(q) ||
            item.category.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();

    list.sort((a, b) {
      switch (_sortBy) {
        case 'stock_asc':
          return a.stockQty.compareTo(b.stockQty);
        case 'stock_desc':
          return b.stockQty.compareTo(a.stockQty);
        case 'price_desc':
          return b.salePrice.compareTo(a.salePrice);
        default:
          return a.name.compareTo(b.name);
      }
    });
    return list;
  }

  Future<void> _showItemDialog(AppProvider provider, [ItemModel? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final skuCtrl = TextEditingController(
      text: existing?.sku ?? 'SKU-${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}',
    );
    final barcodeCtrl = TextEditingController(text: existing?.barcode ?? '');
    final catCtrl = TextEditingController(text: existing?.category ?? 'عام');
    final unitCtrl = TextEditingController(text: existing?.unit ?? 'حبة');
    final purchaseCtrl = TextEditingController(text: (existing?.purchasePrice ?? 0).toString());
    final saleCtrl = TextEditingController(text: (existing?.salePrice ?? 0).toString());
    final vatCtrl = TextEditingController(
      text: (existing?.vatRate ?? provider.settings.defaultVatRate).toString(),
    );
    final stockCtrl = TextEditingController(text: (existing?.stockQty ?? 0).toString());
    final minCtrl = TextEditingController(text: (existing?.minStock ?? 5).toString());

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'إضافة صنف جديد' : 'تعديل الصنف'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'اسم الصنف *'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: skuCtrl,
                        decoration: const InputDecoration(labelText: 'رمز الصنف (SKU) *'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: barcodeCtrl,
                        decoration: InputDecoration(
                          labelText: 'الباركود',
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.qr_code_scanner),
                            onPressed: () async {
                              final code = await BarcodeScannerDialog.show(ctx);
                              if (code != null) barcodeCtrl.text = code;
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: catCtrl,
                        decoration: const InputDecoration(labelText: 'التصنيف'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: unitCtrl,
                        decoration: const InputDecoration(labelText: 'الوحدة'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: purchaseCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'سعر الشراء'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: saleCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'سعر البيع'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: stockCtrl,
                        enabled: existing == null,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'الرصيد الافتتاحي'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: minCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'حد التنبيه'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: vatCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'ضريبة %'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty || skuCtrl.text.trim().isEmpty) return;
              final model = ItemModel(
                id: existing?.id,
                sku: skuCtrl.text.trim(),
                barcode: barcodeCtrl.text.trim(),
                name: nameCtrl.text.trim(),
                category: catCtrl.text.trim().isEmpty ? 'عام' : catCtrl.text.trim(),
                unit: unitCtrl.text.trim().isEmpty ? 'حبة' : unitCtrl.text.trim(),
                purchasePrice: double.tryParse(purchaseCtrl.text) ?? 0,
                salePrice: double.tryParse(saleCtrl.text) ?? 0,
                vatRate: double.tryParse(vatCtrl.text) ?? 15,
                stockQty: existing?.stockQty ?? (double.tryParse(stockCtrl.text) ?? 0),
                minStock: double.tryParse(minCtrl.text) ?? 5,
                createdAt: existing?.createdAt ?? DateTime.now().toIso8601String(),
              );
              await provider.saveItem(model);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  Future<void> _showStockOpDialog(AppProvider provider, ItemModel item) async {
    String opType = 'stock_in';
    final qtyCtrl = TextEditingController();
    final notesCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text('عملية مخزنية - ${item.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('الرصيد الحالي: ${AppFormatters.qty(item.stockQty)} ${item.unit}'),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: opType,
                decoration: const InputDecoration(labelText: 'نوع العملية'),
                items: const [
                  DropdownMenuItem(value: 'stock_in', child: Text('توريد / إضافة مخزنية')),
                  DropdownMenuItem(value: 'stock_out', child: Text('صرف مخزني / تالف')),
                  DropdownMenuItem(value: 'adjustment', child: Text('تسوية جرد (تعيين الرصيد الفعلي)')),
                ],
                onChanged: (v) {
                  if (v != null) setDlgState(() => opType = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: qtyCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: opType == 'adjustment' ? 'الكمية الفعلية الجديدة' : 'الكمية',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(labelText: 'البيان / السبب'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () async {
                final q = double.tryParse(qtyCtrl.text);
                if (q == null) return;
                try {
                  await provider.recordStockOperation(
                    itemId: item.id!,
                    type: opType,
                    quantity: q,
                    notes: notesCtrl.text.trim(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(content: Text('$e'), backgroundColor: AppColors.danger),
                    );
                  }
                }
              },
              child: const Text('تنفيذ'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final items = _filteredItems(provider.items);
    final symbol = provider.baseCurrency.symbol;

    return Scaffold(
      body: Column(
        children: [
          Container(
            color: AppColors.surface,
            child: TabBar(
              controller: _tabController,
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.textSecondary,
              tabs: const [
                Tab(text: 'دليل الأصناف والمخزون'),
                Tab(text: 'حركة المخزون'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                Column(
                  children: [
                    SearchSortBar(
                      controller: _searchController,
                      hintText: 'ابحث بالاسم، SKU، الباركود، التصنيف...',
                      onSearchChanged: (v) => setState(() => _query = v),
                      currentSort: _sortBy,
                      onSortChanged: (v) => setState(() => _sortBy = v),
                      sortOptions: const [
                        SortOption('name_asc', 'الاسم (أ-ي)'),
                        SortOption('stock_asc', 'الأقل كمية'),
                        SortOption('stock_desc', 'الأكثر كمية'),
                        SortOption('price_desc', 'الأعلى سعراً'),
                      ],
                      currentFilter: _filter,
                      onFilterChanged: (v) => setState(() => _filter = v),
                      filterOptions: const [
                        FilterOption('all', 'الكل'),
                        FilterOption('low', 'قارب على النفاد'),
                        FilterOption('out', 'نافد'),
                      ],
                      trailingAction: IconButton(
                        icon: const Icon(Icons.qr_code_scanner, color: AppColors.primary),
                        tooltip: 'بحث بالباركود',
                        onPressed: () async {
                          final code = await BarcodeScannerDialog.show(context);
                          if (code != null) {
                            _searchController.text = code;
                            setState(() => _query = code);
                          }
                        },
                      ),
                    ),
                    Expanded(
                      child: items.isEmpty
                          ? const Center(child: Text('لا توجد أصناف مسجلة'))
                          : ListView.separated(
                              padding: const EdgeInsets.all(12),
                              itemCount: items.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final item = items[index];
                                return Card(
                                  child: ListTile(
                                    onTap: () => _showItemDialog(provider, item),
                                    leading: CircleAvatar(
                                      backgroundColor: item.isLowStock
                                          ? AppColors.warning.withValues(alpha: 0.15)
                                          : AppColors.primary.withValues(alpha: 0.1),
                                      child: Icon(
                                        Icons.inventory_2,
                                        color: item.isLowStock ? AppColors.warning : AppColors.primary,
                                      ),
                                    ),
                                    title: Text(
                                      item.name,
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                    subtitle: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('SKU: ${item.sku} • شراء: ${AppFormatters.money(item.purchasePrice)} • بيع: ${AppFormatters.money(item.salePrice, symbol: symbol)}'),
                                        Text(
                                          'الرصيد: ${AppFormatters.qty(item.stockQty)} ${item.unit}',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: item.isLowStock ? AppColors.danger : AppColors.success,
                                          ),
                                        ),
                                      ],
                                    ),
                                    trailing: IconButton(
                                      icon: const Icon(Icons.swap_vert_circle_outlined, color: AppColors.primary),
                                      tooltip: 'عملية مخزنية (توريد/صرف/جرد)',
                                      onPressed: () => _showStockOpDialog(provider, item),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
                provider.stockMovements.isEmpty
                    ? const Center(child: Text('لا توجد حركات مخزنية بعد'))
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: provider.stockMovements.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final m = provider.stockMovements[index];
                          final isIn = m.quantityChange >= 0;
                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: (isIn ? AppColors.success : AppColors.danger).withValues(alpha: 0.12),
                                child: Icon(
                                  isIn ? Icons.add_box : Icons.indeterminate_check_box,
                                  color: isIn ? AppColors.success : AppColors.danger,
                                ),
                              ),
                              title: Text('${m.itemName ?? ''} • ${m.typeArabic}'),
                              subtitle: Text(
                                '${m.referenceNumber} • ${AppFormatters.dateTimeFromIso(m.date)}\n${m.notes}',
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${isIn ? '+' : ''}${AppFormatters.qty(m.quantityChange)}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: isIn ? AppColors.success : AppColors.danger,
                                    ),
                                  ),
                                  Text(
                                    'الرصيد: ${AppFormatters.qty(m.balanceAfter)}',
                                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showItemDialog(provider),
        icon: const Icon(Icons.add),
        label: const Text('صنف جديد'),
      ),
    );
  }
}
