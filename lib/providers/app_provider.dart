import 'package:flutter/foundation.dart';

import '../models/account_party_model.dart';
import '../models/inventory_model.dart';
import '../models/invoice_model.dart';
import '../models/journal_voucher_model.dart';
import '../models/report_models.dart';
import '../models/settings_model.dart';
import '../services/accounting_engine.dart';

class AppProvider extends ChangeNotifier {
  final AccountingEngine engine;

  AppProvider({AccountingEngine? engine}) : engine = engine ?? AccountingEngine();

  bool isLoading = false;
  String? errorMessage;

  AppSettings settings = const AppSettings(companyName: 'مؤسسة المحاسب الذكي');
  List<CurrencyModel> currencies = [];
  List<AccountModel> accounts = [];
  List<PartyModel> parties = [];
  List<ItemModel> items = [];
  List<StockMovementModel> stockMovements = [];
  List<InvoiceModel> invoices = [];
  List<VoucherModel> vouchers = [];
  List<JournalEntryModel> journalEntries = [];
  FinancialSummary? summary;

  CurrencyModel get baseCurrency {
    return currencies.firstWhere(
      (c) => c.code == settings.defaultCurrencyCode,
      orElse: () => currencies.firstWhere(
        (c) => c.isBase,
        orElse: () => const CurrencyModel(
          code: 'SAR',
          nameAr: 'ريال سعودي',
          symbol: 'ر.س',
          exchangeRate: 1.0,
          isBase: true,
        ),
      ),
    );
  }

  List<AccountModel> get cashAndBankAccounts =>
      accounts.where((a) => a.category == 'cash' || a.category == 'bank').toList();

  List<PartyModel> get customers =>
      parties.where((p) => p.type == 'customer' || p.type == 'both').toList();

  List<PartyModel> get suppliers =>
      parties.where((p) => p.type == 'supplier' || p.type == 'both').toList();

  Future<void> initialize() async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      await refreshAll();
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshAll() async {
    settings = await engine.getSettings();
    currencies = await engine.getCurrencies();
    accounts = await engine.getAccounts();
    parties = await engine.getParties();
    items = await engine.getItems();
    stockMovements = await engine.getStockMovements();
    invoices = await engine.getInvoices();
    vouchers = await engine.getVouchers();
    journalEntries = await engine.getJournalEntries();
    summary = await engine.buildFinancialSummary();
    notifyListeners();
  }

  Future<void> saveSettings(AppSettings updated) async {
    await engine.saveSettings(updated);
    settings = updated;
    notifyListeners();
  }

  Future<void> saveCurrency(CurrencyModel currency) async {
    await engine.saveCurrency(currency);
    currencies = await engine.getCurrencies();
    notifyListeners();
  }

  Future<void> saveAccount(AccountModel account) async {
    await engine.saveAccount(account);
    accounts = await engine.getAccounts();
    summary = await engine.buildFinancialSummary();
    notifyListeners();
  }

  Future<void> saveParty(PartyModel party) async {
    await engine.saveParty(party);
    await refreshAll();
  }

  Future<void> deleteParty(int id) async {
    await engine.deleteParty(id);
    await refreshAll();
  }

  Future<void> saveItem(ItemModel item) async {
    await engine.saveItem(item);
    items = await engine.getItems();
    stockMovements = await engine.getStockMovements();
    summary = await engine.buildFinancialSummary();
    notifyListeners();
  }

  Future<void> recordStockOperation({
    required int itemId,
    required String type,
    required double quantity,
    required String notes,
  }) async {
    await engine.recordStockOperation(
      itemId: itemId,
      type: type,
      quantity: quantity,
      notes: notes,
    );
    await refreshAll();
  }

  Future<int> createInvoice({
    required String type,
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
    final id = await engine.createInvoice(
      type: type,
      partyId: partyId,
      cashAccountId: cashAccountId,
      currencyCode: currencyCode,
      exchangeRate: exchangeRate,
      items: items,
      discountAmount: discountAmount,
      paidAmount: paidAmount,
      paymentMethod: paymentMethod,
      date: date,
      notes: notes,
    );
    await refreshAll();
    return id;
  }

  Future<void> deleteInvoice(int invoiceId) async {
    await engine.deleteInvoice(invoiceId);
    await refreshAll();
  }

  Future<int> createVoucher({
    required String type,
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
    final id = await engine.createVoucher(
      type: type,
      partyId: partyId,
      cashAccountId: cashAccountId,
      counterAccountId: counterAccountId,
      amount: amount,
      currencyCode: currencyCode,
      exchangeRate: exchangeRate,
      paymentMethod: paymentMethod,
      date: date,
      description: description,
    );
    await refreshAll();
    return id;
  }

  Future<void> deleteVoucher(int voucherId) async {
    await engine.deleteVoucher(voucherId);
    await refreshAll();
  }

  Future<int> createManualJournalEntry({
    required String date,
    required String description,
    required List<JournalLineModel> lines,
  }) async {
    final id = await engine.createManualJournalEntry(
      date: date,
      description: description,
      lines: lines,
    );
    await refreshAll();
    return id;
  }

  Future<void> deleteManualJournalEntry(int entryId) async {
    await engine.deleteManualJournalEntry(entryId);
    await refreshAll();
  }
}
