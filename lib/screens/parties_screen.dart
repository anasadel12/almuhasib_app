import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../models/account_party_model.dart';
import '../providers/app_provider.dart';
import '../widgets/search_sort_bar.dart';
import 'statement_screen.dart';

class PartiesScreen extends StatefulWidget {
  const PartiesScreen({super.key});

  @override
  State<PartiesScreen> createState() => _PartiesScreenState();
}

class _PartiesScreenState extends State<PartiesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  String _filterType = 'all';
  String _sortBy = 'name_asc';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<PartyModel> _filtered(List<PartyModel> source) {
    final q = _query.trim().toLowerCase();
    final list = source.where((p) {
      if (_filterType != 'all' && p.type != _filterType && p.type != 'both') return false;
      if (q.isNotEmpty) {
        final match = p.name.toLowerCase().contains(q) ||
            p.phone.toLowerCase().contains(q) ||
            p.taxNumber.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();

    list.sort((a, b) {
      switch (_sortBy) {
        case 'balance_desc':
          return b.balance.abs().compareTo(a.balance.abs());
        case 'newest':
          return (b.id ?? 0).compareTo(a.id ?? 0);
        default:
          return a.name.compareTo(b.name);
      }
    });
    return list;
  }

  Future<void> _showPartyDialog(AppProvider provider, [PartyModel? existing]) async {
    String type = existing?.type ?? 'customer';
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final addrCtrl = TextEditingController(text: existing?.address ?? '');
    final taxCtrl = TextEditingController(text: existing?.taxNumber ?? '');
    final limitCtrl = TextEditingController(text: (existing?.creditLimit ?? 0).toString());
    final openingCtrl = TextEditingController(text: (existing?.openingBalance ?? 0).toString());
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(existing == null ? 'إضافة عميل / مورد' : 'تعديل بيانات الجهة'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    value: type,
                    decoration: const InputDecoration(labelText: 'التصنيف'),
                    items: const [
                      DropdownMenuItem(value: 'customer', child: Text('عميل')),
                      DropdownMenuItem(value: 'supplier', child: Text('مورد')),
                      DropdownMenuItem(value: 'both', child: Text('عميل ومورد')),
                    ],
                    onChanged: (v) {
                      if (v != null) setDlgState(() => type = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'الاسم *'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'رقم الهاتف / الواتساب'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: addrCtrl,
                    decoration: const InputDecoration(labelText: 'العنوان'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: taxCtrl,
                    decoration: const InputDecoration(labelText: 'الرقم الضريبي'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: limitCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'الحد الائتماني'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: openingCtrl,
                          enabled: existing == null,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'الرصيد الافتتاحي'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(labelText: 'ملاحظات'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            ElevatedButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final model = PartyModel(
                  id: existing?.id,
                  type: type,
                  name: nameCtrl.text.trim(),
                  phone: phoneCtrl.text.trim(),
                  address: addrCtrl.text.trim(),
                  taxNumber: taxCtrl.text.trim(),
                  creditLimit: double.tryParse(limitCtrl.text) ?? 0,
                  openingBalance: existing?.openingBalance ?? (double.tryParse(openingCtrl.text) ?? 0),
                  notes: notesCtrl.text.trim(),
                  createdAt: existing?.createdAt ?? DateTime.now().toIso8601String(),
                );
                await provider.saveParty(model);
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
    final list = _filtered(provider.parties);
    final symbol = provider.baseCurrency.symbol;

    return Scaffold(
      body: Column(
        children: [
          SearchSortBar(
            controller: _searchController,
            hintText: 'ابحث باسم العميل/المورد أو الهاتف...',
            onSearchChanged: (v) => setState(() => _query = v),
            currentSort: _sortBy,
            onSortChanged: (v) => setState(() => _sortBy = v),
            sortOptions: const [
              SortOption('name_asc', 'الاسم (أ-ي)'),
              SortOption('balance_desc', 'الأكبر رصيداً'),
              SortOption('newest', 'الأحدث إضافة'),
            ],
            currentFilter: _filterType,
            onFilterChanged: (v) => setState(() => _filterType = v),
            filterOptions: const [
              FilterOption('all', 'الكل'),
              FilterOption('customer', 'العملاء'),
              FilterOption('supplier', 'الموردين'),
            ],
          ),
          Expanded(
            child: list.isEmpty
                ? const Center(child: Text('لا يوجد عملاء أو موردون مسجلون'))
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final party = list[index];
                      final bal = party.balance;
                      final balLabel = bal > 0
                          ? 'مدين (لنا): ${AppFormatters.money(bal, symbol: symbol)}'
                          : bal < 0
                              ? 'دائن (علينا): ${AppFormatters.money(bal.abs(), symbol: symbol)}'
                              : 'متزن: ${AppFormatters.money(0, symbol: symbol)}';

                      return Card(
                        child: ListTile(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => StatementScreen(
                                  title: 'كشف حساب: ${party.name}',
                                  subtitle: party.typeArabic,
                                  whatsappPhone: party.phone,
                                  loadRows: () => provider.engine.getPartyStatement(party.id!),
                                ),
                              ),
                            );
                          },
                          leading: CircleAvatar(
                            backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                            child: Icon(
                              party.type == 'supplier' ? Icons.local_shipping : Icons.person,
                              color: AppColors.primary,
                            ),
                          ),
                          title: Text(party.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${party.typeArabic}${party.phone.isNotEmpty ? ' • ${party.phone}' : ''}'),
                              Text(
                                balLabel,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: bal > 0
                                      ? AppColors.success
                                      : bal < 0
                                          ? AppColors.danger
                                          : AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () => _showPartyDialog(provider, party),
                              ),
                              IconButton(
                                icon: const Icon(Icons.receipt_long_outlined, color: AppColors.primary),
                                tooltip: 'كشف حساب',
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => StatementScreen(
                                        title: 'كشف حساب: ${party.name}',
                                        subtitle: party.typeArabic,
                                        whatsappPhone: party.phone,
                                        loadRows: () => provider.engine.getPartyStatement(party.id!),
                                      ),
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showPartyDialog(provider),
        icon: const Icon(Icons.person_add),
        label: const Text('إضافة جهة'),
      ),
    );
  }
}
