import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:day_one_budget/features/auth/domain/secret_hash.dart';

/// Result of checking a household PIN.
class PinVerification {
  const PinVerification({required this.matches, required this.legacy});

  final bool matches;

  /// True when a correct PIN still uses [SecretHash] and should be rewritten.
  final bool legacy;
}

/// HMAC-SHA256 for a 4-digit household PIN.
///
/// A PIN is not the account password. Argon2id password settings are not used:
/// the value has only 10,000 possibilities, and member unlock has to stay
/// quick. Each PIN gets its own 16-byte salt, stored with the MAC, so a
/// backup can still unlock the member. A person who copies the database can
/// still try every PIN for that member. That limit is the PIN length.
abstract final class PinHasher {
  static const algorithm = 'pin1';
  static const saltLength = 16;

  static final _random = Random.secure();

  static Future<String> hash(String pin) async {
    final salt = List<int>.generate(saltLength, (_) => _random.nextInt(256));
    final mac = await _mac(pin, salt);
    return '$algorithm\$${_encode(salt)}\$${_encode(mac)}';
  }

  static Future<PinVerification> verify({
    required String pin,
    required String memberId,
    required String stored,
  }) async {
    if (stored.startsWith('$algorithm\$')) {
      return PinVerification(
        matches: await _verifyEncoded(pin, stored),
        legacy: false,
      );
    }
    if (stored.isEmpty) {
      return const PinVerification(matches: false, legacy: false);
    }
    final matches = SecretHash.matches(pin, salt: memberId, digest: stored);
    return PinVerification(matches: matches, legacy: matches);
  }

  static Future<bool> _verifyEncoded(String pin, String stored) async {
    final parts = stored.split('\$');
    if (parts.length != 3 || parts[0] != algorithm) return false;
    final salt = _decode(parts[1]);
    final expected = _decode(parts[2]);
    if (salt.length != saltLength || expected.isEmpty) return false;
    final actual = await _mac(pin, salt);
    return _sameBytes(actual, expected);
  }

  static Future<List<int>> _mac(String pin, List<int> salt) async {
    final mac = await Hmac.sha256().calculateMac(
      utf8.encode(pin),
      secretKey: SecretKey(salt),
    );
    return mac.bytes;
  }

  static String _encode(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  static List<int> _decode(String value) {
    try {
      return base64Url.decode(base64Url.normalize(value));
    } on FormatException {
      return const <int>[];
    }
  }

  static bool _sameBytes(List<int> left, List<int> right) {
    var diff = left.length ^ right.length;
    final count = left.length < right.length ? left.length : right.length;
    for (var index = 0; index < count; index++) {
      diff |= left[index] ^ right[index];
    }
    return diff == 0;
  }
}
