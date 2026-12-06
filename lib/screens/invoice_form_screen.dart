import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../models/inventory_model.dart';
import '../models/invoice_model.dart';
import '../providers/app_provider.dart';
import '../widgets/barcode_scanner_dialog.dart';

class _DraftLine {
  final ItemModel item;
  double quantity;
  double unitPrice;
  double discount;
  double vatRate;

  _DraftLine({
    required this.item,
    required this.quantity,
    required this.unitPrice,
    this.discount = 0,
    required this.vatRate,
  });

  double get netAmount => (quantity * unitPrice) - discount;
  double get vatAmount => AppFormatters.round2(netAmount * (vatRate / 100));
  double get total => AppFormatters.round2(netAmount + vatAmount);
}

class InvoiceFormScreen extends StatefulWidget {
  final String initialType;

  const InvoiceFormScreen({super.key, this.initialType = 'sale'});

  @override
  State<InvoiceFormScreen> createState() => _InvoiceFormScreenState();
}

class _InvoiceFormScreenState extends State<InvoiceFormScreen> {
  late String _type;
  int? _partyId;
  int? _cashAccountId;
  late String _currencyCode;
  double _exchangeRate = 1.0;
  String _paymentMethod = 'cash';
  DateTime _date = DateTime.now();

  final _discountController = TextEditingController(text: '0');
  final _paidController = TextEditingController(text: '0');
  final _notesController = TextEditingController();
  final _exchangeRateController = TextEditingController(text: '1.0');

