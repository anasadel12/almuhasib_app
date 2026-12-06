import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;

import 'security_service.dart';

class BackupCryptoService {
  static const String magicFormat = 'ALMUHASIB_ENCRYPTED_BACKUP';
  static const int _iterations = 20000;

  /// Encrypts plaintext JSON backup using AES-256-CBC + HMAC-SHA256 (Encrypt-then-MAC).
  static String encryptBackup({
    required String plainJson,
    required String password,
  }) {
    if (password.trim().length < 4) {
      throw Exception('يجب إدخال كلمة مرور لا تقل عن 4 أحرف لتشفير النسخة الاحتياطية');
    }

    final rng = Random.secure();
    final salt = Uint8List.fromList(List<int>.generate(16, (_) => rng.nextInt(256)));
    final ivBytes = Uint8List.fromList(List<int>.generate(16, (_) => rng.nextInt(256)));

    // Derive 64 bytes: 32 bytes AES key + 32 bytes HMAC key
    final derived = SecurityService.pbkdf2Sha256(
      password: password.trim(),
      salt: salt,
      iterations: _iterations,
      keyLength: 64,
    );
    final aesKey = enc.Key(Uint8List.fromList(derived.sublist(0, 32)));
    final hmacKey = derived.sublist(32, 64);

    final encrypter = enc.Encrypter(enc.AES(aesKey, mode: enc.AESMode.cbc));
    final iv = enc.IV(ivBytes);
    final encrypted = encrypter.encrypt(plainJson, iv: iv);

    final macInput = [...salt, ...ivBytes, ...encrypted.bytes];
    final mac = Hmac(sha256, hmacKey).convert(macInput).bytes;

    final envelope = {
      'format': magicFormat,
      'version': 1,
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': _iterations,
      'salt': base64Encode(salt),
      'iv': base64Encode(ivBytes),
      'ciphertext': encrypted.base64,
      'hmac': base64Encode(mac),
    };

    return const JsonEncoder.withIndent('  ').convert(envelope);
  }

  /// Verifies HMAC integrity and decrypts an encrypted .almbak backup envelope.
  /// If the input is already plain unencrypted JSON, returns it directly.
  static String decryptBackupIfNeeded({
    required String rawContent,
    String? password,
  }) {
    final decoded = jsonDecode(rawContent);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('تنسيق ملف النسخة الاحتياطية غير صالح');
    }

    if (decoded['format'] != magicFormat) {
      // Unencrypted plain JSON backup
      return rawContent;
    }

    if (password == null || password.trim().isEmpty) {
      throw Exception('هذه النسخة مشفرة — يرجى إدخال كلمة مرور فك التشفير');
    }

    final iterations = (decoded['iterations'] as num?)?.toInt() ?? _iterations;
    final salt = base64Decode(decoded['salt'] as String);
    final ivBytes = base64Decode(decoded['iv'] as String);
    final ciphertextB64 = decoded['ciphertext'] as String;
    final cipherBytes = base64Decode(ciphertextB64);
    final expectedMac = base64Decode(decoded['hmac'] as String);

    final derived = SecurityService.pbkdf2Sha256(
      password: password.trim(),
      salt: Uint8List.fromList(salt),
      iterations: iterations,
      keyLength: 64,
    );
    final aesKey = enc.Key(Uint8List.fromList(derived.sublist(0, 32)));
    final hmacKey = derived.sublist(32, 64);

    final actualMac = Hmac(sha256, hmacKey).convert([...salt, ...ivBytes, ...cipherBytes]).bytes;
    if (!SecurityService.constantTimeEquals(actualMac, expectedMac)) {
      throw Exception('كلمة مرور النسخة الاحتياطية غير صحيحة أو تم التلاعب بالملف');
    }

    final encrypter = enc.Encrypter(enc.AES(aesKey, mode: enc.AESMode.cbc));
    final iv = enc.IV(Uint8List.fromList(ivBytes));
    return encrypter.decrypt(enc.Encrypted(cipherBytes), iv: iv);
  }
}
