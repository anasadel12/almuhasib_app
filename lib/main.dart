import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'providers/app_provider.dart';
import 'screens/accounting_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/inventory_screen.dart';
import 'screens/invoice_form_screen.dart';
import 'screens/invoices_screen.dart';
import 'screens/lock_screen.dart';
import 'screens/parties_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/settings_backup_screen.dart';
import 'services/security_service.dart';
import 'widgets/app_logo_widget.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SecurityService.instance.applyPlatformScreenShield();
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppProvider()..initialize(),
      child: const AlMuhasibApp(),
    ),
  );
}

class AlMuhasibApp extends StatefulWidget {
  const AlMuhasibApp({super.key});

  @override
  State<AlMuhasibApp> createState() => _AlMuhasibAppState();
}

class _AlMuhasibAppState extends State<AlMuhasibApp> with WidgetsBindingObserver {
  bool _checkedLock = false;
  bool _isLocked = false;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkInitialLock();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _checkInitialLock() async {
    final hasPin = await SecurityService.instance.hasPinConfigured();
    if (mounted) {
      setState(() {
        _isLocked = hasPin;
        _checkedLock = true;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed && _pausedAt != null) {
      final hasPin = await SecurityService.instance.hasPinConfigured();
      if (!hasPin) return;
      final timeoutMinutes = await SecurityService.instance.getAutoLockMinutes();
      final elapsed = DateTime.now().difference(_pausedAt!);
      if (timeoutMinutes == 0 || elapsed.inMinutes >= timeoutMinutes) {
        if (mounted) setState(() => _isLocked = true);
      }
      _pausedAt = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final appTitle = context.select<AppProvider, String>((p) => p.settings.appTitle);

    return MaterialApp(
      title: appTitle,
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light(),
      home: !_checkedLock
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : _isLocked
              ? LockScreen(onUnlocked: () => setState(() => _isLocked = false))
              : HomeShell(onLockNow: () => setState(() => _isLocked = true)),
    );
  }
}

class HomeShell extends StatefulWidget {
  final VoidCallback onLockNow;

  const HomeShell({super.key, required this.onLockNow});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  static const _titles = [
    'لوحة التحكم',
    'المبيعات والمشتريات',
    'المخزون والأصناف',
    'العملاء والموردين',
    'القيود والسندات والنقدية',
    'الحسابات التجميعية والتقارير',
    'الأمان والتخصيص والنسخ الاحتياطي',
  ];

  void _openInvoiceForm(String type) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => InvoiceFormScreen(initialType: type)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final isWide = MediaQuery.of(context).size.width >= 860;

    final screens = [
      DashboardScreen(
        onNavigateTab: (idx) => setState(() => _selectedIndex = idx),
        onOpenNewSale: () => _openInvoiceForm('sale'),
        onOpenNewPurchase: () => _openInvoiceForm('purchase'),
        onOpenNewVoucher: () => setState(() => _selectedIndex = 4),
      ),
      const InvoicesScreen(),
      const InventoryScreen(),
      const PartiesScreen(),
      const AccountingScreen(),
      const ReportsScreen(),
      const SettingsBackupScreen(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            AppLogoWidget(logoPath: provider.settings.logoPath, size: 30, borderRadius: 6),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _selectedIndex == 0 ? provider.settings.appTitle : _titles[_selectedIndex],
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.lock_outline),
            tooltip: 'قفل التطبيق فوراً',
            onPressed: () async {
              final hasPin = await SecurityService.instance.hasPinConfigured();
              if (!mounted) return;
              if (hasPin) {
                widget.onLockNow();
              } else {
                setState(() => _selectedIndex = 6);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('يرجى تعيين رمز الحماية (PIN) أولاً من قسم الأمان')),
                );
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث البيانات',
            onPressed: () => context.read<AppProvider>().refreshAll(),
          ),
          if (!isWide)
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'الإعدادات والأمان والنسخ الاحتياطي',
              onPressed: () => setState(() => _selectedIndex = 6),
            ),
        ],
      ),
      body: Row(
        children: [
          if (isWide)
            NavigationRail(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
              labelType: NavigationRailLabelType.all,
              backgroundColor: Colors.white,
              destinations: const [
                NavigationRailDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(Icons.dashboard),
                  label: Text('الرئيسية'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.receipt_outlined),
                  selectedIcon: Icon(Icons.receipt),
                  label: Text('الفواتير'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.inventory_2_outlined),
                  selectedIcon: Icon(Icons.inventory_2),
                  label: Text('المخزون'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.people_outline),
                  selectedIcon: Icon(Icons.people),
                  label: Text('الجهات'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.account_balance_outlined),
                  selectedIcon: Icon(Icons.account_balance),
                  label: Text('القيود والسندات'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.analytics_outlined),
                  selectedIcon: Icon(Icons.analytics),
                  label: Text('التقارير'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.security_outlined),
                  selectedIcon: Icon(Icons.security),
                  label: Text('الأمان والنسخ'),
                ),
              ],
            ),
          if (isWide) const VerticalDivider(width: 1),
          Expanded(
            child: IndexedStack(
              index: _selectedIndex,
              children: screens,
            ),
          ),
        ],
      ),
      bottomNavigationBar: isWide
          ? null
          : NavigationBar(
              selectedIndex: _selectedIndex > 5 ? 0 : _selectedIndex,
              onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
              destinations: const [
                NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'الرئيسية'),
                NavigationDestination(icon: Icon(Icons.receipt_outlined), label: 'الفواتير'),
                NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'المخزون'),
                NavigationDestination(icon: Icon(Icons.people_outline), label: 'الجهات'),
                NavigationDestination(icon: Icon(Icons.account_balance_outlined), label: 'القيود'),
                NavigationDestination(icon: Icon(Icons.analytics_outlined), label: 'التقارير'),
              ],
            ),
    );
  }
}
