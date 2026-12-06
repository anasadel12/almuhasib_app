import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';
import '../models/settings_model.dart';
import '../providers/app_provider.dart';
import '../services/backup_crypto_service.dart';
import '../services/backup_export_service.dart';
import '../services/google_drive_service.dart';
import '../services/security_service.dart';
import '../services/share_bluetooth_service.dart';
import '../widgets/app_logo_widget.dart';

class SettingsBackupScreen extends StatefulWidget {
  const SettingsBackupScreen({super.key});

  @override
  State<SettingsBackupScreen> createState() => _SettingsBackupScreenState();
}

class _SettingsBackupScreenState extends State<SettingsBackupScreen> {
  late TextEditingController _appTitleCtrl;
  late TextEditingController _companyCtrl;
  late TextEditingController _taxCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _addressCtrl;
  late TextEditingController _vatCtrl;

  String _logoPath = '';
  bool _vatEnabled = true;
  String _defaultCurrency = 'SAR';
  bool _initialized = false;
  bool _busy = false;

  // Security state
  SecurityAuditResult? _audit;
  bool _bioAvailable = false;
  bool _bioEnabled = false;
  bool _screenShield = true;
  int _autoLockMinutes = 2;

  // Backups state
  List<LocalBackupEntry> _localBackups = [];
  GoogleSignInAccount? _googleUser;
  List<DriveBackupFile> _driveBackups = [];

