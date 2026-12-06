import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../models/account_party_model.dart';
import '../models/journal_voucher_model.dart';
import '../providers/app_provider.dart';
import '../services/pdf_service.dart';
import '../services/share_bluetooth_service.dart';
import '../widgets/search_sort_bar.dart';
import '../widgets/share_options_sheet.dart';
import 'statement_screen.dart';

class AccountingScreen extends StatefulWidget {
  const AccountingScreen({super.key});

  @override
  State<AccountingScreen> createState() => _AccountingScreenState();
}

class _AccountingScreenState extends State<AccountingScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _voucherSearchCtrl = TextEditingController();
  final TextEditingController _journalSearchCtrl = TextEditingController();
  final TextEditingController _accountSearchCtrl = TextEditingController();

  String _voucherQuery = '';
  String _voucherFilter = 'all';
  String _voucherSort = 'date_desc';

  String _journalQuery = '';
  String _journalFilter = 'all';
  String _journalSort = 'date_desc';

  String _accountQuery = '';
  String _accountSort = 'code_asc';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _voucherSearchCtrl.dispose();
    _journalSearchCtrl.dispose();
    _accountSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> showNewVoucherDialog(AppProvider provider, [String initialType = 'receipt']) async {
    if (provider.accounts.isEmpty || provider.cashAndBankAccounts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('جاري تحميل الحسابات، يرجى المحاولة بعد لحظة')),
      );
      return;
    }
    String type = initialType;
    int? partyId;
    int cashAccId = provider.cashAndBankAccounts.first.id!;
    int counterAccId = provider.accounts
        .firstWhere(
          (a) => a.code == (type == 'receipt' ? '1201' : '2101'),
          orElse: () => provider.accounts.first,
        )
        .id!;
    String currencyCode = provider.settings.defaultCurrencyCode;
    final matchedCurrency = provider.currencies.where((c) => c.code == currencyCode);
    double exchangeRate = matchedCurrency.isEmpty ? 1.0 : matchedCurrency.first.exchangeRate;
    String paymentMethod = 'cash';
    DateTime date = DateTime.now();
    final amountCtrl = TextEditingController();
    final descCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(type == 'receipt' ? 'سند قبض جديد' : 'سند صرف جديد'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    value: type,
                    decoration: const InputDecoration(labelText: 'نوع السند'),
                    items: const [
                      DropdownMenuItem(value: 'receipt', child: Text('سند قبض (وارد)')),
                      DropdownMenuItem(value: 'payment', child: Text('سند صرف (صادر)')),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setDlgState(() {
                        type = v;
                        counterAccId = provider.accounts
                            .firstWhere(
                              (a) => a.code == (v == 'receipt' ? '1201' : '2101'),
                              orElse: () => provider.accounts.first,
                            )
                            .id!;
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int?>(
                    value: partyId,
                    decoration: const InputDecoration(labelText: 'العميل / المورد (اختياري)'),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('بدون جهة (حساب عام/مصروف)')),
                      ...provider.parties.map(
                        (p) => DropdownMenuItem<int?>(value: p.id, child: Text('${p.name} (${p.typeArabic})')),
                      ),
                    ],
                    onChanged: (v) => setDlgState(() => partyId = v),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int>(
                    value: cashAccId,
                    decoration: const InputDecoration(labelText: 'حساب الصندوق / البنك'),
                    items: provider.cashAndBankAccounts
                        .map((a) => DropdownMenuItem(value: a.id!, child: Text('${a.code} - ${a.name}')))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDlgState(() => cashAccId = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int>(
                    value: counterAccId,
                    decoration: const InputDecoration(labelText: 'الحساب المقابل'),
                    items: provider.accounts
                        .map((a) => DropdownMenuItem(value: a.id!, child: Text('${a.code} - ${a.name}')))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDlgState(() => counterAccId = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: amountCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'المبلغ *'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: currencyCode,
                          decoration: const InputDecoration(labelText: 'العملة'),
                          items: provider.currencies
                              .map((c) => DropdownMenuItem(value: c.code, child: Text(c.code)))
                              .toList(),
                          onChanged: (v) {
                            if (v == null) return;
                            final cur = provider.currencies.firstWhere((c) => c.code == v);
                            setDlgState(() {
                              currencyCode = v;
                              exchangeRate = cur.exchangeRate;
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: paymentMethod,
                    decoration: const InputDecoration(labelText: 'طريقة الدفع'),
                    items: const [
                      DropdownMenuItem(value: 'cash', child: Text('نقدي')),
                      DropdownMenuItem(value: 'transfer', child: Text('حوالة بنكية')),
                      DropdownMenuItem(value: 'bank', child: Text('شيك')),
                    ],
                    onChanged: (v) {
                      if (v != null) setDlgState(() => paymentMethod = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: descCtrl,
                    decoration: const InputDecoration(labelText: 'البيان *'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () async {
                final amount = double.tryParse(amountCtrl.text) ?? 0;
                if (amount <= 0) return;
                try {
                  await provider.createVoucher(
                    type: type,
                    partyId: partyId,
                    cashAccountId: cashAccId,
                    counterAccountId: counterAccId,
                    amount: amount,
                    currencyCode: currencyCode,
                    exchangeRate: exchangeRate,
                    paymentMethod: paymentMethod,
                    date: date.toIso8601String(),
                    description: descCtrl.text.trim().isEmpty
                        ? (type == 'receipt' ? 'سند قبض' : 'سند صرف')
                        : descCtrl.text.trim(),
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
              child: const Text('ترحيل السند'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showNewJournalDialog(AppProvider provider) async {
    final descCtrl = TextEditingController();
    final date = DateTime.now();
    final rows = <_DraftJournalRow>[
      _DraftJournalRow(accountId: provider.accounts.first.id!),
      _DraftJournalRow(accountId: provider.accounts.length > 1 ? provider.accounts[1].id! : provider.accounts.first.id!),
    ];

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final totalDebit = rows.fold<double>(0, (s, r) => s + r.debit);
          final totalCredit = rows.fold<double>(0, (s, r) => s + r.credit);
          final balanced = (totalDebit - totalCredit).abs() < 0.01 && totalDebit > 0;

          return AlertDialog(
            title: const Text('تسجيل قيد يومية مزدوج'),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: descCtrl,
                      decoration: const InputDecoration(labelText: 'شرح القيد *'),
                    ),
                    const SizedBox(height: 10),
                    ...rows.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final row = entry.value;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<int>(
                                      value: row.accountId,
                                      isExpanded: true,
                                      decoration: const InputDecoration(labelText: 'الحساب', isDense: true),
                                      items: provider.accounts
                                          .map((a) => DropdownMenuItem(
                                                value: a.id!,
                                                child: Text('${a.code} - ${a.name}', overflow: TextOverflow.ellipsis),
                                              ))
                                          .toList(),
                                      onChanged: (v) {
                                        if (v != null) setDlgState(() => row.accountId = v);
                                      },
                                    ),
                                  ),
                                  if (rows.length > 2)
                                    IconButton(
                                      icon: const Icon(Icons.close, color: AppColors.danger),
                                      onPressed: () => setDlgState(() => rows.removeAt(idx)),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      initialValue: row.debit == 0 ? '' : row.debit.toString(),
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                      decoration: const InputDecoration(labelText: 'مدين', isDense: true),
                                      onChanged: (v) => setDlgState(() => row.debit = double.tryParse(v) ?? 0),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextFormField(
                                      initialValue: row.credit == 0 ? '' : row.credit.toString(),
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                      decoration: const InputDecoration(labelText: 'دائن', isDense: true),
                                      onChanged: (v) => setDlgState(() => row.credit = double.tryParse(v) ?? 0),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    TextButton.icon(
                      onPressed: () => setDlgState(
                        () => rows.add(_DraftJournalRow(accountId: provider.accounts.first.id!)),
                      ),
                      icon: const Icon(Icons.add),
                      label: const Text('إضافة سطر'),
                    ),
                    const Divider(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('المدين: ${AppFormatters.money(totalDebit)}'),
                        Text('الدائن: ${AppFormatters.money(totalCredit)}'),
                        Chip(
                          label: Text(balanced ? 'متوازن' : 'غير متوازن'),
                          backgroundColor: (balanced ? AppColors.success : AppColors.danger).withValues(alpha: 0.15),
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
                onPressed: balanced
                    ? () async {
                        try {
                          await provider.createManualJournalEntry(
                            date: date.toIso8601String(),
                            description: descCtrl.text.trim().isEmpty ? 'قيد يومية يدوي' : descCtrl.text.trim(),
                            lines: rows
                                .map((r) => JournalLineModel(
                                      accountId: r.accountId,
                                      debit: r.debit,
                                      credit: r.credit,
                                      memo: descCtrl.text.trim(),
                                    ))
                                .toList(),
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                        } catch (e) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text('$e'), backgroundColor: AppColors.danger),
                            );
                          }
                        }
                      }
                    : null,
                child: const Text('ترحيل القيد'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showNewAccountDialog(AppProvider provider) async {
    final codeCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    String type = 'expense';
    String category = 'expense_general';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('إضافة حساب جديد'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'رمز الحساب *')),
              const SizedBox(height: 8),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'اسم الحساب *')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: type,
                decoration: const InputDecoration(labelText: 'نوع الحساب'),
                items: const [
                  DropdownMenuItem(value: 'asset', child: Text('أصول (صندوق/بنك/أصل)')),
                  DropdownMenuItem(value: 'liability', child: Text('التزامات')),
                  DropdownMenuItem(value: 'equity', child: Text('حقوق ملكية')),
                  DropdownMenuItem(value: 'revenue', child: Text('إيرادات')),
                  DropdownMenuItem(value: 'expense', child: Text('مصروفات')),
                ],
                onChanged: (v) {
                  if (v == null) return;
                  setDlgState(() {
                    type = v;
                    category = v == 'asset' ? 'cash' : (v == 'expense' ? 'expense_general' : 'other');
                  });
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () async {
                if (codeCtrl.text.trim().isEmpty || nameCtrl.text.trim().isEmpty) return;
                await provider.saveAccount(AccountModel(
                  code: codeCtrl.text.trim(),
                  name: nameCtrl.text.trim(),
                  type: type,
                  category: category,
                ));
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final symbol = provider.baseCurrency.symbol;

    final filteredVouchers = provider.vouchers.where((v) {
      if (_voucherFilter != 'all' && v.type != _voucherFilter) return false;
      final q = _voucherQuery.trim().toLowerCase();
      if (q.isNotEmpty) {
        return v.voucherNumber.toLowerCase().contains(q) ||
            v.description.toLowerCase().contains(q) ||
            (v.partyName ?? '').toLowerCase().contains(q);
      }
      return true;
    }).toList()
      ..sort((a, b) => _voucherSort == 'amount_desc'
          ? b.amount.compareTo(a.amount)
          : _voucherSort == 'date_asc'
              ? a.date.compareTo(b.date)
              : b.date.compareTo(a.date));

    final filteredEntries = provider.journalEntries.where((je) {
      if (_journalFilter != 'all' && je.sourceType != _journalFilter) return false;
      final q = _journalQuery.trim().toLowerCase();
      if (q.isNotEmpty) {
        return je.entryNumber.toLowerCase().contains(q) || je.description.toLowerCase().contains(q);
      }
      return true;
    }).toList()
      ..sort((a, b) => _journalSort == 'amount_desc'
          ? b.totalDebit.compareTo(a.totalDebit)
          : _journalSort == 'date_asc'
              ? a.date.compareTo(b.date)
              : b.date.compareTo(a.date));

    final filteredAccounts = provider.accounts.where((a) {
      final q = _accountQuery.trim().toLowerCase();
      if (q.isNotEmpty) {
        return a.name.toLowerCase().contains(q) || a.code.toLowerCase().contains(q);
      }
      return true;
    }).toList()
      ..sort((a, b) => _accountSort == 'balance_desc'
          ? b.balance.abs().compareTo(a.balance.abs())
          : a.code.compareTo(b.code));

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
                Tab(text: 'سندات القبض والصرف'),
                Tab(text: 'القيود اليومية'),
                Tab(text: 'الحسابات والنقدية'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // Tab 1: Vouchers
                Column(
                  children: [
                    SearchSortBar(
                      controller: _voucherSearchCtrl,
                      hintText: 'ابحث برقم السند أو البيان أو الجهة...',
                      onSearchChanged: (v) => setState(() => _voucherQuery = v),
                      currentSort: _voucherSort,
                      onSortChanged: (v) => setState(() => _voucherSort = v),
                      sortOptions: const [
                        SortOption('date_desc', 'الأحدث أولاً'),
                        SortOption('date_asc', 'الأقدم أولاً'),
                        SortOption('amount_desc', 'الأعلى مبلغاً'),
                      ],
                      currentFilter: _voucherFilter,
                      onFilterChanged: (v) => setState(() => _voucherFilter = v),
                      filterOptions: const [
                        FilterOption('all', 'الكل'),
                        FilterOption('receipt', 'سندات قبض'),
                        FilterOption('payment', 'سندات صرف'),
                      ],
                    ),
                    Expanded(
                      child: filteredVouchers.isEmpty
                          ? const Center(child: Text('لا توجد سندات مسجلة'))
                          : ListView.separated(
                              padding: const EdgeInsets.all(12),
                              itemCount: filteredVouchers.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final v = filteredVouchers[index];
                                final isReceipt = v.type == 'receipt';
                                return Card(
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      backgroundColor: (isReceipt ? AppColors.success : AppColors.danger)
                                          .withValues(alpha: 0.12),
                                      child: Icon(
                                        isReceipt ? Icons.arrow_downward : Icons.arrow_upward,
                                        color: isReceipt ? AppColors.success : AppColors.danger,
                                      ),
                                    ),
                                    title: Text('${v.voucherNumber} • ${v.typeArabic}'),
                                    subtitle: Text(
                                      '${v.partyName ?? v.counterAccountName ?? ''} • ${v.description}\n${AppFormatters.dateFromIso(v.date)}',
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          AppFormatters.money(v.amount, symbol: v.currencyCode),
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: isReceipt ? AppColors.success : AppColors.danger,
                                          ),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.share_outlined),
                                          onPressed: () {
                                            ShareOptionsSheet.show(
                                              context,
                                              title: 'مشاركة ${v.typeArabic}',
                                              fileName: '${v.voucherNumber}.pdf',
                                              buildPdf: () => PdfService.generateVoucherPdf(
                                                voucher: v,
                                                settings: provider.settings,
                                              ),
                                              textSummary: ShareBluetoothService.formatVoucherText(
                                                v,
                                                provider.settings,
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
                // Tab 2: Journal Entries
                Column(
                  children: [
                    SearchSortBar(
                      controller: _journalSearchCtrl,
                      hintText: 'ابحث برقم القيد أو الوصف...',
                      onSearchChanged: (v) => setState(() => _journalQuery = v),
                      currentSort: _journalSort,
                      onSortChanged: (v) => setState(() => _journalSort = v),
                      sortOptions: const [
                        SortOption('date_desc', 'الأحدث أولاً'),
                        SortOption('date_asc', 'الأقدم أولاً'),
                        SortOption('amount_desc', 'الأعلى قيمة'),
                      ],
                      currentFilter: _journalFilter,
                      onFilterChanged: (v) => setState(() => _journalFilter = v),
                      filterOptions: const [
                        FilterOption('all', 'الكل'),
                        FilterOption('manual', 'يدوي'),
                        FilterOption('invoice', 'فواتير'),
                        FilterOption('voucher', 'سندات'),
                      ],
                    ),
                    Expanded(
                      child: filteredEntries.isEmpty
                          ? const Center(child: Text('لا توجد قيود يومية'))
                          : ListView.separated(
                              padding: const EdgeInsets.all(12),
                              itemCount: filteredEntries.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final je = filteredEntries[index];
                                return Card(
                                  child: ExpansionTile(
                                    title: Text(
                                      '${je.entryNumber} • ${je.description}',
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                    ),
                                    subtitle: Text(
                                      '${je.sourceTypeArabic} • ${AppFormatters.dateFromIso(je.date)} • ${AppFormatters.money(je.totalDebit, symbol: symbol)}',
                                    ),
                                    children: [
                                      ...je.lines.map((line) => ListTile(
                                            dense: true,
                                            title: Text('${line.accountCode ?? ''} - ${line.accountName ?? ''}'),
                                            subtitle: line.partyName != null ? Text(line.partyName!) : null,
                                            trailing: Text(
                                              line.debit > 0
                                                  ? 'مدين: ${AppFormatters.money(line.debit)}'
                                                  : 'دائن: ${AppFormatters.money(line.credit)}',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: line.debit > 0 ? AppColors.success : AppColors.danger,
                                              ),
                                            ),
                                          )),
                                      if (je.sourceType == 'manual' && je.id != null)
                                        Align(
                                          alignment: AlignmentDirectional.centerEnd,
                                          child: TextButton.icon(
                                            onPressed: () => provider.deleteManualJournalEntry(je.id!),
                                            icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                                            label: const Text('حذف القيد', style: TextStyle(color: AppColors.danger)),
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
                // Tab 3: Accounts & Cash
                Column(
                  children: [
                    SearchSortBar(
                      controller: _accountSearchCtrl,
                      hintText: 'ابحث باسم الحساب أو الرمز...',
                      onSearchChanged: (v) => setState(() => _accountQuery = v),
                      currentSort: _accountSort,
                      onSortChanged: (v) => setState(() => _accountSort = v),
                      sortOptions: const [
                        SortOption('code_asc', 'حسب رقم الحساب'),
                        SortOption('balance_desc', 'حسب الرصيد'),
                      ],
                    ),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: filteredAccounts.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final acc = filteredAccounts[index];
                          return Card(
                            child: ListTile(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => StatementScreen(
                                      title: 'كشف حساب: ${acc.name}',
                                      subtitle: '${acc.code} (${acc.typeArabic})',
                                      loadRows: () => provider.engine.getAccountStatement(
                                        accountId: acc.id!,
                                        isDebitNormal: acc.isDebitNormal,
                                      ),
                                    ),
                                  ),
                                );
                              },
                              leading: CircleAvatar(
                                backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                                child: Text(
                                  acc.code,
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.primary),
                                ),
                              ),
                              title: Text(acc.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text(acc.typeArabic),
                              trailing: Text(
                                AppFormatters.money(acc.balance, symbol: symbol),
                                style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (_tabController.index == 0) {
            showNewVoucherDialog(provider);
          } else if (_tabController.index == 1) {
            _showNewJournalDialog(provider);
          } else {
            _showNewAccountDialog(provider);
          }
        },
        icon: const Icon(Icons.add),
        label: AnimatedBuilder(
          animation: _tabController,
          builder: (_, __) {
            if (_tabController.index == 0) return const Text('سند جديد');
            if (_tabController.index == 1) return const Text('قيد جديد');
            return const Text('حساب جديد');
          },
        ),
      ),
    );
  }
}

class _DraftJournalRow {
  int accountId;
  double debit = 0;
  double credit = 0;

  _DraftJournalRow({required this.accountId});
}