  final List<_DraftLine> _lines = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
    final provider = context.read<AppProvider>();
    _currencyCode = provider.settings.defaultCurrencyCode;
    final curMatches = provider.currencies.where((c) => c.code == _currencyCode);
    _exchangeRate = curMatches.isEmpty ? 1.0 : curMatches.first.exchangeRate;
    _exchangeRateController.text = _exchangeRate.toString();
    if (provider.cashAndBankAccounts.isNotEmpty) {
      _cashAccountId = provider.cashAndBankAccounts.first.id;
    }
  }

  @override
  void dispose() {
    _discountController.dispose();
    _paidController.dispose();
    _notesController.dispose();
    _exchangeRateController.dispose();
    super.dispose();
  }

  double get _subtotal => AppFormatters.round2(
        _lines.fold<double>(0, (s, l) => s + l.netAmount),
      );

  double get _invoiceDiscount => double.tryParse(_discountController.text) ?? 0;

  double get _totalVat => AppFormatters.round2(
        _lines.fold<double>(0, (s, l) => s + l.vatAmount),
      );

  double get _grandTotal => AppFormatters.round2((_subtotal - _invoiceDiscount) + _totalVat);

  void _syncPaidIfCash() {
    if (_paymentMethod == 'cash' || _paymentMethod == 'bank') {
      _paidController.text = _grandTotal.toStringAsFixed(2);
    } else if (_paymentMethod == 'credit') {
      _paidController.text = '0.00';
    }
  }

  void _addItemToInvoice(ItemModel item, AppProvider provider) {
    final isSale = _type == 'sale' || _type == 'sale_return';
    final rawBasePrice = isSale ? item.salePrice : item.purchasePrice;
    final convertedPrice = _exchangeRate > 0
        ? AppFormatters.round2(rawBasePrice / _exchangeRate)
        : rawBasePrice;
    final vatRate = provider.settings.vatEnabled ? item.vatRate : 0.0;

    setState(() {
      final existingIdx = _lines.indexWhere((l) => l.item.id == item.id);
      if (existingIdx >= 0) {
        _lines[existingIdx].quantity += 1;
      } else {
        _lines.add(_DraftLine(
          item: item,
          quantity: 1,
          unitPrice: convertedPrice,
          vatRate: vatRate,
        ));
      }
      _syncPaidIfCash();
    });
  }

  Future<void> _pickItemDialog(AppProvider provider) async {
    String search = '';
    final picked = await showDialog<ItemModel>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlgState) {
            final filtered = provider.items.where((i) {
              if (search.isEmpty) return true;
              final q = search.toLowerCase();
              return i.name.toLowerCase().contains(q) ||
                  i.sku.toLowerCase().contains(q) ||
                  i.barcode.toLowerCase().contains(q);
            }).toList();

            return AlertDialog(
              title: const Text('اختيار صنف'),
              content: SizedBox(
                width: 420,
                height: 360,
                child: Column(
                  children: [
                    TextField(
                      decoration: const InputDecoration(
                        hintText: 'بحث بالاسم أو الباركود...',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (v) => setDlgState(() => search = v),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: filtered.isEmpty
                          ? const Center(child: Text('لا توجد أصناف'))
                          : ListView.builder(
                              itemCount: filtered.length,
                              itemBuilder: (_, idx) {
                                final item = filtered[idx];
                                return ListTile(
                                  title: Text(item.name),
                                  subtitle: Text('المتاح: ${AppFormatters.qty(item.stockQty)} ${item.unit}'),
                                  trailing: Text(AppFormatters.money(
                                    _type.startsWith('sale') ? item.salePrice : item.purchasePrice,
                                  )),
                                  onTap: () => Navigator.pop(ctx, item),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (picked != null) {
      _addItemToInvoice(picked, provider);
    }
  }

  Future<void> _scanAndAddItem(AppProvider provider) async {
    final code = await BarcodeScannerDialog.show(context);
    if (code == null || !mounted) return;
    final found = await provider.engine.findItemByBarcode(code);
    if (!mounted) return;
    if (found == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('لم يتم العثور على صنف بالباركود: $code')),
      );
      return;
    }
    _addItemToInvoice(found, provider);
  }

  Future<void> _saveInvoice(AppProvider provider) async {
    if (_lines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('يرجى إضافة صنف واحد على الأقل')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final paid = double.tryParse(_paidController.text) ?? 0;
      final invoiceItems = _lines
          .map((l) => InvoiceItemModel(
                itemId: l.item.id!,
                itemName: l.item.name,
                quantity: l.quantity,
                unitPrice: l.unitPrice,
                discount: l.discount,
                vatRate: l.vatRate,
                vatAmount: l.vatAmount,
                lineTotal: l.total,
              ))
          .toList();

      await provider.createInvoice(
        type: _type,
        partyId: _partyId,
        cashAccountId: _cashAccountId,
        currencyCode: _currencyCode,
        exchangeRate: _exchangeRate,
        items: invoiceItems,
        discountAmount: _invoiceDiscount,
        paidAmount: paid,
        paymentMethod: _paymentMethod,
        date: _date.toIso8601String(),
        notes: _notesController.text.trim(),
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حفظ الفاتورة وتحديث المخزون والقيود بنجاح')),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر الحفظ: $e'), backgroundColor: AppColors.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final parties = _type.startsWith('sale') ? provider.customers : provider.suppliers;

    return Scaffold(
      appBar: AppBar(
        title: const Text('إنشاء فاتورة جديدة'),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'مسح باركود',
            onPressed: () => _scanAndAddItem(provider),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  DropdownButtonFormField<String>(
                    value: _type,
                    decoration: const InputDecoration(labelText: 'نوع المستند'),
                    items: const [
                      DropdownMenuItem(value: 'sale', child: Text('فاتورة مبيعات')),
                      DropdownMenuItem(value: 'purchase', child: Text('فاتورة مشتريات')),
                      DropdownMenuItem(value: 'sale_return', child: Text('مرتجع مبيعات')),
                      DropdownMenuItem(value: 'purchase_return', child: Text('مرتجع مشتريات')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _type = val;
                          _partyId = null;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    value: _partyId,
                    decoration: InputDecoration(
                      labelText: _type.startsWith('sale') ? 'العميل (اختياري للنقدي)' : 'المورد',
                    ),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('نقدي مباشر (بدون جهة)')),
                      ...parties.map(
                        (p) => DropdownMenuItem<int?>(
                          value: p.id,
                          child: Text(p.name),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _partyId = v),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: provider.currencies.any((c) => c.code == _currencyCode)
                              ? _currencyCode
                              : null,
                          decoration: const InputDecoration(labelText: 'العملة'),
                          items: provider.currencies
                              .map((c) => DropdownMenuItem(
                                    value: c.code,
                                    child: Text('${c.code} (${c.symbol})'),
                                  ))
                              .toList(),
                          onChanged: (val) {
                            if (val == null) return;
                            final c = provider.currencies.firstWhere((e) => e.code == val);
                            setState(() {
                              _currencyCode = val;
                              _exchangeRate = c.exchangeRate;
                              _exchangeRateController.text = c.exchangeRate.toString();
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _exchangeRateController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'سعر الصرف'),
                          onChanged: (v) {
                            setState(() => _exchangeRate = double.tryParse(v) ?? 1.0);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _paymentMethod,
                          decoration: const InputDecoration(labelText: 'طريقة الدفع'),
                          items: const [
                            DropdownMenuItem(value: 'cash', child: Text('نقدي')),
                            DropdownMenuItem(value: 'bank', child: Text('بنكي / شبكة')),
                            DropdownMenuItem(value: 'credit', child: Text('آجل')),
                            DropdownMenuItem(value: 'partial', child: Text('دفع جزئي')),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setState(() {
                                _paymentMethod = val;
                                _syncPaidIfCash();
                              });
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.calendar_today, size: 18),
                          label: Text(AppFormatters.date(_date)),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _date,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2035),
                            );
                            if (picked != null) setState(() => _date = picked);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _pickItemDialog(provider),
                  icon: const Icon(Icons.add_shopping_cart),
                  label: const Text('إضافة صنف'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _scanAndAddItem(provider),
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('باركود'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ..._lines.asMap().entries.map((entry) {
            final idx = entry.key;
            final line = entry.value;
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            line.item.name,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                          onPressed: () {
                            setState(() {
                              _lines.removeAt(idx);
                              _syncPaidIfCash();
                            });
                          },
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            initialValue: line.quantity.toString(),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: 'الكمية', isDense: true),
                            onChanged: (v) {
                              setState(() {
                                line.quantity = double.tryParse(v) ?? 1;
                                _syncPaidIfCash();
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            initialValue: line.unitPrice.toStringAsFixed(2),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: 'السعر', isDense: true),
                            onChanged: (v) {
                              setState(() {
                                line.unitPrice = double.tryParse(v) ?? 0;
                                _syncPaidIfCash();
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            initialValue: line.vatRate.toString(),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: 'ضريبة %', isDense: true),
                            onChanged: (v) {
                              setState(() {
                                line.vatRate = double.tryParse(v) ?? 0;
                                _syncPaidIfCash();
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Text(
                        'الإجمالي: ${AppFormatters.money(line.total, symbol: _currencyCode)}',
                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _discountController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'خصم إضافي'),
                          onChanged: (_) => setState(_syncPaidIfCash),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _paidController,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'المبلغ المدفوع'),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (provider.cashAndBankAccounts.isNotEmpty)
                    DropdownButtonFormField<int>(
                      value: _cashAccountId,
                      decoration: const InputDecoration(labelText: 'حساب الصندوق / البنك'),
                      items: provider.cashAndBankAccounts
                          .map((a) => DropdownMenuItem(value: a.id, child: Text('${a.code} - ${a.name}')))
                          .toList(),
                      onChanged: (v) => setState(() => _cashAccountId = v),
                    ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _notesController,
                    decoration: const InputDecoration(labelText: 'ملاحظات'),
                  ),
                  const Divider(height: 22),
                  _totalRow('المجموع قبل الضريبة', AppFormatters.money(_subtotal, symbol: _currencyCode)),
                  _totalRow('إجمالي الضريبة', AppFormatters.money(_totalVat, symbol: _currencyCode)),
                  _totalRow(
                    'الإجمالي النهائي',
                    AppFormatters.money(_grandTotal, symbol: _currencyCode),
                    bold: true,
                  ),
                  if (_currencyCode != provider.settings.defaultCurrencyCode)
                    _totalRow(
                      'المعادل بالعملة الأساسية',
                      AppFormatters.money(_grandTotal * _exchangeRate, symbol: provider.baseCurrency.symbol),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _saving ? null : () => _saveInvoice(provider),
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.save),
            label: const Text('حفظ وترحيل الفاتورة'),
          ),
        ],
      ),
    );
  }

  Widget _totalRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          Text(
            value,
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.w600,
              fontSize: bold ? 16 : 14,
              color: bold ? AppColors.primary : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