  // Bluetooth printers
  List<BluetoothInfo> _pairedPrinters = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      final s = context.read<AppProvider>().settings;
      _appTitleCtrl = TextEditingController(text: s.appTitle);
      _logoPath = s.logoPath;
      _companyCtrl = TextEditingController(text: s.companyName);
      _taxCtrl = TextEditingController(text: s.taxNumber);
      _phoneCtrl = TextEditingController(text: s.phone);
      _addressCtrl = TextEditingController(text: s.address);
      _vatCtrl = TextEditingController(text: s.defaultVatRate.toString());
      _vatEnabled = s.vatEnabled;
      _defaultCurrency = s.defaultCurrencyCode;
      _initialized = true;
      _refreshSecurityAndBackups();
    }
  }

  @override
  void dispose() {
    _appTitleCtrl.dispose();
    _companyCtrl.dispose();
    _taxCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _vatCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshSecurityAndBackups() async {
    final audit = await SecurityService.instance.runSecurityAudit();
    final bioAvail = await SecurityService.instance.isBiometricAvailable();
    final bioEnabled = await SecurityService.instance.isBiometricEnabled();
    final shield = await SecurityService.instance.isScreenShieldEnabled();
    final autoLock = await SecurityService.instance.getAutoLockMinutes();
    final locals = await BackupExportService.listLocalBackups();
    final gUser = await GoogleDriveService.instance.signInSilently();

    if (!mounted) return;
    setState(() {
      _audit = audit;
      _bioAvailable = bioAvail;
      _bioEnabled = bioEnabled;
      _screenShield = shield;
      _autoLockMinutes = autoLock;
      _localBackups = locals;
      _googleUser = gUser;
    });
  }

  Future<void> _pickLogo(AppProvider provider) async {
    String? sourcePath;
    if (Platform.isAndroid || Platform.isIOS) {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512);
      sourcePath = picked?.path;
    } else {
      final picked = await FilePicker.platform.pickFiles(type: FileType.image);
      sourcePath = picked?.files.single.path;
    }
    if (sourcePath == null) return;

    final docs = await getApplicationDocumentsDirectory();
    final ext = p.extension(sourcePath).isEmpty ? '.png' : p.extension(sourcePath);
    final destPath = p.join(docs.path, 'custom_app_logo$ext');
    await File(sourcePath).copy(destPath);

    setState(() => _logoPath = destPath);
    await _saveSettings(provider);
  }

  Future<void> _saveSettings(AppProvider provider) async {
    final updated = provider.settings.copyWith(
      appTitle: _appTitleCtrl.text.trim().isEmpty ? 'المحاسب الذكي' : _appTitleCtrl.text.trim(),
      logoPath: _logoPath,
      companyName: _companyCtrl.text.trim(),
      taxNumber: _taxCtrl.text.trim(),
      phone: _phoneCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
      defaultCurrencyCode: _defaultCurrency,
      defaultVatRate: double.tryParse(_vatCtrl.text) ?? 15.0,
      vatEnabled: _vatEnabled,
    );
    await provider.saveSettings(updated);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ الهوية والإعدادات بنجاح')),
      );
    }
  }

  Future<String?> _askPasswordDialog({required String title, required String hint}) async {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(labelText: hint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
  }

  Future<void> _setupOrChangePin() async {
    final p1 = await _askPasswordDialog(
      title: 'تعيين رمز الحماية (PIN)',
      hint: 'أدخل 4 أرقام أو أحرف على الأقل',
    );
    if (p1 == null || p1.isEmpty) return;
    if (p1.length < 4) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الرمز قصير جداً (4 خانات على الأقل)'), backgroundColor: AppColors.danger),
        );
      }
      return;
    }
    final p2 = await _askPasswordDialog(
      title: 'تأكيد رمز الحماية',
      hint: 'أعد إدخال الرمز للتأكيد',
    );
    if (p1 != p2) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الرمزان غير متطابقين'), backgroundColor: AppColors.danger),
        );
      }
      return;
    }
    await SecurityService.instance.setPin(p1);
    await _refreshSecurityAndBackups();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تفعيل رمز الحماية (PBKDF2) بنجاح')),
      );
    }
  }

  Future<void> _runBusy(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: AppColors.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirmRestore(String warning) async {
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد استعادة قاعدة البيانات'),
        content: Text(warning),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.warning),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('استبدال واستعادة'),
          ),
        ],
      ),
    );
    return res == true;
  }

  Future<void> _showCurrencyDialog(AppProvider provider, [CurrencyModel? existing]) async {
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final nameCtrl = TextEditingController(text: existing?.nameAr ?? '');
    final symCtrl = TextEditingController(text: existing?.symbol ?? '');
    final rateCtrl = TextEditingController(text: (existing?.exchangeRate ?? 1.0).toString());

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'إضافة عملة جديدة' : 'تعديل عملة ${existing.code}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: codeCtrl,
              enabled: existing == null,
              decoration: const InputDecoration(labelText: 'رمز العملة (مثل USD)'),
            ),
            const SizedBox(height: 8),
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'الاسم بالعربية')),
            const SizedBox(height: 8),
            TextField(controller: symCtrl, decoration: const InputDecoration(labelText: 'الرمز المختصر')),
            const SizedBox(height: 8),
            TextField(
              controller: rateCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'سعر الصرف مقابل العملة الأساسية'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            onPressed: () async {
              if (codeCtrl.text.trim().isEmpty || nameCtrl.text.trim().isEmpty) return;
              await provider.saveCurrency(CurrencyModel(
                code: codeCtrl.text.trim().toUpperCase(),
                nameAr: nameCtrl.text.trim(),
                symbol: symCtrl.text.trim().isEmpty ? codeCtrl.text.trim() : symCtrl.text.trim(),
                exchangeRate: double.tryParse(rateCtrl.text) ?? 1.0,
                isBase: existing?.isBase ?? false,
              ));
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          if (_busy) const LinearProgressIndicator(),

          // 1. SECURITY & ANTI-TAMPERING SECTION
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'الأمان والحماية من الاختراقات',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary),
                      ),
                      IconButton(
                        icon: const Icon(Icons.verified_user_outlined, color: AppColors.primary),
                        tooltip: 'تحديث الفحص الأمني',
                        onPressed: _refreshSecurityAndBackups,
                      ),
                    ],
                  ),
                  if (_audit != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (_audit!.warnings.isEmpty ? AppColors.success : AppColors.warning)
                            .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _audit!.isDatabaseEncrypted
                                ? '✓ قاعدة البيانات مشفرة بـ SQLCipher AES-256 + Android Keystore'
                                : '• وضع سطح المكتب (SQLite محلي) — على أندرويد يعمل بتشفير SQLCipher',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          for (final w in _audit!.warnings)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text('⚠ $w', style: const TextStyle(fontSize: 12, color: AppColors.danger)),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.pin_outlined, color: AppColors.primary),
                    title: Text(_audit?.isPinConfigured == true ? 'رمز الحماية (PIN) مفعّل' : 'تفعيل رمز حماية للتطبيق (PIN)'),
                    subtitle: const Text('تشفير PBKDF2-HMAC-SHA256 مع حظر المحاولات المتكررة'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ElevatedButton(
                          onPressed: _setupOrChangePin,
                          child: Text(_audit?.isPinConfigured == true ? 'تغيير' : 'تفعيل'),
                        ),
                        if (_audit?.isPinConfigured == true)
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                            onPressed: () async {
                              await SecurityService.instance.removePin();
                              await _refreshSecurityAndBackups();
                            },
                          ),
                      ],
                    ),
                  ),
                  if (_bioAvailable)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('فتح التطبيق بالبصمة / بصمة الوجه'),
                      value: _bioEnabled,
                      onChanged: _audit?.isPinConfigured == true
                          ? (v) async {
                              await SecurityService.instance.setBiometricEnabled(v);
                              setState(() => _bioEnabled = v);
                            }
                          : null,
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('منع لقطات الشاشة وتسجيل الشاشة (FLAG_SECURE)'),
                    subtitle: const Text('يخفي محتوى التطبيق في قائمة التطبيقات المفتوحة على Android'),
                    value: _screenShield,
                    onChanged: (v) async {
                      await SecurityService.instance.setScreenShield(v);
                      setState(() => _screenShield = v);
                    },
                  ),
                  DropdownButtonFormField<int>(
                    value: _autoLockMinutes,
                    decoration: const InputDecoration(labelText: 'القفل التلقائي عند الخروج من التطبيق'),
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('فوري عند الخروج')),
                      DropdownMenuItem(value: 1, child: Text('بعد دقيقة واحدة')),
                      DropdownMenuItem(value: 2, child: Text('بعد دقيقتين')),
                      DropdownMenuItem(value: 5, child: Text('بعد 5 دقائق')),
                      DropdownMenuItem(value: 15, child: Text('بعد 15 دقيقة')),
                    ],
                    onChanged: (v) async {
                      if (v != null) {
                        await SecurityService.instance.setAutoLockMinutes(v);
                        setState(() => _autoLockMinutes = v);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 2. BRANDING SECTION (CUSTOM APP NAME & LOGO INSIDE + OUTSIDE GUIDE)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'تخصيص اسم التطبيق والشعار (اللوجو)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      AppLogoWidget(logoPath: _logoPath, size: 64, borderRadius: 12),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              children: [
                                ElevatedButton.icon(
                                  onPressed: () => _pickLogo(provider),
                                  icon: const Icon(Icons.image_outlined, size: 18),
                                  label: const Text('اختيار لوجو من الجهاز'),
                                ),
                                if (_logoPath.isNotEmpty)
                                  TextButton(
                                    onPressed: () async {
                                      setState(() => _logoPath = '');
                                      await _saveSettings(provider);
                                    },
                                    child: const Text('استعادة الافتراضي'),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'يظهر اللوجو والاسم داخل التطبيق، في شاشة القفل، وفي ترويسة فواتير PDF.',
                              style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _appTitleCtrl,
                    decoration: const InputDecoration(labelText: 'اسم التطبيق الظاهر بالداخل'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _companyCtrl,
                    decoration: const InputDecoration(labelText: 'اسم الشركة / المؤسسة (في الفواتير)'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _taxCtrl,
                          decoration: const InputDecoration(labelText: 'الرقم الضريبي'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _phoneCtrl,
                          decoration: const InputDecoration(labelText: 'رقم الهاتف'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _addressCtrl,
                    decoration: const InputDecoration(labelText: 'العنوان'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: provider.currencies.any((c) => c.code == _defaultCurrency)
                              ? _defaultCurrency
                              : null,
                          decoration: const InputDecoration(labelText: 'العملة الأساسية'),
                          items: provider.currencies
                              .map((c) => DropdownMenuItem(
                                    value: c.code,
                                    child: Text('${c.nameAr} (${c.code})'),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _defaultCurrency = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _vatCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'نسبة الضريبة %'),
                        ),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('تفعيل ضريبة القيمة المضافة (VAT)'),
                    value: _vatEnabled,
                    onChanged: (v) => setState(() => _vatEnabled = v),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _saveSettings(provider),
                    icon: const Icon(Icons.save),
                    label: const Text('حفظ الهوية والإعدادات'),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'لتغيير اسم وأيقونة التطبيق من الخارج (على شاشة الهاتف قبل تثبيت APK): عدّل branding/app_branding.json واستبدل branding/logo.png ثم شغّل tool/apply_branding.ps1 قبل بناء الـ APK.',
                      style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 3. LOCAL BACKUPS (ENCRYPTED .almbak + JSON + SQLite + Excel)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'النسخ الاحتياطي المحلي (100% بدون إنترنت)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ElevatedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _runBusy(() async {
                                  final pass = await _askPasswordDialog(
                                    title: 'تشفير النسخة الاحتياطية (AES-256)',
                                    hint: 'أدخل كلمة مرور للنسخة (4 أحرف فأكثر)',
                                  );
                                  if (pass == null || pass.isEmpty) return;
                                  final path = await BackupExportService.exportEncryptedLocalBackup(
                                    password: pass,
                                  );
                                  await _refreshSecurityAndBackups();
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('تم حفظ النسخة المشفرة في: $path')),
                                    );
                                  }
                                }),
                        icon: const Icon(Icons.enhanced_encryption),
                        label: const Text('نسخة محلية مشفرة (.almbak)'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _runBusy(() async {
                                  final ok = await _confirmRestore(
                                    'سيتم استبدال البيانات الحالية بمحتوى الملف المختار.',
                                  );
                                  if (!ok) return;
                                  await BackupExportService.pickAndImportBackup(
                                    askPassword: () => _askPasswordDialog(
                                      title: 'فك تشفير النسخة',
                                      hint: 'أدخل كلمة مرور النسخة الاحتياطية',
                                    ),
                                  );
                                  await provider.refreshAll();
                                  await _refreshSecurityAndBackups();
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('تمت الاستعادة بنجاح')),
                                    );
                                  }
                                }),
                        icon: const Icon(Icons.upload_file),
                        label: const Text('استيراد ملف خارجي'),
                      ),
                    ],
                  ),
                  if (_localBackups.isNotEmpty) ...[
                    const Divider(height: 20),
                    const Text('النسخ المحفوظة محلياً:', style: TextStyle(fontWeight: FontWeight.bold)),
                    ..._localBackups.take(8).map((b) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            b.isEncrypted ? Icons.lock : Icons.description_outlined,
                            color: b.isEncrypted ? AppColors.success : AppColors.primary,
                          ),
                          title: Text(b.name, style: const TextStyle(fontSize: 13)),
                          subtitle: Text(
                            '${AppFormatters.dateTimeFromIso(b.modified.toIso8601String())} • ${(b.sizeBytes / 1024).toStringAsFixed(1)} KB',
                            style: const TextStyle(fontSize: 11),
                          ),
                          trailing: TextButton(
                            onPressed: _busy
                                ? null
                                : () => _runBusy(() async {
                                      final ok = await _confirmRestore('استعادة النسخة ${b.name}؟');
                                      if (!ok) return;
                                      String? pass;
                                      if (b.isEncrypted) {
                                        pass = await _askPasswordDialog(
                                          title: 'فك تشفير النسخة',
                                          hint: 'أدخل كلمة المرور',
                                        );
                                        if (pass == null) return;
                                      }
                                      await BackupExportService.restoreFromLocalFile(
                                        filePath: b.path,
                                        password: pass,
                                      );
                                      await provider.refreshAll();
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(content: Text('تمت الاستعادة من النسخة المحلية')),
                                        );
                                      }
                                    }),
                            child: const Text('استعادة'),
                          ),
                        )),
                  ],
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.table_view_outlined, color: AppColors.success),
                    title: const Text('تصدير تقارير Excel (.xlsx) و CSV'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => _runBusy(() async {
                                    final path = await BackupExportService.exportExcelReport(
                                      invoices: provider.invoices,
                                      items: provider.items,
                                      parties: provider.parties,
                                      summary: provider.summary,
                                    );
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('تم التصدير: $path')),
                                      );
                                    }
                                  }),
                          child: const Text('Excel'),
                        ),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => _runBusy(() async {
                                    final path = await BackupExportService.exportItemsCsv(items: provider.items);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('تم التصدير: $path')),
                                      );
                                    }
                                  }),
                          child: const Text('CSV'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 4. GOOGLE DRIVE CLOUD BACKUP (ENCRYPTED)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'النسخ الاحتياطي السحابي (Google Drive)',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary),
                      ),
                      if (_googleUser != null)
                        TextButton(
                          onPressed: () async {
                            await GoogleDriveService.instance.signOut();
                            setState(() {
                              _googleUser = null;
                              _driveBackups = [];
                            });
                          },
                          child: const Text('تسجيل الخروج'),
                        ),
                    ],
                  ),
                  Text(
                    _googleUser == null
                        ? 'يعمل التطبيق بالكامل بدون إنترنت، وعند الرغبة يمكنك رفع نسخة مشفرة إلى حسابك في Google Drive.'
                        : 'الحساب المتصل: ${_googleUser!.email}',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (_googleUser == null)
                        ElevatedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _runBusy(() async {
                                    final online = await GoogleDriveService.hasInternetConnection();
                                    if (!online) {
                                      throw Exception('لا يوجد اتصال بالإنترنت حالياً للربط مع Google Drive');
                                    }
                                    final user = await GoogleDriveService.instance.signIn();
                                    if (user != null) {
                                      final list = await GoogleDriveService.instance.listBackups();
                                      setState(() {
                                        _googleUser = user;
                                        _driveBackups = list;
                                      });
                                    }
                                  }),
                          icon: const Icon(Icons.cloud_outlined),
                          label: const Text('ربط حساب Google Drive'),
                        )
                      else ...[
                        ElevatedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _runBusy(() async {
                                    final online = await GoogleDriveService.hasInternetConnection();
                                    if (!online) throw Exception('لا يوجد اتصال بالإنترنت حالياً');
                                    final pass = await _askPasswordDialog(
                                      title: 'تشفير النسخة قبل الرفع إلى Drive',
                                      hint: 'أدخل كلمة مرور النسخة (AES-256)',
                                    );
                                    if (pass == null || pass.isEmpty) return;
                                    final plain = await BackupExportService.buildJsonPayload();
                                    final encrypted = BackupCryptoService.encryptBackup(
                                      plainJson: plain,
                                      password: pass,
                                    );
                                    final stamp = DateTime.now()
                                        .toIso8601String()
                                        .replaceAll(':', '-')
                                        .split('.')
                                        .first;
                                    await GoogleDriveService.instance.uploadBackup(
                                      fileName: 'almuhasib_drive_$stamp.almbak',
                                      content: encrypted,
                                    );
                                    final list = await GoogleDriveService.instance.listBackups();
                                    setState(() => _driveBackups = list);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(content: Text('تم رفع النسخة المشفرة إلى Google Drive بنجاح')),
                                      );
                                    }
                                  }),
                          icon: const Icon(Icons.cloud_upload_outlined),
                          label: const Text('رفع نسخة مشفرة الآن'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () => _runBusy(() async {
                                    final list = await GoogleDriveService.instance.listBackups();
                                    setState(() => _driveBackups = list);
                                  }),
                          icon: const Icon(Icons.refresh),
                          label: const Text('تحديث القائمة'),
                        ),
                      ],
                    ],
                  ),
                  if (_driveBackups.isNotEmpty) ...[
                    const Divider(height: 20),
                    ..._driveBackups.map((f) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.cloud_done, color: AppColors.primary),
                          title: Text(f.name, style: const TextStyle(fontSize: 13)),
                          subtitle: Text(
                            '${f.modifiedTime != null ? AppFormatters.dateTimeFromIso(f.modifiedTime!.toIso8601String()) : ''} • ${(f.sizeBytes / 1024).toStringAsFixed(1)} KB',
                            style: const TextStyle(fontSize: 11),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => _runBusy(() async {
                                          final ok = await _confirmRestore('استعادة النسخة السحابية ${f.name}؟');
                                          if (!ok) return;
                                          final pass = await _askPasswordDialog(
                                            title: 'فك تشفير نسخة Drive',
                                            hint: 'أدخل كلمة مرور النسخة',
                                          );
                                          if (pass == null) return;
                                          final raw = await GoogleDriveService.instance.downloadBackupContent(f.id);
                                          final plain = BackupCryptoService.decryptBackupIfNeeded(
                                            rawContent: raw,
                                            password: pass,
                                          );
                                          await BackupExportService.restoreFromJsonString(plain);
                                          await provider.refreshAll();
                                          if (mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(content: Text('تمت الاستعادة من Google Drive بنجاح')),
                                            );
                                          }
                                        }),
                                child: const Text('استعادة'),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                                onPressed: _busy
                                    ? null
                                    : () => _runBusy(() async {
                                          await GoogleDriveService.instance.deleteBackup(f.id);
                                          final list = await GoogleDriveService.instance.listBackups();
                                          setState(() => _driveBackups = list);
                                        }),
                              ),
                            ],
                          ),
                        )),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 5. CURRENCIES
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'العملات وأسعار الصرف',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary),
                      ),
                      TextButton.icon(
                        onPressed: () => _showCurrencyDialog(provider),
                        icon: const Icon(Icons.add),
                        label: const Text('إضافة عملة'),
                      ),
                    ],
                  ),
                  ...provider.currencies.map(
                    (c) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${c.nameAr} (${c.code})'),
                      subtitle: Text('الرمز: ${c.symbol} • سعر الصرف: ${c.exchangeRate}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _showCurrencyDialog(provider, c),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (ShareBluetoothService.isBluetoothThermalSupported) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'طابعة البلوتوث الحرارية (Android)',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            final printers = await ShareBluetoothService.getPairedPrinters();
                            setState(() => _pairedPrinters = printers);
                          },
                          icon: const Icon(Icons.bluetooth_searching),
                          label: const Text('بحث'),
                        ),
                      ],
                    ),
                    if (provider.settings.printerName != null)
                      Text('الطابعة المحددة: ${provider.settings.printerName} (${provider.settings.printerMac})'),
                    ..._pairedPrinters.map(
                      (p) => ListTile(
                        leading: const Icon(Icons.print),
                        title: Text(p.name),
                        subtitle: Text(p.macAdress),
                        onTap: () async {
                          final ok = await ShareBluetoothService.connectPrinter(p.macAdress);
                          if (ok) {
                            await provider.saveSettings(
                              provider.settings.copyWith(
                                printerMac: p.macAdress,
                                printerName: p.name,
                              ),
                            );
                          }
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(ok ? 'تم التوصيل بـ ${p.name}' : 'فشل الاتصال بالطابعة'),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                child: const Icon(Icons.code, color: AppColors.primary),
              ),
              title: Text(
                provider.settings.appTitle,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text('تطوير المهندس أنس عادل\nالإصدار 1.0.0 • يعمل محلياً بتشفير SQLCipher'),
              isThreeLine: true,
            ),
          ),
        ],
      ),
    );
  }
}
