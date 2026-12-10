import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureTokenStore implements TokenStore {
  SecureTokenStore(this._storage);

  static const _key = 'auth_token';
  static const _emailKey = 'remembered_email';

  final FlutterSecureStorage _storage;

  @override
  Future<void> clear() => _storage.delete(key: _key);

  @override
  Future<String?> readToken() => _storage.read(key: _key);

  @override
  Future<void> saveToken(String token) =>
      _storage.write(key: _key, value: token);

  @override
  Future<String?> readRememberedEmail() => _storage.read(key: _emailKey);

  @override
  Future<void> saveRememberedEmail(String? email) {
    if (email == null || email.isEmpty) return _storage.delete(key: _emailKey);
    return _storage.write(key: _emailKey, value: email);
  }
}
