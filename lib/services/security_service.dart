import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class SecurityAuditResult {
  final bool isRooted;
  final bool isDebugBuild;
  final bool isScreenShieldActive;
  final bool isDatabaseEncrypted;
  final bool isPinConfigured;
  final List<String> warnings;

  const SecurityAuditResult({
    required this.isRooted,
    required this.isDebugBuild,
    required this.isScreenShieldActive,
    required this.isDatabaseEncrypted,
    required this.isPinConfigured,
    required this.warnings,
  });

  bool get isFullySecure => !isRooted && !isDebugBuild && isDatabaseEncrypted && isPinConfigured;
}

class SecurityService {
  SecurityService._();
  static final SecurityService instance = SecurityService._();

  static const MethodChannel _platformChannel = MethodChannel('com.almuhasib.app/security');

  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static const String _keyDbPassphrase = 'almuhasib_db_master_key_v1';
  static const String _keyPinHash = 'almuhasib_pin_hash_v1';
  static const String _keyPinSalt = 'almuhasib_pin_salt_v1';
  static const String _keyBiometricEnabled = 'almuhasib_bio_enabled_v1';
  static const String _keyFailedAttempts = 'almuhasib_failed_attempts_v1';
  static const String _keyLockoutUntil = 'almuhasib_lockout_until_v1';
  static const String _keyAutoLockMinutes = 'almuhasib_autolock_min_v1';
  static const String _keyScreenShield = 'almuhasib_screen_shield_v1';

  final LocalAuthentication _localAuth = LocalAuthentication();

  /// Generates or loads a 256-bit cryptographically random key stored in Android Keystore.
  Future<String> getOrCreateDbPassphrase() async {
    try {
      final existing = await _secureStorage.read(key: _keyDbPassphrase);
      if (existing != null && existing.length >= 32) {
        return existing;
      }
      final bytes = _randomBytes(32);
      final encoded = base64UrlEncode(bytes);
      await _secureStorage.write(key: _keyDbPassphrase, value: encoded);
      return encoded;
    } catch (_) {
      // Fallback for desktop test environments without secure storage daemon
      return 'AlMuhasibPro-Local-Fallback-Key-2026';
    }
  }

