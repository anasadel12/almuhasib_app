import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../providers/app_provider.dart';
import '../services/security_service.dart';
import '../widgets/app_logo_widget.dart';

class LockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;

  const LockScreen({super.key, required this.onUnlocked});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final TextEditingController _pinCtrl = TextEditingController();
  bool _obscure = true;
  bool _biometricAvailable = false;
  bool _biometricEnabled = false;
  int _lockoutSeconds = 0;
  String? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _initLockState();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _initLockState() async {
    final bioAvail = await SecurityService.instance.isBiometricAvailable();
    final bioEnabled = await SecurityService.instance.isBiometricEnabled();
    final lockout = await SecurityService.instance.getRemainingLockoutSeconds();
    if (!mounted) return;
    setState(() {
      _biometricAvailable = bioAvail;
      _biometricEnabled = bioEnabled;
      _lockoutSeconds = lockout;
    });
    if (lockout > 0) {
      _startCountdown();
    } else if (bioAvail && bioEnabled) {
      _tryBiometric();
    }
  }

  void _startCountdown() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_lockoutSeconds <= 1) {
        t.cancel();
        setState(() {
          _lockoutSeconds = 0;
          _error = null;
        });
      } else {
        setState(() => _lockoutSeconds -= 1);
      }
    });
  }

  Future<void> _tryBiometric() async {
    final ok = await SecurityService.instance.authenticateWithBiometrics();
    if (ok && mounted) {
      widget.onUnlocked();
    }
  }

  Future<void> _verifyPin() async {
    if (_lockoutSeconds > 0) return;
    final pin = _pinCtrl.text.trim();
    if (pin.isEmpty) return;

    try {
      final ok = await SecurityService.instance.verifyPin(pin);
      if (!mounted) return;
      if (ok) {
        widget.onUnlocked();
      } else {
        final lockout = await SecurityService.instance.getRemainingLockoutSeconds();
        final attempts = await SecurityService.instance.getFailedAttempts();
        setState(() {
          _pinCtrl.clear();
          _lockoutSeconds = lockout;
          _error = lockout > 0
              ? 'تم قفل الدخول مؤقتاً لمدة $lockout ثانية لحماية البيانات'
              : 'رمز الحماية غير صحيح (محاولة $attempts من 5)';
        });
        if (lockout > 0) _startCountdown();
      }
    } catch (e) {
      final lockout = await SecurityService.instance.getRemainingLockoutSeconds();
      setState(() {
        _lockoutSeconds = lockout;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
      if (lockout > 0) _startCountdown();
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppProvider>().settings;

    return Scaffold(
      backgroundColor: AppColors.primary,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Card(
              elevation: 8,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppLogoWidget(logoPath: settings.logoPath, size: 78, borderRadius: 16),
                    const SizedBox(height: 14),
                    Text(
                      settings.appTitle,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.primary),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'التطبيق محمي بتشفير محلي — أدخل رمز الحماية للمتابعة',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _pinCtrl,
                      obscureText: _obscure,
                      enabled: _lockoutSeconds == 0,
                      keyboardType: TextInputType.visiblePassword,
                      textAlign: TextAlign.center,
                      decoration: InputDecoration(
                        labelText: 'رمز الحماية (PIN / كلمة المرور)',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      onSubmitted: (_) => _verifyPin(),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _lockoutSeconds > 0
                            ? 'تم قفل الدخول مؤقتاً: $_lockoutSeconds ثانية'
                            : _error!,
                        style: const TextStyle(color: AppColors.danger, fontSize: 13),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _lockoutSeconds > 0 ? null : _verifyPin,
                        icon: const Icon(Icons.lock_open),
                        label: const Text('فتح التطبيق'),
                      ),
                    ),
                    if (_biometricAvailable && _biometricEnabled) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _tryBiometric,
                          icon: const Icon(Icons.fingerprint),
                          label: const Text('الدخول بالبصمة / الوجه'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    const Text(
                      'تطوير المهندس أنس عادل',
                      style: TextStyle(fontSize: 12, color: AppColors.textSecondary, fontWeight: FontWeight.w600),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
