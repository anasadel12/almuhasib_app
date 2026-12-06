class AccountModel {
  final int? id;
  final String code;
  final String name;
  final String type; // asset, liability, equity, revenue, expense
  final String category; // cash, bank, receivable, payable, inventory, vat_output, vat_input, sales, purchases, expense_general, capital, other
  final int? parentId;
  final bool isSystem;
  final bool isActive;
  final double balance;

  const AccountModel({
    this.id,
    required this.code,
    required this.name,
    required this.type,
    required this.category,
    this.parentId,
    this.isSystem = false,
    this.isActive = true,
    this.balance = 0,
  });

  bool get isDebitNormal => type == 'asset' || type == 'expense';

  String get typeArabic {
    switch (type) {
      case 'asset':
        return 'أصول';
      case 'liability':
        return 'التزامات';
      case 'equity':
        return 'حقوق ملكية';
      case 'revenue':
        return 'إيرادات';
      case 'expense':
        return 'مصروفات';
      default:
        return type;
    }
  }

  factory AccountModel.fromMap(Map<String, dynamic> map, {double balance = 0}) {
    return AccountModel(
      id: map['id'] as int?,
      code: map['code'] as String,
      name: map['name'] as String,
      type: map['type'] as String,
      category: map['category'] as String? ?? 'other',
      parentId: map['parent_id'] as int?,
      isSystem: (map['is_system'] as int? ?? 0) == 1,
      isActive: (map['is_active'] as int? ?? 1) == 1,
      balance: balance,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'code': code,
      'name': name,
      'type': type,
      'category': category,
      'parent_id': parentId,
      'is_system': isSystem ? 1 : 0,
      'is_active': isActive ? 1 : 0,
    };
  }
}

class PartyModel {
  final int? id;
  final String type; // customer, supplier, both
  final String name;
  final String phone;
  final String address;
  final String taxNumber;
  final double creditLimit;
  final double openingBalance;
  final String notes;
  final String createdAt;
  final double balance; // computed from journal_lines

  const PartyModel({
    this.id,
    required this.type,
    required this.name,
    this.phone = '',
    this.address = '',
    this.taxNumber = '',
    this.creditLimit = 0,
    this.openingBalance = 0,
    this.notes = '',
    required this.createdAt,
    this.balance = 0,
  });

  String get typeArabic {
    switch (type) {
      case 'customer':
        return 'عميل';
      case 'supplier':
        return 'مورد';
      case 'both':
        return 'عميل ومورد';
      default:
        return type;
    }
  }

  factory PartyModel.fromMap(Map<String, dynamic> map, {double? balance}) {
    return PartyModel(
      id: map['id'] as int?,
      type: map['type'] as String,
      name: map['name'] as String,
      phone: map['phone'] as String? ?? '',
      address: map['address'] as String? ?? '',
      taxNumber: map['tax_number'] as String? ?? '',
      creditLimit: (map['credit_limit'] as num?)?.toDouble() ?? 0,
      openingBalance: (map['opening_balance'] as num?)?.toDouble() ?? 0,
      notes: map['notes'] as String? ?? '',
      createdAt: map['created_at'] as String? ?? '',
      balance: balance ?? (map['balance'] as num?)?.toDouble() ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'type': type,
      'name': name,
      'phone': phone,
      'address': address,
      'tax_number': taxNumber,
      'credit_limit': creditLimit,
      'opening_balance': openingBalance,
      'notes': notes,
      'created_at': createdAt,
    };
  }
}
