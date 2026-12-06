class JournalLineModel {
  final int? id;
  final int? entryId;
  final int accountId;
  final String? accountCode;
  final String? accountName;
  final int? partyId;
  final String? partyName;
  final double debit;
  final double credit;
  final String memo;

  const JournalLineModel({
    this.id,
    this.entryId,
    required this.accountId,
    this.accountCode,
    this.accountName,
    this.partyId,
    this.partyName,
    this.debit = 0,
    this.credit = 0,
    this.memo = '',
  });

  factory JournalLineModel.fromMap(Map<String, dynamic> map) {
    return JournalLineModel(
      id: map['id'] as int?,
      entryId: map['entry_id'] as int?,
      accountId: map['account_id'] as int,
      accountCode: map['account_code'] as String?,
      accountName: map['account_name'] as String?,
      partyId: map['party_id'] as int?,
      partyName: map['party_name'] as String?,
      debit: (map['debit'] as num?)?.toDouble() ?? 0,
      credit: (map['credit'] as num?)?.toDouble() ?? 0,
      memo: map['memo'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap({int? overrideEntryId}) {
    return {
      if (id != null) 'id': id,
      'entry_id': overrideEntryId ?? entryId,
      'account_id': accountId,
      'party_id': partyId,
      'debit': debit,
      'credit': credit,
      'memo': memo,
    };
  }
}

class JournalEntryModel {
  final int? id;
  final String entryNumber;
  final String date;
  final String description;
  final String sourceType; // manual, invoice, voucher, opening, stock
  final int? sourceId;
  final double totalDebit;
  final double totalCredit;
  final String createdAt;
  final List<JournalLineModel> lines;

  const JournalEntryModel({
    this.id,
    required this.entryNumber,
    required this.date,
    required this.description,
    this.sourceType = 'manual',
    this.sourceId,
    required this.totalDebit,
    required this.totalCredit,
    required this.createdAt,
    this.lines = const [],
  });

  String get sourceTypeArabic {
    switch (sourceType) {
      case 'manual':
        return 'قيد يدوي';
      case 'invoice':
        return 'فاتورة';
      case 'voucher':
        return 'سند';
      case 'opening':
        return 'رصيد افتتاحي';
      case 'stock':
        return 'عملية مخزنية';
      default:
        return sourceType;
    }
  }

  factory JournalEntryModel.fromMap(
    Map<String, dynamic> map, {
    List<JournalLineModel> lines = const [],
  }) {
    return JournalEntryModel(
      id: map['id'] as int?,
      entryNumber: map['entry_number'] as String,
      date: map['date'] as String,
      description: map['description'] as String,
      sourceType: map['source_type'] as String? ?? 'manual',
      sourceId: map['source_id'] as int?,
      totalDebit: (map['total_debit'] as num).toDouble(),
      totalCredit: (map['total_credit'] as num).toDouble(),
      createdAt: map['created_at'] as String? ?? '',
      lines: lines,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'entry_number': entryNumber,
      'date': date,
      'description': description,
      'source_type': sourceType,
      'source_id': sourceId,
      'total_debit': totalDebit,
      'total_credit': totalCredit,
      'created_at': createdAt,
    };
  }
}

class VoucherModel {
  final int? id;
  final String voucherNumber;
  final String type; // receipt, payment
  final int? partyId;
  final String? partyName;
  final int cashAccountId;
  final String? cashAccountName;
  final int counterAccountId;
  final String? counterAccountName;
  final double amount;
  final String currencyCode;
  final double exchangeRate;
  final double baseAmount;
  final String paymentMethod;
  final String date;
  final String description;
  final int? journalEntryId;
  final String createdAt;

  const VoucherModel({
    this.id,
    required this.voucherNumber,
    required this.type,
    this.partyId,
    this.partyName,
    required this.cashAccountId,
    this.cashAccountName,
    required this.counterAccountId,
    this.counterAccountName,
    required this.amount,
    required this.currencyCode,
    this.exchangeRate = 1.0,
    required this.baseAmount,
    this.paymentMethod = 'cash',
    required this.date,
    required this.description,
    this.journalEntryId,
    required this.createdAt,
  });

  String get typeArabic => type == 'receipt' ? 'سند قبض' : 'سند صرف';

  String get paymentMethodArabic {
    switch (paymentMethod) {
      case 'cash':
        return 'نقدي';
      case 'bank':
        return 'شيك / بنك';
      case 'transfer':
        return 'حوالة بنكية';
      default:
        return paymentMethod;
    }
  }

  factory VoucherModel.fromMap(Map<String, dynamic> map) {
    return VoucherModel(
      id: map['id'] as int?,
      voucherNumber: map['voucher_number'] as String,
      type: map['type'] as String,
      partyId: map['party_id'] as int?,
      partyName: map['party_name'] as String?,
      cashAccountId: map['cash_account_id'] as int,
      cashAccountName: map['cash_account_name'] as String?,
      counterAccountId: map['counter_account_id'] as int,
      counterAccountName: map['counter_account_name'] as String?,
      amount: (map['amount'] as num).toDouble(),
      currencyCode: map['currency_code'] as String? ?? 'SAR',
      exchangeRate: (map['exchange_rate'] as num?)?.toDouble() ?? 1.0,
      baseAmount: (map['base_amount'] as num).toDouble(),
      paymentMethod: map['payment_method'] as String? ?? 'cash',
      date: map['date'] as String,
      description: map['description'] as String? ?? '',
      journalEntryId: map['journal_entry_id'] as int?,
      createdAt: map['created_at'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'voucher_number': voucherNumber,
      'type': type,
      'party_id': partyId,
      'cash_account_id': cashAccountId,
      'counter_account_id': counterAccountId,
      'amount': amount,
      'currency_code': currencyCode,
      'exchange_rate': exchangeRate,
      'base_amount': baseAmount,
      'payment_method': paymentMethod,
      'date': date,
      'description': description,
      'journal_entry_id': journalEntryId,
      'created_at': createdAt,
    };
  }
}
