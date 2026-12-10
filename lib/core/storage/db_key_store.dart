import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Device key and encryption flag. Separate from the session token and email.
abstract class DbKeyStore {
  Future<bool> isEncryptionEnabled();

  Future<void> setEncryptionEnabled(bool enabled);

  /// The stored device key, or null when encryption has never been enabled.
  Future<String?> readDeviceKey();

  /// Returns the existing device key, or creates a random 256-bit key.
  Future<String> createDeviceKey();
}

class MemoryDbKeyStore implements DbKeyStore {
  bool enabled = false;
  String? key;

  @override
  Future<String> createDeviceKey() async {
    final existing = key;
    if (existing != null && existing.isNotEmpty) return existing;
    key = base64Encode(_randomKey());
    return key!;
  }

  @override
  Future<bool> isEncryptionEnabled() async => enabled;

  @override
  Future<String?> readDeviceKey() async => key;

  @override
  Future<void> setEncryptionEnabled(bool enabled) async {
    this.enabled = enabled;
  }
}

class SecureDbKeyStore implements DbKeyStore {
  SecureDbKeyStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  static const deviceKeyName = 'db_device_key';
  static const encryptionFlagName = 'db_encryption_enabled';

  final FlutterSecureStorage _storage;

  @override
  Future<String> createDeviceKey() async {
    final existing = await readDeviceKey();
    if (existing != null && existing.isNotEmpty) return existing;
    final encoded = base64Encode(_randomKey());
    await _storage.write(key: deviceKeyName, value: encoded);
    return encoded;
  }

  @override
  Future<bool> isEncryptionEnabled() async {
    final value = await _storage.read(key: encryptionFlagName);
    return value == '1';
  }

  @override
  Future<String?> readDeviceKey() => _storage.read(key: deviceKeyName);

  @override
  Future<void> setEncryptionEnabled(bool enabled) {
    return _storage.write(
      key: encryptionFlagName,
      value: enabled ? '1' : '0',
    );
  }
}

List<int> _randomKey() {
  final random = Random.secure();
  return List<int>.generate(32, (_) => random.nextInt(256));
}
