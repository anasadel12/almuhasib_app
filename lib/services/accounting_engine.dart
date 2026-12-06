import 'package:sqflite_sqlcipher/sqflite.dart' as sqflite;

import '../core/utils/formatters.dart';
import '../database/database_helper.dart';
import '../models/account_party_model.dart';
import '../models/inventory_model.dart';
import '../models/invoice_model.dart';
import '../models/journal_voucher_model.dart';
import '../models/report_models.dart';
import '../models/settings_model.dart';

class AccountingEngine {
  final DatabaseHelper _dbHelper;

  AccountingEngine({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<sqflite.Database> get _db => _dbHelper.database;

  Future<int> _getAccountIdByCode(sqflite.Transaction txn, String code) async {
    final rows = await txn.query(
      'accounts',
      columns: ['id'],
      where: 'code = ?',
      whereArgs: [code],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw Exception('الحساب المحاسبي رقم $code غير موجود في شجرة الحسابات');
    }
    return rows.first['id'] as int;
  }

  Future<String> _nextNumber(
    sqflite.DatabaseExecutor db,
    String table,
    String column,
    String prefix,
  ) async {
    final rows = await db.rawQuery('SELECT COUNT(*) AS cnt FROM $table');
    final count = (rows.first['cnt'] as int? ?? 0) + 1;
    final seq = count.toString().padLeft(4, '0');
    final suffix = DateTime.now().millisecondsSinceEpoch.toString().substring(9);
    return '$prefix-$seq-$suffix';
  }

  Future<int> _insertJournalEntryTxn(
    sqflite.Transaction txn, {
    required String date,
    required String description,
    required String sourceType,
    int? sourceId,
    required List<JournalLineModel> lines,
  }) async {
    final validLines = lines.where((l) => l.debit > 0.0001 || l.credit > 0.0001).toList();
    if (validLines.length < 2) {
      throw Exception('يجب أن يحتوي القيد المحاسبي على طرفين على الأقل');
    }

    final totalDebit = AppFormatters.round2(
      validLines.fold<double>(0, (sum, l) => sum + l.debit),
    );
    final totalCredit = AppFormatters.round2(
      validLines.fold<double>(0, (sum, l) => sum + l.credit),
    );

    if ((totalDebit - totalCredit).abs() > 0.02) {
      throw Exception(
        'القيد غير متوازن: المدين ($totalDebit) لا يساوي الدائن ($totalCredit)',
      );
    }

    final entryNumber = await _nextNumber(txn, 'journal_entries', 'entry_number', 'JE');
    final entryId = await txn.insert('journal_entries', {
      'entry_number': entryNumber,
      'date': date,
      'description': description,
      'source_type': sourceType,
      'source_id': sourceId,
      'total_debit': totalDebit,
      'total_credit': totalCredit,
      'created_at': DateTime.now().toIso8601String(),
    });

    for (final line in validLines) {
      await txn.insert('journal_lines', {
        'entry_id': entryId,
        'account_id': line.accountId,
        'party_id': line.partyId,
        'debit': AppFormatters.round2(line.debit),
        'credit': AppFormatters.round2(line.credit),
        'memo': line.memo,
      });
    }

    return entryId;
  }

  // ===================== SETTINGS & CURRENCIES =====================

  Future<AppSettings> getSettings() async {
    final db = await _db;
    final rows = await db.query('app_settings', where: 'id = 1', limit: 1);
    if (rows.isEmpty) {
      return const AppSettings(companyName: 'مؤسسة المحاسب الذكي');
    }
    return AppSettings.fromMap(rows.first);
  }

  Future<void> saveSettings(AppSettings settings) async {
    final db = await _db;
    await db.insert(
      'app_settings',
      settings.toMap(),
      conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
    );
  }

  Future<List<CurrencyModel>> getCurrencies() async {
    final db = await _db;
    final rows = await db.query('currencies', orderBy: 'is_base DESC, code ASC');
    return rows.map(CurrencyModel.fromMap).toList();
  }

  Future<void> saveCurrency(CurrencyModel currency) async {
    final db = await _db;
    await db.transaction((txn) async {
      if (currency.isBase) {
        await txn.update('currencies', {'is_base': 0});
      }
      await txn.insert(
        'currencies',
        currency.toMap(),
        conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
      );
    });
  }

  // ===================== ACCOUNTS =====================

  Future<List<AccountModel>> getAccounts({String? query}) async {
    final db = await _db;
    final hasQuery = query != null && query.trim().isNotEmpty;
    final rows = await db.rawQuery('''
      SELECT a.*,
        COALESCE(SUM(jl.debit), 0) AS total_debit,
        COALESCE(SUM(jl.credit), 0) AS total_credit
      FROM accounts a
      LEFT JOIN journal_lines jl ON jl.account_id = a.id
      ${hasQuery ? 'WHERE a.name LIKE ? OR a.code LIKE ?' : ''}
      GROUP BY a.id
      ORDER BY a.code ASC
    ''', hasQuery ? ['%$query%', '%$query%'] : null);

    return rows.map((row) {
      final type = row['type'] as String;
      final debit = (row['total_debit'] as num?)?.toDouble() ?? 0;
      final credit = (row['total_credit'] as num?)?.toDouble() ?? 0;
      final isDebitNormal = type == 'asset' || type == 'expense';
      final balance = isDebitNormal ? (debit - credit) : (credit - debit);
      return AccountModel.fromMap(row, balance: AppFormatters.round2(balance));
    }).toList();
  }

  Future<int> saveAccount(AccountModel account) async {
    final db = await _db;
    if (account.id == null) {
      return db.insert('accounts', account.toMap());
    }
    await db.update(
      'accounts',
      account.toMap(),
      where: 'id = ?',
      whereArgs: [account.id],
    );
    return account.id!;
  }

  // ===================== PARTIES (CUSTOMERS / SUPPLIERS) =====================

  Future<List<PartyModel>> getParties({
    String? typeFilter,
    String? query,
    String sortBy = 'name_asc',
  }) async {
    final db = await _db;
    final whereClauses = <String>[];
    final args = <Object?>[];

    if (typeFilter != null && typeFilter != 'all') {
      whereClauses.add('(p.type = ? OR p.type = ?)');
      args.addAll([typeFilter, 'both']);
    }
    if (query != null && query.trim().isNotEmpty) {
      whereClauses.add('(p.name LIKE ? OR p.phone LIKE ? OR p.tax_number LIKE ?)');
      final q = '%${query.trim()}%';
      args.addAll([q, q, q]);
    }

    String orderBy;
    switch (sortBy) {
      case 'balance_desc':
        orderBy = 'balance DESC';
        break;
      case 'balance_asc':
        orderBy = 'balance ASC';
        break;
      case 'newest':
        orderBy = 'p.id DESC';
        break;
      default:
        orderBy = 'p.name ASC';
    }

    final whereSql = whereClauses.isEmpty ? '' : 'WHERE ${whereClauses.join(' AND ')}';
    final rows = await db.rawQuery('''
      SELECT p.*,
        COALESCE(SUM(jl.debit - jl.credit), 0) AS balance
      FROM parties p
      LEFT JOIN journal_lines jl ON jl.party_id = p.id
      $whereSql
      GROUP BY p.id
      ORDER BY $orderBy
    ''', args);

    return rows.map((r) => PartyModel.fromMap(r)).toList();
  }

  Future<int> saveParty(PartyModel party) async {
    final db = await _db;
    return db.transaction((txn) async {
      if (party.id != null) {
        await txn.update(
          'parties',
          party.toMap(),
          where: 'id = ?',
          whereArgs: [party.id],
        );
        return party.id!;
      }

      final id = await txn.insert('parties', party.toMap());
      if (party.openingBalance.abs() > 0.001) {
        final openingEquityId = await _getAccountIdByCode(txn, '3201');
        final isSupplierOnly = party.type == 'supplier';
        final partyControlId = await _getAccountIdByCode(
          txn,
          isSupplierOnly ? '2101' : '1201',
        );

        // If customer with positive opening balance => Debit Receivable, Credit Opening Equity
        // If supplier with positive opening balance => Credit Payable, Debit Opening Equity
        final amount = party.openingBalance.abs();
        final partyIsDebit = isSupplierOnly ? party.openingBalance < 0 : party.openingBalance > 0;

        await _insertJournalEntryTxn(
          txn,
          date: DateTime.now().toIso8601String(),
          description: 'رصيد افتتاحي - ${party.name}',
          sourceType: 'opening',
          sourceId: id,
          lines: [
            JournalLineModel(
              accountId: partyControlId,
              partyId: id,
              debit: partyIsDebit ? amount : 0,
              credit: partyIsDebit ? 0 : amount,
              memo: 'رصيد افتتاحي ${party.name}',
            ),
            JournalLineModel(
              accountId: openingEquityId,
              debit: partyIsDebit ? 0 : amount,
              credit: partyIsDebit ? amount : 0,
              memo: 'مقابل رصيد افتتاحي ${party.name}',
            ),
          ],
        );
      }
      return id;
    });
  }

  Future<void> deleteParty(int id) async {
    final db = await _db;
    final invCount = sqflite.Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM invoices WHERE party_id = ?', [id]),
        ) ??
        0;
    if (invCount > 0) {
      throw Exception('لا يمكن حذف جهة مرتبطة بفواتير حالية');
    }
    await db.delete('parties', where: 'id = ?', whereArgs: [id]);
  }

  // ===================== INVENTORY & ITEMS =====================

  Future<List<ItemModel>> getItems({
    String? query,
    bool lowStockOnly = false,
    String sortBy = 'name_asc',
  }) async {
    final db = await _db;
    final whereClauses = <String>[];
    final args = <Object?>[];

    if (query != null && query.trim().isNotEmpty) {
      whereClauses.add('(name LIKE ? OR sku LIKE ? OR barcode LIKE ? OR category LIKE ?)');
      final q = '%${query.trim()}%';
      args.addAll([q, q, q, q]);
    }
    if (lowStockOnly) {
      whereClauses.add('stock_qty <= min_stock');
    }

    String orderBy;
    switch (sortBy) {
      case 'stock_asc':
        orderBy = 'stock_qty ASC';
        break;
      case 'stock_desc':
        orderBy = 'stock_qty DESC';
        break;
      case 'price_desc':
        orderBy = 'sale_price DESC';
        break;
      case 'newest':
        orderBy = 'id DESC';
        break;
      default:
        orderBy = 'name ASC';
    }

    final rows = await db.query(
      'items',
      where: whereClauses.isEmpty ? null : whereClauses.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: orderBy,
    );
    return rows.map(ItemModel.fromMap).toList();
  }

  Future<ItemModel?> findItemByBarcode(String barcode) async {
    final db = await _db;
    final rows = await db.query(
      'items',
      where: 'barcode = ? OR sku = ?',
      whereArgs: [barcode.trim(), barcode.trim()],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return ItemModel.fromMap(rows.first);
  }

  Future<int> saveItem(ItemModel item) async {
    final db = await _db;
    return db.transaction((txn) async {
      if (item.id != null) {
        await txn.update(
          'items',
          item.toMap(),
          where: 'id = ?',
          whereArgs: [item.id],
        );
        return item.id!;
      }
      final id = await txn.insert('items', item.toMap());
      if (item.stockQty > 0) {
        await txn.insert('stock_movements', {
          'item_id': id,
          'type': 'stock_in',
          'quantity_change': item.stockQty,
          'balance_after': item.stockQty,
          'unit_cost': item.purchasePrice,
          'reference_type': 'manual',
          'reference_id': id,
          'reference_number': item.sku,
          'notes': 'رصيد افتتاحي للصنف',
          'date': DateTime.now().toIso8601String(),
        });
      }
      return id;
    });
  }

  Future<void> recordStockOperation({
    required int itemId,
    required String type, // stock_in, stock_out, adjustment
    required double quantity, // for adjustment, this is the NEW target qty; for in/out it is delta
    required String notes,
  }) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query('items', where: 'id = ?', whereArgs: [itemId], limit: 1);
      if (rows.isEmpty) throw Exception('الصنف غير موجود');
      final item = ItemModel.fromMap(rows.first);

      double change;
      double newBalance;
      if (type == 'stock_in') {
        if (quantity <= 0) throw Exception('يجب أن تكون الكمية أكبر من صفر');
        change = quantity;
        newBalance = item.stockQty + quantity;
      } else if (type == 'stock_out') {
        if (quantity <= 0) throw Exception('يجب أن تكون الكمية أكبر من صفر');
        change = -quantity;
        newBalance = item.stockQty - quantity;
      } else {
        // adjustment to exact quantity
        newBalance = quantity;
        change = quantity - item.stockQty;
      }

      if (newBalance < 0) {
        throw Exception('الكمية المصروفة تتجاوز الرصيد المتاح (${item.stockQty})');
      }

      await txn.update(
        'items',
        {'stock_qty': AppFormatters.round2(newBalance)},
        where: 'id = ?',
        whereArgs: [itemId],
      );

      final refNo = await _nextNumber(txn, 'stock_movements', 'reference_number', 'STK');
      await txn.insert('stock_movements', {
        'item_id': itemId,
        'type': type,
        'quantity_change': AppFormatters.round2(change),
        'balance_after': AppFormatters.round2(newBalance),
        'unit_cost': item.purchasePrice,
        'reference_type': 'manual',
        'reference_id': itemId,
        'reference_number': refNo,
        'notes': notes,
        'date': DateTime.now().toIso8601String(),
      });

      final costValue = AppFormatters.round2(change.abs() * item.purchasePrice);
      if (costValue > 0.01) {
        final invAccId = await _getAccountIdByCode(txn, '1301');
        final adjAccId = await _getAccountIdByCode(txn, '5301');
        final isIncrease = change > 0;
        await _insertJournalEntryTxn(
          txn,
          date: DateTime.now().toIso8601String(),
          description: 'حركة مخزنية ($refNo) - ${item.name}',
          sourceType: 'stock',
          sourceId: itemId,
          lines: [
            JournalLineModel(
              accountId: invAccId,
              debit: isIncrease ? costValue : 0,
              credit: isIncrease ? 0 : costValue,
              memo: notes.isEmpty ? item.name : notes,
            ),
            JournalLineModel(
              accountId: adjAccId,
              debit: isIncrease ? 0 : costValue,
              credit: isIncrease ? costValue : 0,
              memo: notes.isEmpty ? item.name : notes,
            ),
          ],
        );
      }
    });
  }

  Future<List<StockMovementModel>> getStockMovements({
    int? itemId,
    String? query,
  }) async {
    final db = await _db;
    final whereClauses = <String>[];
    final args = <Object?>[];

    if (itemId != null) {
      whereClauses.add('sm.item_id = ?');
      args.add(itemId);
    }
    if (query != null && query.trim().isNotEmpty) {
      whereClauses.add('(i.name LIKE ? OR sm.reference_number LIKE ? OR sm.notes LIKE ?)');
      final q = '%${query.trim()}%';
      args.addAll([q, q, q]);
    }

    final whereSql = whereClauses.isEmpty ? '' : 'WHERE ${whereClauses.join(' AND ')}';
    final rows = await db.rawQuery('''
      SELECT sm.*, i.name AS item_name
      FROM stock_movements sm
      JOIN items i ON i.id = sm.item_id
      $whereSql
      ORDER BY sm.id DESC
      LIMIT 300
    ''', args);

    return rows.map(StockMovementModel.fromMap).toList();
  }

  // ===================== INVOICES =====================

  Future<List<InvoiceModel>> getInvoices({
    String? typeFilter,
    String? query,
    String sortBy = 'date_desc',
  }) async {
    final db = await _db;
    final whereClauses = <String>[];
    final args = <Object?>[];

    if (typeFilter != null && typeFilter != 'all') {
      whereClauses.add('inv.type = ?');
      args.add(typeFilter);
    }
    if (query != null && query.trim().isNotEmpty) {
      whereClauses.add('(inv.invoice_number LIKE ? OR p.name LIKE ? OR inv.notes LIKE ?)');
      final q = '%${query.trim()}%';
      args.addAll([q, q, q]);
    }

    String orderBy;
    switch (sortBy) {
      case 'date_asc':
        orderBy = 'inv.date ASC, inv.id ASC';
        break;
      case 'total_desc':
        orderBy = 'inv.total_amount DESC';
        break;
      case 'total_asc':
        orderBy = 'inv.total_amount ASC';
        break;
      default:
        orderBy = 'inv.date DESC, inv.id DESC';
    }

    final whereSql = whereClauses.isEmpty ? '' : 'WHERE ${whereClauses.join(' AND ')}';
    final rows = await db.rawQuery('''
      SELECT inv.*, p.name AS party_name
      FROM invoices inv
      LEFT JOIN parties p ON p.id = inv.party_id
      $whereSql
      ORDER BY $orderBy
    ''', args);

    final invoices = <InvoiceModel>[];
    for (final row in rows) {
      final invId = row['id'] as int;
      final itemRows = await db.query(
        'invoice_items',
        where: 'invoice_id = ?',
        whereArgs: [invId],
      );
      invoices.add(
        InvoiceModel.fromMap(
          row,
          items: itemRows.map(InvoiceItemModel.fromMap).toList(),
        ),
      );
    }
    return invoices;
  }

  Future<int> createInvoice({
    required String type, // sale, purchase, sale_return, purchase_return
    int? partyId,
    int? cashAccountId,
    required String currencyCode,
    required double exchangeRate,
    required List<InvoiceItemModel> items,
    required double discountAmount,
    required double paidAmount,
    required String paymentMethod,
    required String date,
    String notes = '',
  }) async {
    if (items.isEmpty) {
      throw Exception('يجب إضافة صنف واحد على الأقل للفاتورة');
    }

    final db = await _db;
    return db.transaction((txn) async {
      final subtotal = AppFormatters.round2(
        items.fold<double>(0, (s, item) => s + (item.quantity * item.unitPrice - item.discount)),
      );
      final totalVat = AppFormatters.round2(
        items.fold<double>(0, (s, item) => s + item.vatAmount),
      );
      final totalAmount = AppFormatters.round2((subtotal - discountAmount) + totalVat);
      if (totalAmount < 0) {
        throw Exception('إجمالي الفاتورة لا يمكن أن يكون سالباً');
      }

      final clampedPaid = AppFormatters.round2(paidAmount.clamp(0, totalAmount));
      final creditAmount = AppFormatters.round2(totalAmount - clampedPaid);

      if (creditAmount > 0.01 && partyId == null) {
        throw Exception('يجب اختيار العميل أو المورد عند وجود مبلغ آجل');
      }

      final prefix = switch (type) {
        'sale' => 'INV',
        'purchase' => 'PUR',
        'sale_return' => 'SRN',
        'purchase_return' => 'PRN',
        _ => 'DOC',
      };
      final invoiceNumber = await _nextNumber(txn, 'invoices', 'invoice_number', prefix);

      final baseTotal = AppFormatters.round2(totalAmount * exchangeRate);
      final basePaid = AppFormatters.round2(clampedPaid * exchangeRate);
      final baseNet = AppFormatters.round2((subtotal - discountAmount) * exchangeRate);
      final baseVat = AppFormatters.round2(totalVat * exchangeRate);
      final baseCredit = AppFormatters.round2(baseTotal - basePaid);

      final resolvedCashAccId = cashAccountId ?? await _getAccountIdByCode(txn, '1101');

      final invoiceId = await txn.insert('invoices', {
        'invoice_number': invoiceNumber,
        'type': type,
        'party_id': partyId,
        'cash_account_id': resolvedCashAccId,
        'currency_code': currencyCode,
        'exchange_rate': exchangeRate,
        'subtotal': subtotal,
        'discount_amount': AppFormatters.round2(discountAmount),
        'vat_amount': totalVat,
        'total_amount': totalAmount,
        'paid_amount': clampedPaid,
        'base_total': baseTotal,
        'base_paid': basePaid,
        'payment_method': paymentMethod,
        'date': date,
        'notes': notes,
        'created_at': DateTime.now().toIso8601String(),
      });

      final isOutflow = type == 'sale' || type == 'purchase_return';

      for (final line in items) {
        await txn.insert('invoice_items', line.toMap(overrideInvoiceId: invoiceId));

        final itemRows = await txn.query(
          'items',
          where: 'id = ?',
          whereArgs: [line.itemId],
          limit: 1,
        );
        if (itemRows.isEmpty) {
          throw Exception('الصنف ${line.itemName} غير موجود');
        }
        final dbItem = ItemModel.fromMap(itemRows.first);
        final delta = isOutflow ? -line.quantity : line.quantity;
        final newStock = AppFormatters.round2(dbItem.stockQty + delta);
        if (newStock < 0) {
          throw Exception(
            'الكمية المطلوبة من (${dbItem.name}) تتجاوز المخزون المتاح (${dbItem.stockQty})',
          );
        }

        final updateValues = <String, Object?>{'stock_qty': newStock};
        if (type == 'purchase' && line.unitPrice > 0) {
          updateValues['purchase_price'] = AppFormatters.round2(line.unitPrice * exchangeRate);
        }
        await txn.update('items', updateValues, where: 'id = ?', whereArgs: [line.itemId]);

        await txn.insert('stock_movements', {
          'item_id': line.itemId,
          'type': type,
          'quantity_change': delta,
          'balance_after': newStock,
          'unit_cost': dbItem.purchasePrice,
          'reference_type': 'invoice',
          'reference_id': invoiceId,
          'reference_number': invoiceNumber,
          'notes': 'فاتورة $invoiceNumber',
          'date': date,
        });
      }

      // Build Double-Entry Journal Entry
      final journalLines = <JournalLineModel>[];
      final receivableAccId = await _getAccountIdByCode(txn, '1201');
      final payableAccId = await _getAccountIdByCode(txn, '2101');
      final salesAccId = await _getAccountIdByCode(txn, '4101');
      final salesReturnAccId = await _getAccountIdByCode(txn, '4102');
      final purchasesAccId = await _getAccountIdByCode(txn, '5101');
      final purchaseReturnAccId = await _getAccountIdByCode(txn, '5102');
      final vatOutputAccId = await _getAccountIdByCode(txn, '2201');
      final vatInputAccId = await _getAccountIdByCode(txn, '1401');

      if (type == 'sale') {
        if (basePaid > 0) {
          journalLines.add(JournalLineModel(
            accountId: resolvedCashAccId,
            debit: basePaid,
            memo: 'تحصيل فاتورة مبيعات $invoiceNumber',
          ));
        }
        if (baseCredit > 0) {
          journalLines.add(JournalLineModel(
            accountId: receivableAccId,
            partyId: partyId,
            debit: baseCredit,
            memo: 'ذمة فاتورة مبيعات $invoiceNumber',
          ));
        }
        if (baseNet > 0) {
          journalLines.add(JournalLineModel(
            accountId: salesAccId,
            credit: baseNet,
            memo: 'مبيعات $invoiceNumber',
          ));
        }
        if (baseVat > 0) {
          journalLines.add(JournalLineModel(
            accountId: vatOutputAccId,
            credit: baseVat,
            memo: 'ضريبة مبيعات $invoiceNumber',
          ));
        }
      } else if (type == 'sale_return') {
        if (baseNet > 0) {
          journalLines.add(JournalLineModel(
            accountId: salesReturnAccId,
            debit: baseNet,
            memo: 'مردودات مبيعات $invoiceNumber',
          ));
        }
        if (baseVat > 0) {
          journalLines.add(JournalLineModel(
            accountId: vatOutputAccId,
            debit: baseVat,
            memo: 'عكس ضريبة مبيعات $invoiceNumber',
          ));
        }
        if (basePaid > 0) {
          journalLines.add(JournalLineModel(
            accountId: resolvedCashAccId,
            credit: basePaid,
            memo: 'رد نقدي مرتجع مبيعات $invoiceNumber',
          ));
        }
        if (baseCredit > 0) {
          journalLines.add(JournalLineModel(
            accountId: receivableAccId,
            partyId: partyId,
            credit: baseCredit,
            memo: 'تخفيض ذمة عميل $invoiceNumber',
          ));
        }
      } else if (type == 'purchase') {
        if (baseNet > 0) {
          journalLines.add(JournalLineModel(
            accountId: purchasesAccId,
            debit: baseNet,
            memo: 'مشتريات $invoiceNumber',
          ));
        }
        if (baseVat > 0) {
          journalLines.add(JournalLineModel(
            accountId: vatInputAccId,
            debit: baseVat,
            memo: 'ضريبة مدخلات $invoiceNumber',
          ));
        }
        if (basePaid > 0) {
          journalLines.add(JournalLineModel(
            accountId: resolvedCashAccId,
            credit: basePaid,
            memo: 'سداد مشتريات $invoiceNumber',
          ));
        }
        if (baseCredit > 0) {
          journalLines.add(JournalLineModel(
            accountId: payableAccId,
            partyId: partyId,
            credit: baseCredit,
            memo: 'ذمة مورد $invoiceNumber',
          ));
        }
      } else if (type == 'purchase_return') {
        if (basePaid > 0) {
          journalLines.add(JournalLineModel(
            accountId: resolvedCashAccId,
            debit: basePaid,
            memo: 'استرداد نقدي مرتجع مشتريات $invoiceNumber',
          ));
        }
        if (baseCredit > 0) {
          journalLines.add(JournalLineModel(
            accountId: payableAccId,
            partyId: partyId,
            debit: baseCredit,
            memo: 'تخفيض ذمة مورد $invoiceNumber',
          ));
        }
        if (baseNet > 0) {
          journalLines.add(JournalLineModel(
            accountId: purchaseReturnAccId,
            credit: baseNet,
            memo: 'مردودات مشتريات $invoiceNumber',
          ));
        }
        if (baseVat > 0) {
          journalLines.add(JournalLineModel(
            accountId: vatInputAccId,
            credit: baseVat,
            memo: 'عكس ضريبة مدخلات $invoiceNumber',
          ));
        }
      }

      if (journalLines.length >= 2) {
        final jeId = await _insertJournalEntryTxn(
          txn,
          date: date,
          description: 'قيد تلقائي - فاتورة $invoiceNumber',
          sourceType: 'invoice',
          sourceId: invoiceId,
          lines: journalLines,
        );
        await txn.update(
          'invoices',
          {'journal_entry_id': jeId},
          where: 'id = ?',
          whereArgs: [invoiceId],
        );
      }

      return invoiceId;
    });
  }

  Future<void> deleteInvoice(int invoiceId) async {
    final db = await _db;
    await db.transaction((txn) async {
      final invRows = await txn.query('invoices', where: 'id = ?', whereArgs: [invoiceId], limit: 1);
      if (invRows.isEmpty) return;
      final inv = InvoiceModel.fromMap(invRows.first);

      final movements = await txn.query(
        'stock_movements',
        where: 'reference_type = ? AND reference_id = ?',
        whereArgs: ['invoice', invoiceId],
      );
      for (final m in movements) {
        final itemId = m['item_id'] as int;
        final qtyChange = (m['quantity_change'] as num).toDouble();
        await txn.rawUpdate(
          'UPDATE items SET stock_qty = MAX(0, stock_qty - ?) WHERE id = ?',
          [qtyChange, itemId],
        );
      }
      await txn.delete(
        'stock_movements',
        where: 'reference_type = ? AND reference_id = ?',
        whereArgs: ['invoice', invoiceId],
      );

      if (inv.journalEntryId != null) {
        await txn.delete('journal_entries', where: 'id = ?', whereArgs: [inv.journalEntryId]);
      }
      await txn.delete('invoices', where: 'id = ?', whereArgs: [invoiceId]);
    });
  }

  // ===================== VOUCHERS & JOURNAL ENTRIES =====================

  Future<List<VoucherModel>> getVouchers({
    String? typeFilter,
    String? query,
    String sortBy = 'date_desc',
  }) async {
    final db = await _db;
    final whereClauses = <String>[];
    final args = <Object?>[];

    if (typeFilter != null && typeFilter != 'all') {
      whereClauses.add('v.type = ?');
      args.add(typeFilter);
    }
    if (query != null && query.trim().isNotEmpty) {
      whereClauses.add('(v.voucher_number LIKE ? OR v.description LIKE ? OR p.name LIKE ?)');
      final q = '%${query.trim()}%';
      args.addAll([q, q, q]);
    }

    String orderBy;
    switch (sortBy) {
      case 'date_asc':
        orderBy = 'v.date ASC, v.id ASC';
        break;
      case 'amount_desc':
        orderBy = 'v.amount DESC';
        break;
      default:
        orderBy = 'v.date DESC, v.id DESC';
    }

    final whereSql = whereClauses.isEmpty ? '' : 'WHERE ${whereClauses.join(' AND ')}';
    final rows = await db.rawQuery('''
      SELECT v.*,
        p.name AS party_name,
        ca.name AS cash_account_name,
        coa.name AS counter_account_name
      FROM vouchers v
      LEFT JOIN parties p ON p.id = v.party_id
      LEFT JOIN accounts ca ON ca.id = v.cash_account_id
      LEFT JOIN accounts coa ON coa.id = v.counter_account_id
      $whereSql
      ORDER BY $orderBy
    ''', args);

    return rows.map(VoucherModel.fromMap).toList();
  }

  Future<int> createVoucher({
    required String type, // receipt, payment
    int? partyId,
    required int cashAccountId,
    required int counterAccountId,
    required double amount,
    required String currencyCode,
    required double exchangeRate,
    required String paymentMethod,
    required String date,
    required String description,
  }) async {
    if (amount <= 0) {
      throw Exception('يجب أن يكون مبلغ السند أكبر من صفر');
    }

    final db = await _db;
    return db.transaction((txn) async {
      final prefix = type == 'receipt' ? 'RCV' : 'PAY';
      final voucherNumber = await _nextNumber(txn, 'vouchers', 'voucher_number', prefix);
      final baseAmount = AppFormatters.round2(amount * exchangeRate);

      final voucherId = await txn.insert('vouchers', {
        'voucher_number': voucherNumber,
        'type': type,
        'party_id': partyId,
        'cash_account_id': cashAccountId,
        'counter_account_id': counterAccountId,
        'amount': AppFormatters.round2(amount),
        'currency_code': currencyCode,
        'exchange_rate': exchangeRate,
        'base_amount': baseAmount,
        'payment_method': paymentMethod,
        'date': date,
        'description': description,
        'created_at': DateTime.now().toIso8601String(),
      });

      final lines = type == 'receipt'
          ? [
              JournalLineModel(
                accountId: cashAccountId,
                debit: baseAmount,
                memo: 'سند قبض $voucherNumber - $description',
              ),
              JournalLineModel(
                accountId: counterAccountId,
                partyId: partyId,
                credit: baseAmount,
                memo: 'سند قبض $voucherNumber - $description',
              ),
            ]
          : [
              JournalLineModel(
                accountId: counterAccountId,
                partyId: partyId,
                debit: baseAmount,
                memo: 'سند صرف $voucherNumber - $description',
              ),
              JournalLineModel(
                accountId: cashAccountId,
                credit: baseAmount,
                memo: 'سند صرف $voucherNumber - $description',
              ),
            ];

      final jeId = await _insertJournalEntryTxn(
        txn,
        date: date,
        description: '${type == 'receipt' ? 'سند قبض' : 'سند صرف'} $voucherNumber - $description',
        sourceType: 'voucher',
        sourceId: voucherId,
        lines: lines,
      );

      await txn.update(
        'vouchers',
        {'journal_entry_id': jeId},
        where: 'id = ?',
        whereArgs: [voucherId],
      );

      return voucherId;
    });
  }

  Future<void> deleteVoucher(int voucherId) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query('vouchers', where: 'id = ?', whereArgs: [voucherId], limit: 1);
      if (rows.isEmpty) return;
      final jeId = rows.first['journal_entry_id'] as int?;
      if (jeId != null) {
        await txn.delete('journal_entries', where: 'id = ?', whereArgs: [jeId]);
      }
      await txn.delete('vouchers', where: 'id = ?', whereArgs: [voucherId]);
    });
  }

  Future<List<JournalEntryModel>> getJournalEntries({
    String? sourceFilter,
    String? query,
    String sortBy = 'date_desc',
  }) async {
    final db = await _db;
    final whereClauses = <String>[];
    final args = <Object?>[];

    if (sourceFilter != null && sourceFilter != 'all') {
      whereClauses.add('source_type = ?');
      args.add(sourceFilter);
    }
    if (query != null && query.trim().isNotEmpty) {
      whereClauses.add('(entry_number LIKE ? OR description LIKE ?)');
      final q = '%${query.trim()}%';
      args.addAll([q, q]);
    }

    String orderBy;
    switch (sortBy) {
      case 'date_asc':
        orderBy = 'date ASC, id ASC';
        break;
      case 'amount_desc':
        orderBy = 'total_debit DESC';
        break;
      default:
        orderBy = 'date DESC, id DESC';
    }

    final rows = await db.query(
      'journal_entries',
      where: whereClauses.isEmpty ? null : whereClauses.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: orderBy,
      limit: 300,
    );

    final result = <JournalEntryModel>[];
    for (final row in rows) {
      final entryId = row['id'] as int;
      final lineRows = await db.rawQuery('''
        SELECT jl.*, a.code AS account_code, a.name AS account_name, p.name AS party_name
        FROM journal_lines jl
        JOIN accounts a ON a.id = jl.account_id
        LEFT JOIN parties p ON p.id = jl.party_id
        WHERE jl.entry_id = ?
        ORDER BY jl.id ASC
      ''', [entryId]);

      result.add(
        JournalEntryModel.fromMap(
          row,
          lines: lineRows.map(JournalLineModel.fromMap).toList(),
        ),
      );
    }
    return result;
  }

  Future<int> createManualJournalEntry({
    required String date,
    required String description,
    required List<JournalLineModel> lines,
  }) async {
    final db = await _db;
    return db.transaction(
      (txn) => _insertJournalEntryTxn(
        txn,
        date: date,
        description: description,
        sourceType: 'manual',
        lines: lines,
      ),
    );
  }

  Future<void> deleteManualJournalEntry(int entryId) async {
    final db = await _db;
    final rows = await db.query('journal_entries', where: 'id = ?', whereArgs: [entryId], limit: 1);
    if (rows.isEmpty) return;
    if ((rows.first['source_type'] as String) != 'manual') {
      throw Exception('القيد التلقائي يُحذف بحذف الفاتورة أو السند المرتبط به');
    }
    await db.delete('journal_entries', where: 'id = ?', whereArgs: [entryId]);
  }

  // ===================== AGGREGATED REPORTS & STATEMENTS =====================

  Future<FinancialSummary> buildFinancialSummary({
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    final db = await _db;
    final whereClauses = <String>[];
    final args = <Object?>[];

    if (fromDate != null) {
      whereClauses.add('je.date >= ?');
      args.add(fromDate.toIso8601String().substring(0, 10));
    }
    if (toDate != null) {
      whereClauses.add('je.date <= ?');
      args.add('${toDate.toIso8601String().substring(0, 10)}T23:59:59');
    }

    final joinFilter = whereClauses.isEmpty
        ? ''
        : 'AND ${whereClauses.join(' AND ')}';

    final tbRows = await db.rawQuery('''
      SELECT a.id AS account_id, a.code, a.name, a.type, a.category,
        COALESCE(SUM(CASE WHEN je.id IS NOT NULL THEN jl.debit ELSE 0 END), 0) AS total_debit,
        COALESCE(SUM(CASE WHEN je.id IS NOT NULL THEN jl.credit ELSE 0 END), 0) AS total_credit
      FROM accounts a
      LEFT JOIN journal_lines jl ON jl.account_id = a.id
      LEFT JOIN journal_entries je ON je.id = jl.entry_id $joinFilter
      GROUP BY a.id
      ORDER BY a.code ASC
    ''', args);

    final trialBalance = <TrialBalanceRow>[];
    double totalSales = 0;
    double totalSalesReturns = 0;
    double otherRevenue = 0;
    double totalPurchases = 0;
    double totalPurchaseReturns = 0;
    double totalExpenses = 0;
    double vatOutput = 0;
    double vatInput = 0;
    double cashAndBank = 0;
    double receivables = 0;
    double payables = 0;

    for (final row in tbRows) {
      final code = row['code'] as String;
      final type = row['type'] as String;
      final category = row['category'] as String;
      final debit = AppFormatters.round2((row['total_debit'] as num?)?.toDouble() ?? 0);
      final credit = AppFormatters.round2((row['total_credit'] as num?)?.toDouble() ?? 0);

      if (debit > 0 || credit > 0) {
        trialBalance.add(TrialBalanceRow(
          accountId: row['account_id'] as int,
          code: code,
          name: row['name'] as String,
          type: type,
          totalDebit: debit,
          totalCredit: credit,
        ));
      }

      if (code == '4101') {
        totalSales += (credit - debit);
      } else if (code == '4102') {
        totalSalesReturns += (debit - credit);
      } else if (type == 'revenue') {
        otherRevenue += (credit - debit);
      } else if (code == '5101') {
        totalPurchases += (debit - credit);
      } else if (code == '5102') {
        totalPurchaseReturns += (credit - debit);
      } else if (type == 'expense') {
        totalExpenses += (debit - credit);
      }

      if (category == 'vat_output') vatOutput += (credit - debit);
      if (category == 'vat_input') vatInput += (debit - credit);
      if (category == 'cash' || category == 'bank') cashAndBank += (debit - credit);
      if (category == 'receivable') receivables += (debit - credit);
      if (category == 'payable') payables += (credit - debit);
    }

    final invStats = await db.rawQuery('''
      SELECT
        COALESCE(SUM(stock_qty * purchase_price), 0) AS inv_value,
        COALESCE(SUM(CASE WHEN stock_qty <= min_stock THEN 1 ELSE 0 END), 0) AS low_count
      FROM items
    ''');

    return FinancialSummary(
      totalSales: AppFormatters.round2(totalSales),
      totalSalesReturns: AppFormatters.round2(totalSalesReturns),
      otherRevenue: AppFormatters.round2(otherRevenue),
      totalPurchases: AppFormatters.round2(totalPurchases),
      totalPurchaseReturns: AppFormatters.round2(totalPurchaseReturns),
      totalExpenses: AppFormatters.round2(totalExpenses),
      vatOutput: AppFormatters.round2(vatOutput),
      vatInput: AppFormatters.round2(vatInput),
      cashAndBankBalance: AppFormatters.round2(cashAndBank),
      receivablesBalance: AppFormatters.round2(receivables),
      payablesBalance: AppFormatters.round2(payables),
      inventoryValue: AppFormatters.round2(
        (invStats.first['inv_value'] as num?)?.toDouble() ?? 0,
      ),
      lowStockCount: (invStats.first['low_count'] as int?) ?? 0,
      trialBalance: trialBalance,
    );
  }

  Future<List<StatementRow>> getAccountStatement({
    required int accountId,
    required bool isDebitNormal,
  }) async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT je.date, je.entry_number, je.description, jl.debit, jl.credit, jl.memo
      FROM journal_lines jl
      JOIN journal_entries je ON je.id = jl.entry_id
      WHERE jl.account_id = ?
      ORDER BY je.date ASC, jl.id ASC
    ''', [accountId]);

    double running = 0;
    final list = <StatementRow>[];
    for (final r in rows) {
      final debit = (r['debit'] as num?)?.toDouble() ?? 0;
      final credit = (r['credit'] as num?)?.toDouble() ?? 0;
      running += isDebitNormal ? (debit - credit) : (credit - debit);
      final memo = (r['memo'] as String?) ?? '';
      final desc = (r['description'] as String?) ?? '';
      list.add(StatementRow(
        date: r['date'] as String,
        entryNumber: r['entry_number'] as String,
        description: memo.isNotEmpty ? memo : desc,
        debit: debit,
        credit: credit,
        runningBalance: AppFormatters.round2(running),
      ));
    }
    return list;
  }

  Future<List<StatementRow>> getPartyStatement(int partyId) async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT je.date, je.entry_number, je.description, jl.debit, jl.credit, jl.memo
      FROM journal_lines jl
      JOIN journal_entries je ON je.id = jl.entry_id
      WHERE jl.party_id = ?
      ORDER BY je.date ASC, jl.id ASC
    ''', [partyId]);

    double running = 0;
    final list = <StatementRow>[];
    for (final r in rows) {
      final debit = (r['debit'] as num?)?.toDouble() ?? 0;
      final credit = (r['credit'] as num?)?.toDouble() ?? 0;
      running += (debit - credit);
      final memo = (r['memo'] as String?) ?? '';
      final desc = (r['description'] as String?) ?? '';
      list.add(StatementRow(
        date: r['date'] as String,
        entryNumber: r['entry_number'] as String,
        description: memo.isNotEmpty ? memo : desc,
        debit: debit,
        credit: credit,
        runningBalance: AppFormatters.round2(running),
      ));
    }
    return list;
  }
}
