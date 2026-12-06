import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as sqflite;

import '../services/security_service.dart';

class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  static const String dbFileName = 'almuhasib_pro.db';
  static const int _dbVersion = 2;

  sqflite.Database? _database;
  static bool _ffiInitialized = false;

  Future<sqflite.Database> get database async {
    if (_database != null && _database!.isOpen) {
      return _database!;
    }
    _database = await _initDatabase();
    return _database!;
  }

  Future<String> getDatabasePath() async {
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      final docsDir = await getApplicationDocumentsDirectory();
      final appDir = Directory(p.join(docsDir.path, 'AlMuhasibPro'));
      if (!await appDir.exists()) {
        await appDir.create(recursive: true);
      }
      return p.join(appDir.path, dbFileName);
    }
    final dbDir = await sqflite.getDatabasesPath();
    return p.join(dbDir, dbFileName);
  }

  Future<sqflite.Database> _initDatabase() async {
    final dbPath = await getDatabasePath();

    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      if (!_ffiInitialized) {
        sqfliteFfiInit();
        _ffiInitialized = true;
      }
      return databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: _dbVersion,
          onConfigure: (db) async {
            await db.execute('PRAGMA foreign_keys = ON');
          },
          onCreate: (db, v) async => _onCreate(db, v),
          onUpgrade: (db, oldV, newV) async => _onUpgrade(db, oldV, newV),
        ),
      );
    }

    // Android / iOS: Open AES-256 SQLCipher encrypted SQLite database
    // using a 256-bit master key stored in Android Keystore.
    final passphrase = await SecurityService.instance.getOrCreateDbPassphrase();
    return sqflite.openDatabase(
      dbPath,
      password: passphrase,
      version: _dbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  /// Used for unit tests with an in-memory database.
  Future<void> openForTest(sqflite.Database testDb) async {
    _database = testDb;
  }

  Future<void> closeDatabase() async {
    if (_database != null && _database!.isOpen) {
      await _database!.close();
      _database = null;
    }
  }

  Future<void> replaceDatabaseFile(String sourceFilePath) async {
    final targetPath = await getDatabasePath();
    await closeDatabase();
    final sourceFile = File(sourceFilePath);
    if (!await sourceFile.exists()) {
      throw Exception('ملف قاعدة البيانات المحدد غير موجود');
    }
    await sourceFile.copy(targetPath);
    _database = await _initDatabase();
  }

  Future<void> _onCreate(sqflite.Database db, int version) async {
    await createSchema(db);
    await seedDefaults(db);
  }

  Future<void> _onUpgrade(sqflite.Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute("ALTER TABLE app_settings ADD COLUMN app_title TEXT NOT NULL DEFAULT 'المحاسب الذكي'");
      await db.execute("ALTER TABLE app_settings ADD COLUMN logo_path TEXT NOT NULL DEFAULT ''");
    }
  }

  static Future<void> createSchema(sqflite.DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        app_title TEXT NOT NULL DEFAULT 'المحاسب الذكي',
        logo_path TEXT NOT NULL DEFAULT '',
        company_name TEXT NOT NULL,
        tax_number TEXT NOT NULL DEFAULT '',
        phone TEXT NOT NULL DEFAULT '',
        address TEXT NOT NULL DEFAULT '',
        default_currency_code TEXT NOT NULL DEFAULT 'SAR',
        default_vat_rate REAL NOT NULL DEFAULT 15.0,
        vat_enabled INTEGER NOT NULL DEFAULT 1,
        printer_mac TEXT,
        printer_name TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS currencies (
        code TEXT PRIMARY KEY,
        name_ar TEXT NOT NULL,
        symbol TEXT NOT NULL,
        exchange_rate REAL NOT NULL DEFAULT 1.0,
        is_base INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS accounts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        code TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'other',
        parent_id INTEGER,
        is_system INTEGER NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS parties (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        type TEXT NOT NULL,
        name TEXT NOT NULL,
        phone TEXT NOT NULL DEFAULT '',
        address TEXT NOT NULL DEFAULT '',
        tax_number TEXT NOT NULL DEFAULT '',
        credit_limit REAL NOT NULL DEFAULT 0,
        opening_balance REAL NOT NULL DEFAULT 0,
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sku TEXT NOT NULL UNIQUE,
        barcode TEXT NOT NULL DEFAULT '',
        name TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'عام',
        unit TEXT NOT NULL DEFAULT 'حبة',
        purchase_price REAL NOT NULL DEFAULT 0,
        sale_price REAL NOT NULL DEFAULT 0,
        vat_rate REAL NOT NULL DEFAULT 15.0,
        stock_qty REAL NOT NULL DEFAULT 0,
        min_stock REAL NOT NULL DEFAULT 5.0,
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS journal_entries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entry_number TEXT NOT NULL UNIQUE,
        date TEXT NOT NULL,
        description TEXT NOT NULL,
        source_type TEXT NOT NULL DEFAULT 'manual',
        source_id INTEGER,
        total_debit REAL NOT NULL DEFAULT 0,
        total_credit REAL NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS journal_lines (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entry_id INTEGER NOT NULL,
        account_id INTEGER NOT NULL,
        party_id INTEGER,
        debit REAL NOT NULL DEFAULT 0,
        credit REAL NOT NULL DEFAULT 0,
        memo TEXT NOT NULL DEFAULT '',
        FOREIGN KEY (entry_id) REFERENCES journal_entries(id) ON DELETE CASCADE,
        FOREIGN KEY (account_id) REFERENCES accounts(id),
        FOREIGN KEY (party_id) REFERENCES parties(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS invoices (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_number TEXT NOT NULL UNIQUE,
        type TEXT NOT NULL,
        party_id INTEGER,
        cash_account_id INTEGER,
        currency_code TEXT NOT NULL DEFAULT 'SAR',
        exchange_rate REAL NOT NULL DEFAULT 1.0,
        subtotal REAL NOT NULL DEFAULT 0,
        discount_amount REAL NOT NULL DEFAULT 0,
        vat_amount REAL NOT NULL DEFAULT 0,
        total_amount REAL NOT NULL DEFAULT 0,
        paid_amount REAL NOT NULL DEFAULT 0,
        base_total REAL NOT NULL DEFAULT 0,
        base_paid REAL NOT NULL DEFAULT 0,
        payment_method TEXT NOT NULL DEFAULT 'cash',
        date TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        journal_entry_id INTEGER,
        created_at TEXT NOT NULL,
        FOREIGN KEY (party_id) REFERENCES parties(id) ON DELETE SET NULL,
        FOREIGN KEY (cash_account_id) REFERENCES accounts(id),
        FOREIGN KEY (journal_entry_id) REFERENCES journal_entries(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS invoice_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_id INTEGER NOT NULL,
        item_id INTEGER NOT NULL,
        item_name TEXT NOT NULL,
        quantity REAL NOT NULL,
        unit_price REAL NOT NULL,
        discount REAL NOT NULL DEFAULT 0,
        vat_rate REAL NOT NULL DEFAULT 0,
        vat_amount REAL NOT NULL DEFAULT 0,
        line_total REAL NOT NULL,
        FOREIGN KEY (invoice_id) REFERENCES invoices(id) ON DELETE CASCADE,
        FOREIGN KEY (item_id) REFERENCES items(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS stock_movements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        item_id INTEGER NOT NULL,
        type TEXT NOT NULL,
        quantity_change REAL NOT NULL,
        balance_after REAL NOT NULL,
        unit_cost REAL NOT NULL DEFAULT 0,
        reference_type TEXT NOT NULL DEFAULT 'manual',
        reference_id INTEGER,
        reference_number TEXT NOT NULL DEFAULT '',
        notes TEXT NOT NULL DEFAULT '',
        date TEXT NOT NULL,
        FOREIGN KEY (item_id) REFERENCES items(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS vouchers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        voucher_number TEXT NOT NULL UNIQUE,
        type TEXT NOT NULL,
        party_id INTEGER,
        cash_account_id INTEGER NOT NULL,
        counter_account_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        currency_code TEXT NOT NULL DEFAULT 'SAR',
        exchange_rate REAL NOT NULL DEFAULT 1.0,
        base_amount REAL NOT NULL,
        payment_method TEXT NOT NULL DEFAULT 'cash',
        date TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        journal_entry_id INTEGER,
        created_at TEXT NOT NULL,
        FOREIGN KEY (party_id) REFERENCES parties(id) ON DELETE SET NULL,
        FOREIGN KEY (cash_account_id) REFERENCES accounts(id),
        FOREIGN KEY (counter_account_id) REFERENCES accounts(id),
        FOREIGN KEY (journal_entry_id) REFERENCES journal_entries(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('CREATE INDEX IF NOT EXISTS idx_items_barcode ON items(barcode)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_invoices_date ON invoices(date)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_invoices_type ON invoices(type)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_journal_lines_acc ON journal_lines(account_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_journal_lines_party ON journal_lines(party_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_stock_movements_item ON stock_movements(item_id)');
  }

  static Future<void> seedDefaults(sqflite.DatabaseExecutor db) async {
    await db.insert('app_settings', {
      'id': 1,
      'app_title': 'المحاسب الذكي',
      'logo_path': '',
      'company_name': 'مؤسسة المحاسب الذكي للتجارة',
      'tax_number': '300000000000003',
      'phone': '0500000000',
      'address': 'الرياض - المملكة العربية السعودية',
      'default_currency_code': 'SAR',
      'default_vat_rate': 15.0,
      'vat_enabled': 1,
    }, conflictAlgorithm: sqflite.ConflictAlgorithm.ignore);

    final currencies = [
      {'code': 'SAR', 'name_ar': 'ريال سعودي', 'symbol': 'ر.س', 'exchange_rate': 1.0, 'is_base': 1},
      {'code': 'USD', 'name_ar': 'دولار أمريكي', 'symbol': '\$', 'exchange_rate': 3.75, 'is_base': 0},
      {'code': 'AED', 'name_ar': 'درهم إماراتي', 'symbol': 'د.إ', 'exchange_rate': 1.02, 'is_base': 0},
      {'code': 'EGP', 'name_ar': 'جنيه مصري', 'symbol': 'ج.م', 'exchange_rate': 0.08, 'is_base': 0},
      {'code': 'YER', 'name_ar': 'ريال يمني', 'symbol': 'ر.ي', 'exchange_rate': 0.015, 'is_base': 0},
    ];
    for (final c in currencies) {
      await db.insert('currencies', c, conflictAlgorithm: sqflite.ConflictAlgorithm.ignore);
    }

    final accounts = [
      {'code': '1101', 'name': 'الصندوق الرئيسي', 'type': 'asset', 'category': 'cash', 'is_system': 1},
      {'code': '1102', 'name': 'الحساب البنكي', 'type': 'asset', 'category': 'bank', 'is_system': 1},
      {'code': '1201', 'name': 'ذمم العملاء', 'type': 'asset', 'category': 'receivable', 'is_system': 1},
      {'code': '1301', 'name': 'مخزون البضاعة', 'type': 'asset', 'category': 'inventory', 'is_system': 1},
      {'code': '1401', 'name': 'ضريبة القيمة المضافة - مدخلات', 'type': 'asset', 'category': 'vat_input', 'is_system': 1},
      {'code': '2101', 'name': 'ذمم الموردين', 'type': 'liability', 'category': 'payable', 'is_system': 1},
      {'code': '2201', 'name': 'ضريبة القيمة المضافة - مخرجات', 'type': 'liability', 'category': 'vat_output', 'is_system': 1},
      {'code': '3101', 'name': 'رأس المال', 'type': 'equity', 'category': 'capital', 'is_system': 1},
      {'code': '3201', 'name': 'الأرصدة الافتتاحية', 'type': 'equity', 'category': 'other', 'is_system': 1},
      {'code': '4101', 'name': 'إيرادات المبيعات', 'type': 'revenue', 'category': 'sales', 'is_system': 1},
      {'code': '4102', 'name': 'مردودات المبيعات', 'type': 'revenue', 'category': 'sales_return', 'is_system': 1},
      {'code': '4201', 'name': 'إيرادات أخرى', 'type': 'revenue', 'category': 'other', 'is_system': 1},
      {'code': '5101', 'name': 'تكلفة المشتريات', 'type': 'expense', 'category': 'purchases', 'is_system': 1},
      {'code': '5102', 'name': 'مردودات المشتريات', 'type': 'expense', 'category': 'purchase_return', 'is_system': 1},
      {'code': '5201', 'name': 'مصروفات تشغيلية وعمومية', 'type': 'expense', 'category': 'expense_general', 'is_system': 1},
      {'code': '5202', 'name': 'رواتب وأجور', 'type': 'expense', 'category': 'expense_general', 'is_system': 1},
      {'code': '5203', 'name': 'إيجار ومرافق', 'type': 'expense', 'category': 'expense_general', 'is_system': 1},
      {'code': '5301', 'name': 'تسويات وفروقات المخزون', 'type': 'expense', 'category': 'inventory_adj', 'is_system': 1},
    ];
    for (final a in accounts) {
      await db.insert('accounts', a, conflictAlgorithm: sqflite.ConflictAlgorithm.ignore);
    }
  }
}
