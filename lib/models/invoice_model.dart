class InvoiceItemModel {
  final int? id;
  final int? invoiceId;
  final int itemId;
  final String itemName;
  final double quantity;
  final double unitPrice;
  final double discount;
  final double vatRate;
  final double vatAmount;
  final double lineTotal;

  const InvoiceItemModel({
    this.id,
    this.invoiceId,
    required this.itemId,
    required this.itemName,
    required this.quantity,
    required this.unitPrice,
    this.discount = 0,
    this.vatRate = 0,
    this.vatAmount = 0,
    required this.lineTotal,
  });

  factory InvoiceItemModel.fromMap(Map<String, dynamic> map) {
    return InvoiceItemModel(
      id: map['id'] as int?,
      invoiceId: map['invoice_id'] as int?,
      itemId: map['item_id'] as int,
      itemName: map['item_name'] as String,
      quantity: (map['quantity'] as num).toDouble(),
      unitPrice: (map['unit_price'] as num).toDouble(),
      discount: (map['discount'] as num?)?.toDouble() ?? 0,
      vatRate: (map['vat_rate'] as num?)?.toDouble() ?? 0,
      vatAmount: (map['vat_amount'] as num?)?.toDouble() ?? 0,
      lineTotal: (map['line_total'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toMap({int? overrideInvoiceId}) {
    return {
      if (id != null) 'id': id,
      'invoice_id': overrideInvoiceId ?? invoiceId,
      'item_id': itemId,
      'item_name': itemName,
      'quantity': quantity,
      'unit_price': unitPrice,
      'discount': discount,
      'vat_rate': vatRate,
      'vat_amount': vatAmount,
      'line_total': lineTotal,
    };
  }
}

class InvoiceModel {
  final int? id;
  final String invoiceNumber;
  final String type; // sale, purchase, sale_return, purchase_return
  final int? partyId;
  final String? partyName;
  final int? cashAccountId;
  final String currencyCode;
  final double exchangeRate;
  final double subtotal;
  final double discountAmount;
  final double vatAmount;
  final double totalAmount;
  final double paidAmount;
  final double baseTotal;
  final double basePaid;
  final String paymentMethod; // cash, credit, partial, bank
  final String date;
  final String notes;
  final int? journalEntryId;
  final String createdAt;
  final List<InvoiceItemModel> items;

  const InvoiceModel({
    this.id,
    required this.invoiceNumber,
    required this.type,
    this.partyId,
    this.partyName,
    this.cashAccountId,
    required this.currencyCode,
    this.exchangeRate = 1.0,
    required this.subtotal,
    this.discountAmount = 0,
    this.vatAmount = 0,
    required this.totalAmount,
    this.paidAmount = 0,
    required this.baseTotal,
    this.basePaid = 0,
    required this.paymentMethod,
    required this.date,
    this.notes = '',
    this.journalEntryId,
    required this.createdAt,
    this.items = const [],
  });

  double get remainingAmount => (totalAmount - paidAmount).clamp(0, double.infinity);

  String get typeArabic {
    switch (type) {
      case 'sale':
        return 'فاتورة مبيعات';
      case 'purchase':
        return 'فاتورة مشتريات';
      case 'sale_return':
        return 'مرتجع مبيعات';
      case 'purchase_return':
        return 'مرتجع مشتريات';
      default:
        return type;
    }
  }

  String get paymentMethodArabic {
    switch (paymentMethod) {
      case 'cash':
        return 'نقدي';
      case 'bank':
        return 'تحويل بنكي';
      case 'credit':
        return 'آجل';
      case 'partial':
        return 'مدفوع جزئياً';
      default:
        return paymentMethod;
    }
  }

  factory InvoiceModel.fromMap(
    Map<String, dynamic> map, {
    List<InvoiceItemModel> items = const [],
  }) {
    return InvoiceModel(
      id: map['id'] as int?,
      invoiceNumber: map['invoice_number'] as String,
      type: map['type'] as String,
      partyId: map['party_id'] as int?,
      partyName: map['party_name'] as String?,
      cashAccountId: map['cash_account_id'] as int?,
      currencyCode: map['currency_code'] as String? ?? 'SAR',
      exchangeRate: (map['exchange_rate'] as num?)?.toDouble() ?? 1.0,
      subtotal: (map['subtotal'] as num).toDouble(),
      discountAmount: (map['discount_amount'] as num?)?.toDouble() ?? 0,
      vatAmount: (map['vat_amount'] as num?)?.toDouble() ?? 0,
      totalAmount: (map['total_amount'] as num).toDouble(),
      paidAmount: (map['paid_amount'] as num?)?.toDouble() ?? 0,
      baseTotal: (map['base_total'] as num).toDouble(),
      basePaid: (map['base_paid'] as num?)?.toDouble() ?? 0,
      paymentMethod: map['payment_method'] as String? ?? 'cash',
      date: map['date'] as String,
      notes: map['notes'] as String? ?? '',
      journalEntryId: map['journal_entry_id'] as int?,
      createdAt: map['created_at'] as String? ?? '',
      items: items,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'invoice_number': invoiceNumber,
      'type': type,
      'party_id': partyId,
      'cash_account_id': cashAccountId,
      'currency_code': currencyCode,
      'exchange_rate': exchangeRate,
      'subtotal': subtotal,
      'discount_amount': discountAmount,
      'vat_amount': vatAmount,
      'total_amount': totalAmount,
      'paid_amount': paidAmount,
      'base_total': baseTotal,
      'base_paid': basePaid,
      'payment_method': paymentMethod,
      'date': date,
      'notes': notes,
      'journal_entry_id': journalEntryId,
      'created_at': createdAt,
    };
  }
}
