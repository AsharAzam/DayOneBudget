import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:day_one_budget/features/auth/domain/secret_hash.dart';

/// Result of checking a password against the stored digest.
class PasswordVerification {
  const PasswordVerification({required this.matches, required this.legacy});

  final bool matches;

  /// True when [matches] used the old [SecretHash] digest and the caller
  /// should store a new Argon2id hash.
  final bool legacy;
}

/// Argon2id password hash. The encoded string carries the algorithm and
/// parameters so an older hash still verifies after the defaults change.
///
/// Parameters follow the OWASP Argon2id recommendation: 19 MiB, 2 iterations,
/// parallelism 1, 32-byte hash, 16-byte salt. Implemented by `cryptography`
/// 2.9.0. The password, salt, and hash are not logged.
abstract final class PasswordHasher {
  static const algorithm = 'argon2id';
  static const version = 19;
  static const memoryKib = 19456;
  static const iterations = 2;
  static const parallelism = 1;
  static const hashLength = 32;
  static const saltLength = 16;

  static final _random = Random.secure();

  static Future<String> hash(String password) async {
    final salt = List<int>.generate(saltLength, (_) => _random.nextInt(256));
    final digest = await _derive(
      password: password,
      salt: salt,
      memoryKib: memoryKib,
      iterations: iterations,
      parallelism: parallelism,
    );
    return _encode(
      memoryKib: memoryKib,
      iterations: iterations,
      parallelism: parallelism,
      salt: salt,
      digest: digest,
    );
  }

  /// Checks [stored]. A missing or legacy digest still costs one Argon2id
  /// derivation so the failure time does not reveal whether the account exists.
  static Future<PasswordVerification> verify({
    required String password,
    required String legacySalt,
    required String? stored,
  }) async {
    if (stored != null && stored.startsWith('$algorithm\$')) {
      final matches = await _verifyEncoded(password, stored);
      return PasswordVerification(matches: matches, legacy: false);
    }
    if (stored != null && stored.isNotEmpty) {
      final matches = SecretHash.matches(
        password,
        salt: legacySalt,
        digest: stored,
      );
      if (matches) {
        return const PasswordVerification(matches: true, legacy: true);
      }
    }
    await hash(password);
    return const PasswordVerification(matches: false, legacy: false);
  }

  static Future<bool> _verifyEncoded(String password, String stored) async {
    final parts = stored.split('\$');
    if (parts.length != 5 || parts[0] != algorithm || parts[1] != 'v=$version') {
      await hash(password);
      return false;
    }
    final params = _params(parts[2]);
    if (params == null) {
      await hash(password);
      return false;
    }
    final salt = _decode(parts[3]);
    final expected = _decode(parts[4]);
    if (salt == null ||
        expected == null ||
        salt.length != saltLength ||
        expected.length != hashLength) {
      await hash(password);
      return false;
    }
    final actual = await _derive(
      password: password,
      salt: salt,
      memoryKib: params.memoryKib,
      iterations: params.iterations,
      parallelism: params.parallelism,
    );
    return _sameBytes(actual, expected);
  }

  static _Params? _params(String text) {
    int? memory;
    int? rounds;
    int? lanes;
    for (final piece in text.split(',')) {
      final pair = piece.split('=');
      if (pair.length != 2) return null;
      final value = int.tryParse(pair[1]);
      if (value == null) return null;
      switch (pair[0]) {
        case 'm':
          memory = value;
          break;
        case 't':
          rounds = value;
          break;
        case 'p':
          lanes = value;
          break;
        default:
          return null;
      }
    }
    if (memory == null || rounds == null || lanes == null) return null;
    if (lanes < 1 || lanes > 2) return null;
    if (rounds < 1 || rounds > 4) return null;
    if (memory < 8 * lanes || memory > 65536) return null;
    return _Params(memory, rounds, lanes);
  }

  static Future<List<int>> _derive({
    required String password,
    required List<int> salt,
    required int memoryKib,
    required int iterations,
    required int parallelism,
  }) async {
    final algorithm = DartArgon2id(
      parallelism: parallelism,
      memory: memoryKib,
      iterations: iterations,
      hashLength: hashLength,
      maxIsolates: 0,
      blocksPerProcessingChunk: -1,
    );
    final key = await algorithm.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    return key.extractBytes();
  }

  static String _encode({
    required int memoryKib,
    required int iterations,
    required int parallelism,
    required List<int> salt,
    required List<int> digest,
  }) {
    return '$algorithm\$v=$version\$m=$memoryKib,t=$iterations,p=$parallelism\$'
        '${_encodeBytes(salt)}\$${_encodeBytes(digest)}';
  }

  static String _encodeBytes(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  static List<int>? _decode(String value) {
    try {
      return base64Url.decode(base64Url.normalize(value));
    } on FormatException {
      return null;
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

class _Params {
  const _Params(this.memoryKib, this.iterations, this.parallelism);

  final int memoryKib;
  final int iterations;
  final int parallelism;
}
