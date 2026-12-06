class ItemModel {
  final int? id;
  final String sku;
  final String barcode;
  final String name;
  final String category;
  final String unit;
  final double purchasePrice;
  final double salePrice;
  final double vatRate;
  final double stockQty;
  final double minStock;
  final String notes;
  final String createdAt;

  const ItemModel({
    this.id,
    required this.sku,
    this.barcode = '',
    required this.name,
    this.category = 'عام',
    this.unit = 'حبة',
    this.purchasePrice = 0,
    this.salePrice = 0,
    this.vatRate = 15,
    this.stockQty = 0,
    this.minStock = 5,
    this.notes = '',
    required this.createdAt,
  });

  bool get isLowStock => stockQty <= minStock;
  double get inventoryValue => stockQty * purchasePrice;

  factory ItemModel.fromMap(Map<String, dynamic> map) {
    return ItemModel(
      id: map['id'] as int?,
      sku: map['sku'] as String,
      barcode: map['barcode'] as String? ?? '',
      name: map['name'] as String,
      category: map['category'] as String? ?? 'عام',
      unit: map['unit'] as String? ?? 'حبة',
      purchasePrice: (map['purchase_price'] as num?)?.toDouble() ?? 0,
      salePrice: (map['sale_price'] as num?)?.toDouble() ?? 0,
      vatRate: (map['vat_rate'] as num?)?.toDouble() ?? 15,
      stockQty: (map['stock_qty'] as num?)?.toDouble() ?? 0,
      minStock: (map['min_stock'] as num?)?.toDouble() ?? 5,
      notes: map['notes'] as String? ?? '',
      createdAt: map['created_at'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'sku': sku,
      'barcode': barcode,
      'name': name,
      'category': category,
      'unit': unit,
      'purchase_price': purchasePrice,
      'sale_price': salePrice,
      'vat_rate': vatRate,
      'stock_qty': stockQty,
      'min_stock': minStock,
      'notes': notes,
      'created_at': createdAt,
    };
  }
}

class StockMovementModel {
  final int? id;
  final int itemId;
  final String? itemName;
  final String type; // sale, purchase, sale_return, purchase_return, stock_in, stock_out, adjustment
  final double quantityChange;
  final double balanceAfter;
  final double unitCost;
  final String referenceType;
  final int? referenceId;
  final String referenceNumber;
  final String notes;
  final String date;

  const StockMovementModel({
    this.id,
    required this.itemId,
    this.itemName,
    required this.type,
    required this.quantityChange,
    required this.balanceAfter,
    this.unitCost = 0,
    this.referenceType = 'manual',
    this.referenceId,
    this.referenceNumber = '',
    this.notes = '',
    required this.date,
  });

  String get typeArabic {
    switch (type) {
      case 'sale':
        return 'صرف مبيعات';
      case 'purchase':
        return 'توريد مشتريات';
      case 'sale_return':
        return 'مرتجع مبيعات';
      case 'purchase_return':
        return 'مرتجع مشتريات';
      case 'stock_in':
        return 'إضافة مخزنية';
      case 'stock_out':
        return 'صرف مخزني';
      case 'adjustment':
        return 'تسوية جرد';
      default:
        return type;
    }
  }

  factory StockMovementModel.fromMap(Map<String, dynamic> map) {
    return StockMovementModel(
      id: map['id'] as int?,
      itemId: map['item_id'] as int,
      itemName: map['item_name'] as String?,
      type: map['type'] as String,
      quantityChange: (map['quantity_change'] as num).toDouble(),
      balanceAfter: (map['balance_after'] as num).toDouble(),
      unitCost: (map['unit_cost'] as num?)?.toDouble() ?? 0,
      referenceType: map['reference_type'] as String? ?? 'manual',
      referenceId: map['reference_id'] as int?,
      referenceNumber: map['reference_number'] as String? ?? '',
      notes: map['notes'] as String? ?? '',
      date: map['date'] as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'item_id': itemId,
      'type': type,
      'quantity_change': quantityChange,
      'balance_after': balanceAfter,
      'unit_cost': unitCost,
      'reference_type': referenceType,
      'reference_id': referenceId,
      'reference_number': referenceNumber,
      'notes': notes,
      'date': date,
    };
  }
}
