class AppSettings {
  final int id;
  final String appTitle;
  final String logoPath;
  final String companyName;
  final String taxNumber;
  final String phone;
  final String address;
  final String defaultCurrencyCode;
  final double defaultVatRate;
  final bool vatEnabled;
  final String? printerMac;
  final String? printerName;

  const AppSettings({
    this.id = 1,
    this.appTitle = 'المحاسب الذكي',
    this.logoPath = '',
    required this.companyName,
    this.taxNumber = '',
    this.phone = '',
    this.address = '',
    this.defaultCurrencyCode = 'SAR',
    this.defaultVatRate = 15.0,
    this.vatEnabled = true,
    this.printerMac,
    this.printerName,
  });

  factory AppSettings.fromMap(Map<String, dynamic> map) {
    return AppSettings(
      id: map['id'] as int? ?? 1,
      appTitle: (map['app_title'] as String?)?.isNotEmpty == true
          ? map['app_title'] as String
          : 'المحاسب الذكي',
      logoPath: map['logo_path'] as String? ?? '',
      companyName: map['company_name'] as String? ?? 'مؤسسة المحاسب الذكي',
      taxNumber: map['tax_number'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      address: map['address'] as String? ?? '',
      defaultCurrencyCode: map['default_currency_code'] as String? ?? 'SAR',
      defaultVatRate: (map['default_vat_rate'] as num?)?.toDouble() ?? 15.0,
      vatEnabled: (map['vat_enabled'] as int? ?? 1) == 1,
      printerMac: map['printer_mac'] as String?,
      printerName: map['printer_name'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'app_title': appTitle,
      'logo_path': logoPath,
      'company_name': companyName,
      'tax_number': taxNumber,
      'phone': phone,
      'address': address,
      'default_currency_code': defaultCurrencyCode,
      'default_vat_rate': defaultVatRate,
      'vat_enabled': vatEnabled ? 1 : 0,
      'printer_mac': printerMac,
      'printer_name': printerName,
    };
  }

  AppSettings copyWith({
    String? appTitle,
    String? logoPath,
    String? companyName,
    String? taxNumber,
    String? phone,
    String? address,
    String? defaultCurrencyCode,
    double? defaultVatRate,
    bool? vatEnabled,
    String? printerMac,
    String? printerName,
  }) {
    return AppSettings(
      id: id,
      appTitle: appTitle ?? this.appTitle,
      logoPath: logoPath ?? this.logoPath,
      companyName: companyName ?? this.companyName,
      taxNumber: taxNumber ?? this.taxNumber,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      defaultCurrencyCode: defaultCurrencyCode ?? this.defaultCurrencyCode,
      defaultVatRate: defaultVatRate ?? this.defaultVatRate,
      vatEnabled: vatEnabled ?? this.vatEnabled,
      printerMac: printerMac ?? this.printerMac,
      printerName: printerName ?? this.printerName,
    );
  }
}

class CurrencyModel {
  final String code;
  final String nameAr;
  final String symbol;
  final double exchangeRate;
  final bool isBase;

  const CurrencyModel({
    required this.code,
    required this.nameAr,
    required this.symbol,
    required this.exchangeRate,
    this.isBase = false,
  });

  factory CurrencyModel.fromMap(Map<String, dynamic> map) {
    return CurrencyModel(
      code: map['code'] as String,
      nameAr: map['name_ar'] as String,
      symbol: map['symbol'] as String,
      exchangeRate: (map['exchange_rate'] as num).toDouble(),
      isBase: (map['is_base'] as int? ?? 0) == 1,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'code': code,
      'name_ar': nameAr,
      'symbol': symbol,
      'exchange_rate': exchangeRate,
      'is_base': isBase ? 1 : 0,
    };
  }
}