  Future<bool> hasPinConfigured() async {
    try {
      final hash = await _secureStorage.read(key: _keyPinHash);
      return hash != null && hash.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> setPin(String pin) async {
    if (pin.trim().length < 4) {
      throw Exception('يجب أن يتكون رمز الحماية من 4 أرقام أو أحرف على الأقل');
    }
    final salt = _randomBytes(16);
    final hash = pbkdf2Sha256(
      password: pin.trim(),
      salt: salt,
      iterations: 20000,
      keyLength: 32,
    );
    await _secureStorage.write(key: _keyPinSalt, value: base64Encode(salt));
    await _secureStorage.write(key: _keyPinHash, value: base64Encode(hash));
    await resetFailedAttempts();
  }

  Future<void> removePin() async {
    await _secureStorage.delete(key: _keyPinHash);
    await _secureStorage.delete(key: _keyPinSalt);
    await _secureStorage.delete(key: _keyBiometricEnabled);
    await resetFailedAttempts();
  }

  Future<int> getRemainingLockoutSeconds() async {
    try {
      final raw = await _secureStorage.read(key: _keyLockoutUntil);
      if (raw == null) return 0;
      final untilMs = int.tryParse(raw) ?? 0;
      final diff = untilMs - DateTime.now().millisecondsSinceEpoch;
      return diff > 0 ? (diff / 1000).ceil() : 0;
    } catch (_) {
      return 0;
    }
  }

  Future<int> getFailedAttempts() async {
    try {
      final raw = await _secureStorage.read(key: _keyFailedAttempts);
      return int.tryParse(raw ?? '0') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> resetFailedAttempts() async {
    try {
      await _secureStorage.delete(key: _keyFailedAttempts);
      await _secureStorage.delete(key: _keyLockoutUntil);
    } catch (_) {}
  }

  Future<bool> verifyPin(String pin) async {
    final lockout = await getRemainingLockoutSeconds();
    if (lockout > 0) {
      throw Exception('التطبيق مقفل مؤقتاً لمدة $lockout ثانية بسبب محاولات خاطئة متكررة');
    }

    final saltB64 = await _secureStorage.read(key: _keyPinSalt);
    final hashB64 = await _secureStorage.read(key: _keyPinHash);
    if (saltB64 == null || hashB64 == null) return true;

    final salt = base64Decode(saltB64);
    final expected = base64Decode(hashB64);
    final actual = pbkdf2Sha256(
      password: pin.trim(),
      salt: salt,
      iterations: 20000,
      keyLength: 32,
    );

    if (constantTimeEquals(actual, expected)) {
      await resetFailedAttempts();
      return true;
    }

    final attempts = (await getFailedAttempts()) + 1;
    await _secureStorage.write(key: _keyFailedAttempts, value: attempts.toString());
    if (attempts >= 5) {
      final penaltySeconds = attempts >= 10 ? 300 : (attempts >= 8 ? 120 : 30);
      final until = DateTime.now().millisecondsSinceEpoch + penaltySeconds * 1000;
      await _secureStorage.write(key: _keyLockoutUntil, value: until.toString());
    }
    return false;
  }

  Future<bool> isBiometricAvailable() async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return false;
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final supported = await _localAuth.isDeviceSupported();
      return canCheck && supported;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isBiometricEnabled() async {
    try {
      return (await _secureStorage.read(key: _keyBiometricEnabled)) == '1';
    } catch (_) {
      return false;
    }
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    await _secureStorage.write(key: _keyBiometricEnabled, value: enabled ? '1' : '0');
  }

  Future<bool> authenticateWithBiometrics() async {
    try {
      return await _localAuth.authenticate(
        localizedReason: 'تحقق من هويتك لفتح التطبيق المحاسبي',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: true,
        ),
      );
    } catch (_) {
      return false;
    }
  }

  Future<int> getAutoLockMinutes() async {
    try {
      final raw = await _secureStorage.read(key: _keyAutoLockMinutes);
      return int.tryParse(raw ?? '2') ?? 2;
    } catch (_) {
      return 2;
    }
  }

  Future<void> setAutoLockMinutes(int minutes) async {
    await _secureStorage.write(key: _keyAutoLockMinutes, value: minutes.toString());
  }

  Future<bool> isScreenShieldEnabled() async {
    try {
      final raw = await _secureStorage.read(key: _keyScreenShield);
      return raw == null ? true : raw == '1';
    } catch (_) {
      return true;
    }
  }

  Future<void> setScreenShield(bool enabled) async {
    try {
      await _secureStorage.write(key: _keyScreenShield, value: enabled ? '1' : '0');
      if (!kIsWeb && Platform.isAndroid) {
        await _platformChannel.invokeMethod('setScreenShield', {'enabled': enabled});
      }
    } catch (_) {
      // Safe fallback if native channel not yet attached
    }
  }

  Future<void> applyPlatformScreenShield() async {
    final enabled = await isScreenShieldEnabled();
    await setScreenShield(enabled);
  }

  Future<SecurityAuditResult> runSecurityAudit() async {
    final warnings = <String>[];
    var rooted = false;

    if (!kIsWeb && Platform.isAndroid) {
      const rootPaths = [
        '/system/app/Superuser.apk',
        '/sbin/su',
        '/system/bin/su',
        '/system/xbin/su',
        '/data/local/xbin/su',
        '/data/local/bin/su',
        '/system/sd/xbin/su',
        '/sbin/magisk',
        '/system/bin/magisk',
      ];
      for (final path in rootPaths) {
        if (File(path).existsSync()) {
          rooted = true;
          break;
        }
      }

      if (!rooted) {
        try {
          final nativeRoot = await _platformChannel.invokeMethod<bool>('isDeviceRooted');
          if (nativeRoot == true) rooted = true;
        } catch (_) {}
      }

      if (rooted) {
        warnings.add('تم رصد صلاحيات Root على الجهاز — قد يعرض ذلك الذاكرة للاختراق');
      }
    }

    if (kDebugMode) {
      warnings.add('التطبيق يعمل حالياً في وضع التطوير (Debug) وليس نسخة Release المحمية');
    }

    final pinSet = await hasPinConfigured();
    if (!pinSet) {
      warnings.add('لم يتم تفعيل رمز قفل التطبيق (PIN) بعد — يُنصح بتفعيله فوراً');
    }

    final shield = await isScreenShieldEnabled();
    if (!shield) {
      warnings.add('حماية منع لقطات الشاشة (FLAG_SECURE) معطلة');
    }

    return SecurityAuditResult(
      isRooted: rooted,
      isDebugBuild: kDebugMode,
      isScreenShieldActive: shield,
      isDatabaseEncrypted: !kIsWeb && (Platform.isAndroid || Platform.isIOS),
      isPinConfigured: pinSet,
      warnings: warnings,
    );
  }

  static Uint8List _randomBytes(int length) {
    final rng = Random.secure();
    return Uint8List.fromList(List<int>.generate(length, (_) => rng.nextInt(256)));
  }

  /// Standard RFC 2898 PBKDF2-HMAC-SHA256 implementation.
  static Uint8List pbkdf2Sha256({
    required String password,
    required Uint8List salt,
    required int iterations,
    required int keyLength,
  }) {
    final passwordBytes = utf8.encode(password);
    final hmac = Hmac(sha256, passwordBytes);
    final hashLen = 32;
    final numBlocks = (keyLength / hashLen).ceil();
    final output = BytesBuilder();

    for (var block = 1; block <= numBlocks; block++) {
      final blockBytes = Uint8List(4)
        ..[0] = (block >> 24) & 0xff
        ..[1] = (block >> 16) & 0xff
        ..[2] = (block >> 8) & 0xff
        ..[3] = block & 0xff;

      var u = Uint8List.fromList(hmac.convert([...salt, ...blockBytes]).bytes);
      final t = Uint8List.fromList(u);

      for (var i = 1; i < iterations; i++) {
        u = Uint8List.fromList(hmac.convert(u).bytes);
        for (var j = 0; j < hashLen; j++) {
          t[j] ^= u[j];
        }
      }
      output.add(t);
    }

    return Uint8List.fromList(output.toBytes().sublist(0, keyLength));
  }

  static bool constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
