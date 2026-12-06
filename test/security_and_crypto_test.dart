import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:almuhasib_app/services/backup_crypto_service.dart';
import 'package:almuhasib_app/services/security_service.dart';

void main() {
  test('PBKDF2-HMAC-SHA256 derives consistent key and constantTimeEquals detects differences', () {
    final salt = Uint8List.fromList(List<int>.generate(16, (i) => i + 1));
    final k1 = SecurityService.pbkdf2Sha256(
      password: 'MyStrongPin#2026',
      salt: salt,
      iterations: 1000,
      keyLength: 32,
    );
    final k2 = SecurityService.pbkdf2Sha256(
      password: 'MyStrongPin#2026',
      salt: salt,
      iterations: 1000,
      keyLength: 32,
    );
    final kWrong = SecurityService.pbkdf2Sha256(
      password: 'WrongPin',
      salt: salt,
      iterations: 1000,
      keyLength: 32,
    );

    expect(SecurityService.constantTimeEquals(k1, k2), isTrue);
    expect(SecurityService.constantTimeEquals(k1, kWrong), isFalse);
  });

  test('AES-256-CBC + HMAC-SHA256 backup encrypts, decrypts, and rejects tampering or wrong password', () {
    const samplePayload = '{"app":"AlMuhasibPro","tables":{"items":[{"name":"صنف تجريبي"}]}}';
    final encrypted = BackupCryptoService.encryptBackup(
      plainJson: samplePayload,
      password: 'SecretBackupPassword!',
    );

    final decrypted = BackupCryptoService.decryptBackupIfNeeded(
      rawContent: encrypted,
      password: 'SecretBackupPassword!',
    );
    expect(decrypted, equals(samplePayload));

    // Wrong password must fail
    expect(
      () => BackupCryptoService.decryptBackupIfNeeded(
        rawContent: encrypted,
        password: 'WrongPassword',
      ),
      throwsException,
    );

    // Tampered ciphertext must fail HMAC check
    final map = jsonDecode(encrypted) as Map<String, dynamic>;
    final tamperedCipher = base64Decode(map['ciphertext'] as String);
    tamperedCipher[0] = tamperedCipher[0] ^ 0xFF;
    map['ciphertext'] = base64Encode(tamperedCipher);
    expect(
      () => BackupCryptoService.decryptBackupIfNeeded(
        rawContent: jsonEncode(map),
        password: 'SecretBackupPassword!',
      ),
      throwsException,
    );
  });
}
