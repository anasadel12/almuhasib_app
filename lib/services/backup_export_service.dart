import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../database/database_helper.dart';
import '../models/account_party_model.dart';
import '../models/inventory_model.dart';
import '../models/invoice_model.dart';
import '../models/report_models.dart';
import 'backup_crypto_service.dart';

class LocalBackupEntry {
  final String path;
  final String name;
  final DateTime modified;
  final int sizeBytes;
  final bool isEncrypted;

  const LocalBackupEntry({
    required this.path,
    required this.name,
    required this.modified,
    required this.sizeBytes,
    required this.isEncrypted,
  });
}

class BackupExportService {
  static const List<String> _backupTables = [
    'app_settings',
    'currencies',
    'accounts',
    'parties',
    'items',
    'journal_entries',
    'journal_lines',
    'invoices',
    'invoice_items',
    'stock_movements',
    'vouchers',
  ];

  static Future<Directory> getLocalBackupsDirectory() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final backupDir = Directory(p.join(docsDir.path, 'AlMuhasibBackups'));
    if (!await backupDir.exists()) {
      await backupDir.create(recursive: true);
    }
    return backupDir;
  }

  /// Builds the full database JSON payload.
  static Future<String> buildJsonPayload() async {
    final db = await DatabaseHelper.instance.database;
    final data = <String, dynamic>{};

    for (final table in _backupTables) {
      data[table] = await db.query(table);
    }

    final payload = {
      'app': 'AlMuhasibPro',
      'schema_version': 2,
      'exported_at': DateTime.now().toIso8601String(),
      'tables': data,
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Restores database from a plaintext JSON string inside a single atomic transaction.
  static Future<Map<String, int>> restoreFromJsonString(String plainJson) async {
    final decoded = jsonDecode(plainJson);
    if (decoded is! Map<String, dynamic> || decoded['tables'] is! Map<String, dynamic>) {
      throw Exception('تنسيق ملف النسخة الاحتياطية غير صالح');
    }

    final tables = decoded['tables'] as Map<String, dynamic>;
    final db = await DatabaseHelper.instance.database;
    final counts = <String, int>{};

    await db.execute('PRAGMA foreign_keys = OFF');
    try {
      await db.transaction((txn) async {
        for (final table in _backupTables.reversed) {
          await txn.delete(table);
        }

        for (final table in _backupTables) {
          final rows = (tables[table] as List<dynamic>?) ?? const [];
          var count = 0;
          for (final row in rows) {
            if (row is Map<String, dynamic>) {
              await txn.insert(table, row);
              count++;
            }
          }
          counts[table] = count;
        }
      });
    } finally {
      await db.execute('PRAGMA foreign_keys = ON');
    }

    return counts;
  }

  /// Creates an AES-256-CBC + HMAC-SHA256 encrypted local backup (.almbak).
  static Future<String> exportEncryptedLocalBackup({
    required String password,
    bool shareAfterSave = false,
  }) async {
    final plainJson = await buildJsonPayload();
    final encrypted = BackupCryptoService.encryptBackup(
      plainJson: plainJson,
      password: password,
    );
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
    final fileName = 'almuhasib_secure_$stamp.almbak';

    return _saveTextOrBytes(
      fileName: fileName,
      bytes: utf8.encode(encrypted),
      shareAfterSave: shareAfterSave,
      mimeType: 'application/octet-stream',
    );
  }

  /// Exports entire SQLite database as plain JSON.
  static Future<String> exportJsonBackup({bool shareAfterSave = false}) async {
    final jsonString = await buildJsonPayload();
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
    final fileName = 'almuhasib_backup_$stamp.json';

    return _saveTextOrBytes(
      fileName: fileName,
      bytes: utf8.encode(jsonString),
      shareAfterSave: shareAfterSave,
      mimeType: 'application/json',
    );
  }

  static Future<List<LocalBackupEntry>> listLocalBackups() async {
    final dir = await getLocalBackupsDirectory();
    final entities = await dir.list().toList();
    final entries = <LocalBackupEntry>[];
    for (final entity in entities) {
      if (entity is File) {
        final name = p.basename(entity.path);
        if (name.endsWith('.almbak') || name.endsWith('.json') || name.endsWith('.db')) {
          final stat = await entity.stat();
          entries.add(LocalBackupEntry(
            path: entity.path,
            name: name,
            modified: stat.modified,
            sizeBytes: stat.size,
            isEncrypted: name.endsWith('.almbak'),
          ));
        }
      }
    }
    entries.sort((a, b) => b.modified.compareTo(a.modified));
    return entries;
  }

  static Future<Map<String, int>> restoreFromLocalFile({
    required String filePath,
    String? password,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw Exception('ملف النسخة الاحتياطية غير موجود');
    }
    final raw = await file.readAsString();
    final plainJson = BackupCryptoService.decryptBackupIfNeeded(
      rawContent: raw,
      password: password,
    );
    return restoreFromJsonString(plainJson);
  }

  /// Picks an external .almbak or .json backup file and restores it.
  static Future<Map<String, int>> pickAndImportBackup({
    Future<String?> Function()? askPassword,
  }) async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.any,
    );
    if (picked == null || picked.files.single.path == null) {
      throw Exception('لم يتم اختيار أي ملف نسخ احتياطي');
    }

    final file = File(picked.files.single.path!);
    final raw = await file.readAsString();
    final decoded = jsonDecode(raw);
    String? password;
    if (decoded is Map<String, dynamic> && decoded['format'] == BackupCryptoService.magicFormat) {
      if (askPassword != null) {
        password = await askPassword();
      }
    }
    final plainJson = BackupCryptoService.decryptBackupIfNeeded(
      rawContent: raw,
      password: password,
    );
    return restoreFromJsonString(plainJson);
  }

  /// Exports the raw SQLite .db file.
  static Future<String> exportSqliteDatabase({bool shareAfterSave = false}) async {
    final db = await DatabaseHelper.instance.database;
    await db.rawQuery('PRAGMA wal_checkpoint(FULL)');
    final dbPath = await DatabaseHelper.instance.getDatabasePath();
    final bytes = await File(dbPath).readAsBytes();
    final fileName = 'almuhasib_db_${DateTime.now().millisecondsSinceEpoch}.db';

    return _saveTextOrBytes(
      fileName: fileName,
      bytes: bytes,
      shareAfterSave: shareAfterSave,
      mimeType: 'application/octet-stream',
    );
  }

  /// Imports and replaces the active SQLite .db file after validating SQLite header.
  static Future<void> importSqliteDatabase() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.any);
    if (picked == null || picked.files.single.path == null) {
      throw Exception('لم يتم اختيار أي ملف قاعدة بيانات');
    }

    final path = picked.files.single.path!;
    final file = File(path);
    final headerBytes = await file.openRead(0, 16).first;
    final header = ascii.decode(headerBytes, allowInvalid: true);
    if (!header.startsWith('SQLite format 3')) {
      throw Exception('الملف المختار ليس قاعدة بيانات SQLite صالحة (قد يكون مشفراً أو تالفاً)');
    }

    await DatabaseHelper.instance.replaceDatabaseFile(path);
  }

  /// Exports Invoices, Items, Parties, and Trial Balance to Excel (.xlsx).
  static Future<String> exportExcelReport({
    required List<InvoiceModel> invoices,
    required List<ItemModel> items,
    required List<PartyModel> parties,
    required FinancialSummary? summary,
    bool shareAfterSave = false,
  }) async {
    final excel = Excel.createExcel();

    final invSheet = excel['الفواتير'];
    excel.delete('Sheet1');
    invSheet.appendRow([
      TextCellValue('رقم الفاتورة'),
      TextCellValue('النوع'),
      TextCellValue('التاريخ'),
      TextCellValue('الطرف'),
      TextCellValue('العملة'),
      TextCellValue('الضريبة'),
      TextCellValue('الإجمالي'),
      TextCellValue('المدفوع'),
      TextCellValue('المتبقي'),
    ]);
    for (final inv in invoices) {
      invSheet.appendRow([
        TextCellValue(inv.invoiceNumber),
        TextCellValue(inv.typeArabic),
        TextCellValue(inv.date),
        TextCellValue(inv.partyName ?? 'نقدي'),
        TextCellValue(inv.currencyCode),
        DoubleCellValue(inv.vatAmount),
        DoubleCellValue(inv.totalAmount),
        DoubleCellValue(inv.paidAmount),
        DoubleCellValue(inv.remainingAmount),
      ]);
    }

    final itemSheet = excel['الأصناف والمخزون'];
    itemSheet.appendRow([
      TextCellValue('SKU'),
      TextCellValue('الباركود'),
      TextCellValue('اسم الصنف'),
      TextCellValue('التصنيف'),
      TextCellValue('سعر الشراء'),
      TextCellValue('سعر البيع'),
      TextCellValue('الكمية الحالية'),
      TextCellValue('حد التنبيه'),
    ]);
    for (final item in items) {
      itemSheet.appendRow([
        TextCellValue(item.sku),
        TextCellValue(item.barcode),
        TextCellValue(item.name),
        TextCellValue(item.category),
        DoubleCellValue(item.purchasePrice),
        DoubleCellValue(item.salePrice),
        DoubleCellValue(item.stockQty),
        DoubleCellValue(item.minStock),
      ]);
    }

    final partySheet = excel['العملاء والموردين'];
    partySheet.appendRow([
      TextCellValue('الاسم'),
      TextCellValue('النوع'),
      TextCellValue('الهاتف'),
      TextCellValue('الرقم الضريبي'),
      TextCellValue('الرصيد'),
    ]);
    for (final party in parties) {
      partySheet.appendRow([
        TextCellValue(party.name),
        TextCellValue(party.typeArabic),
        TextCellValue(party.phone),
        TextCellValue(party.taxNumber),
        DoubleCellValue(party.balance),
      ]);
    }

    if (summary != null) {
      final tbSheet = excel['ميزان المراجعة'];
      tbSheet.appendRow([
        TextCellValue('رمز الحساب'),
        TextCellValue('اسم الحساب'),
        TextCellValue('إجمالي المدين'),
        TextCellValue('إجمالي الدائن'),
        TextCellValue('رصيد مدين'),
        TextCellValue('رصيد دائن'),
      ]);
      for (final row in summary.trialBalance) {
        tbSheet.appendRow([
          TextCellValue(row.code),
          TextCellValue(row.name),
          DoubleCellValue(row.totalDebit),
          DoubleCellValue(row.totalCredit),
          DoubleCellValue(row.netDebit),
          DoubleCellValue(row.netCredit),
        ]);
      }
    }

    final encoded = excel.encode();
    if (encoded == null) {
      throw Exception('تعذر إنشاء ملف Excel');
    }

    final fileName = 'almuhasib_report_${DateTime.now().millisecondsSinceEpoch}.xlsx';
    return _saveTextOrBytes(
      fileName: fileName,
      bytes: encoded,
      shareAfterSave: shareAfterSave,
      mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
  }

  /// Exports a UTF-8 BOM CSV file (Excel-compatible Arabic text).
  static Future<String> exportItemsCsv({
    required List<ItemModel> items,
    bool shareAfterSave = false,
  }) async {
    final rows = <List<dynamic>>[
      ['SKU', 'الباركود', 'الاسم', 'التصنيف', 'الوحدة', 'سعر الشراء', 'سعر البيع', 'الكمية', 'حد التنبيه'],
      ...items.map((i) => [
            i.sku,
            i.barcode,
            i.name,
            i.category,
            i.unit,
            i.purchasePrice,
            i.salePrice,
            i.stockQty,
            i.minStock,
          ]),
    ];
    final csvData = const ListToCsvConverter().convert(rows);
    final bomBytes = [0xEF, 0xBB, 0xBF, ...utf8.encode(csvData)];
    final fileName = 'almuhasib_items_${DateTime.now().millisecondsSinceEpoch}.csv';

    return _saveTextOrBytes(
      fileName: fileName,
      bytes: bomBytes,
      shareAfterSave: shareAfterSave,
      mimeType: 'text/csv',
    );
  }

  static Future<String> _saveTextOrBytes({
    required String fileName,
    required List<int> bytes,
    required bool shareAfterSave,
    required String mimeType,
  }) async {
    if (shareAfterSave) {
      final tempDir = await getTemporaryDirectory();
      final tempFile = File(p.join(tempDir.path, fileName));
      await tempFile.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(tempFile.path, mimeType: mimeType)], text: fileName);
      return tempFile.path;
    }

    final backupDir = await getLocalBackupsDirectory();
    final target = File(p.join(backupDir.path, fileName));
    await target.writeAsBytes(bytes, flush: true);

    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      final outputPath = await FilePicker.platform.saveFile(
        dialogTitle: 'حفظ الملف',
        fileName: fileName,
      );
      if (outputPath != null) {
        final outFile = File(outputPath);
        await outFile.writeAsBytes(bytes, flush: true);
        return outFile.path;
      }
    }

    return target.path;
  }
}
