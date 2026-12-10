import 'dart:convert';

/// Legacy digest for passwords and PINs created before Argon2id and pin1.
///
/// New passwords use PasswordHasher. New PINs use PinHasher. Session
/// tokens still use this digest: the token is 24 random bytes kept in secure
/// storage, not a password the person chose. The raw token is not written
/// into SQLite.
abstract final class SecretHash {
  static String of(String secret, {required String salt}) {
    final input = utf8.encode('$salt::$secret');
    var first = 0x6a09e667;
    var second = 0xbb67ae85;
    for (final byte in input) {
      first = (first ^ byte) * 0x01000193 & 0x7fffffff;
      second = (second + byte) * 0x85ebca6b & 0x7fffffff;
      first = ((first << 5) | (first >> 27)) & 0x7fffffff;
    }
    return '${first.toRadixString(16)}${second.toRadixString(16)}';
  }

  static bool matches(
    String secret, {
    required String salt,
    required String digest,
  }) {
    if (digest.isEmpty) return false;
    final actual = of(secret, salt: salt);
    var diff = actual.length ^ digest.length;
    final count = actual.length < digest.length ? actual.length : digest.length;
    for (var index = 0; index < count; index++) {
      diff |= actual.codeUnitAt(index) ^ digest.codeUnitAt(index);
    }
    return diff == 0;
  }
}
