abstract class TokenStore {
  Future<void> saveToken(String token);
  Future<String?> readToken();
  Future<void> clear();
  Future<void> saveRememberedEmail(String? email);
  Future<String?> readRememberedEmail();
}

class MemoryTokenStore implements TokenStore {
  String? _token;
  String? _rememberedEmail;

  @override
  Future<void> clear() async {
    _token = null;
  }

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<void> saveToken(String token) async {
    _token = token;
  }

  @override
  Future<String?> readRememberedEmail() async => _rememberedEmail;

  @override
  Future<void> saveRememberedEmail(String? email) async {
    _rememberedEmail = email;
  }
}
