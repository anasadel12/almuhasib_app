import 'package:intl/intl.dart';

class AppFormatters {
  static final NumberFormat _moneyFormat = NumberFormat('#,##0.00', 'en_US');
  static final NumberFormat _qtyFormat = NumberFormat('#,##0.##', 'en_US');
  static final DateFormat _dateFormat = DateFormat('yyyy-MM-dd', 'en_US');
  static final DateFormat _dateTimeFormat = DateFormat('yyyy-MM-dd HH:mm', 'en_US');

  static String money(num value, {String? symbol}) {
    final formatted = _moneyFormat.format(value);
    if (symbol == null || symbol.trim().isEmpty) {
      return formatted;
    }
    return '$formatted $symbol';
  }

  static String qty(num value) => _qtyFormat.format(value);

  static String date(DateTime dateTime) => _dateFormat.format(dateTime);

  static String dateFromIso(String iso) {
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    return _dateFormat.format(parsed);
  }

  static String dateTimeFromIso(String iso) {
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    return _dateTimeFormat.format(parsed);
  }

  static double round2(num value) => (value * 100).roundToDouble() / 100.0;
}
