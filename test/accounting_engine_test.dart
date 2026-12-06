import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:almuhasib_app/database/database_helper.dart';
import 'package:almuhasib_app/models/account_party_model.dart';
import 'package:almuhasib_app/models/inventory_model.dart';
import 'package:almuhasib_app/models/invoice_model.dart';
import 'package:almuhasib_app/models/journal_voucher_model.dart';
import 'package:almuhasib_app/services/accounting_engine.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late AccountingEngine engine;

  setUp(() async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) async {
          await DatabaseHelper.createSchema(db);
          await DatabaseHelper.seedDefaults(db);
        },
      ),
    );
    await DatabaseHelper.instance.openForTest(db);
    engine = AccountingEngine(dbHelper: DatabaseHelper.instance);
  });

  tearDown(() async {
    await DatabaseHelper.instance.closeDatabase();
  });

  test('Sales invoice updates inventory, creates balanced journal, and updates Trial Balance', () async {
    final itemId = await engine.saveItem(ItemModel(
      sku: 'SKU-001',
      barcode: '1234567890',
      name: 'لابتوب ديل',
      purchasePrice: 2000,
      salePrice: 2500,
      vatRate: 15,
      stockQty: 10,
      createdAt: DateTime.now().toIso8601String(),
    ));

    final customerId = await engine.saveParty(PartyModel(
      type: 'customer',
      name: 'شركة النور',
      createdAt: DateTime.now().toIso8601String(),
    ));

    await engine.createInvoice(
      type: 'sale',
      partyId: customerId,
      currencyCode: 'SAR',
      exchangeRate: 1.0,
      items: [
        InvoiceItemModel(
          itemId: itemId,
          itemName: 'لابتوب ديل',
          quantity: 2,
          unitPrice: 2500,
          vatRate: 15,
          vatAmount: 750,
          lineTotal: 5750,
        ),
      ],
      discountAmount: 0,
      paidAmount: 2000,
      paymentMethod: 'partial',
      date: DateTime.now().toIso8601String(),
    );

    final items = await engine.getItems();
    expect(items.first.id, itemId);
    expect(items.first.stockQty, 8.0);

    final summary = await engine.buildFinancialSummary();
    expect(summary.totalSales, 5000.0);
    expect(summary.vatOutput, 750.0);
    expect(summary.cashAndBankBalance, 2000.0);
    expect(summary.receivablesBalance, 3750.0);

    final totalDebit = summary.trialBalance.fold<double>(0, (s, r) => s + r.totalDebit);
    final totalCredit = summary.trialBalance.fold<double>(0, (s, r) => s + r.totalCredit);
    expect(totalDebit, closeTo(totalCredit, 0.01));
  });

  test('Receipt voucher reduces customer balance and increases cash balance', () async {
    final customerId = await engine.saveParty(PartyModel(
      type: 'customer',
      name: 'مؤسسة الأمل',
      openingBalance: 1000,
      createdAt: DateTime.now().toIso8601String(),
    ));

    final accounts = await engine.getAccounts();
    final cashAcc = accounts.firstWhere((a) => a.code == '1101');
    final recAcc = accounts.firstWhere((a) => a.code == '1201');

    await engine.createVoucher(
      type: 'receipt',
      partyId: customerId,
      cashAccountId: cashAcc.id!,
      counterAccountId: recAcc.id!,
      amount: 400,
      currencyCode: 'SAR',
      exchangeRate: 1.0,
      paymentMethod: 'cash',
      date: DateTime.now().toIso8601String(),
      description: 'دفعة من الحساب',
    );

    final parties = await engine.getParties();
    expect(parties.first.balance, 600.0);

    final summary = await engine.buildFinancialSummary();
    expect(summary.cashAndBankBalance, 400.0);
  });

  test('Unbalanced manual journal entry throws an exception', () async {
    final accounts = await engine.getAccounts();
    expect(
      () => engine.createManualJournalEntry(
        date: DateTime.now().toIso8601String(),
        description: 'قيد غير متوازن',
        lines: [
          JournalLineModel(accountId: accounts[0].id!, debit: 500),
          JournalLineModel(accountId: accounts[1].id!, credit: 400),
        ],
      ),
      throwsException,
    );
  });
}
