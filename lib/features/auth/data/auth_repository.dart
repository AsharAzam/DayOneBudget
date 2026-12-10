import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/network/api_client.dart';
import 'package:day_one_budget/core/network/api_endpoints.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/data/auth_service.dart';
import 'package:day_one_budget/features/auth/domain/auth_models.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/auth/domain/password_hash.dart';
import 'package:day_one_budget/features/auth/domain/pin_hash.dart';
import 'package:day_one_budget/features/auth/domain/secret_hash.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';

abstract class AuthRepository {
  Future<AuthResponse?> restore(String token);

  Future<AuthResponse> register(RegisterRequest request);

  Future<AuthResponse> signIn(LoginRequest request);

  Future<String?> requestPasswordReset(String email);

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  });

  Future<AuthResponse> verifyEmail({
    required String email,
    required String code,
  });

  Future<AuthResponse> createFamily({
    required String familyName,
    required String founderPin,
    String country = 'Pakistan',
    String currencyCode = 'PKR',
  });

  Future<AuthResponse> joinFamily(String inviteCode);

  Future<FamilySession> previewFamily(String inviteCode);

  Future<AuthResponse> updateOnboarding({
    required OnboardingStage stage,
    required bool salaryConfigured,
  });

  Future<void> inviteMember(String email);

  Future<void> signOut();
}

class _MockAccount {
  _MockAccount({
    required this.user,
    required this.passwordDigest,
    this.family,
    this.verificationCode,
    this.resetCode,
    this.tokenDigest,
  });

  UserSession user;
  String passwordDigest;
  FamilySession? family;
  String? verificationCode;
  String? resetCode;

  /// Digest of the session token. The token itself is not stored here.
  String? tokenDigest;
  String? token;

  Map<String, dynamic> toJson() => {
        'user': user.toJson(),
        'passwordDigest': passwordDigest,
        'family': family?.toJson(),
        'verificationCode': verificationCode,
        'resetCode': resetCode,
        'tokenDigest': tokenDigest,
      };

  factory _MockAccount.fromJson(Map<String, dynamic> json) {
    final family = json['family'];
    return _MockAccount(
      user: UserSession.fromJson(json['user'] as Map<String, dynamic>),
      passwordDigest: json['passwordDigest'] as String? ?? '',
      family: family is Map
          ? FamilySession.fromJson(Map<String, dynamic>.from(family))
          : null,
      verificationCode: json['verificationCode'] as String?,
      resetCode: json['resetCode'] as String?,
      tokenDigest: json['tokenDigest'] as String?,
    );
  }
}

class MockAuthRepository implements AuthRepository {
  MockAuthRepository(this._store, this._tokens) {
    _load();
  }

  final MockHouseholdStore _store;
  final TokenStore _tokens;
  final _accounts = <_MockAccount>[];
  final _invites = <String, String>{};
  _MockAccount? _current;

  @override
  Future<AuthResponse?> restore(String token) async {
    if (token.isEmpty) return null;
    for (final account in _accounts) {
      final digest = account.tokenDigest;
      if (digest == null || digest.isEmpty) continue;
      if (!SecretHash.matches(token, salt: account.user.id, digest: digest)) {
        continue;
      }
      account.token = token;
      _current = account;
      return _response(account);
    }
    return null;
  }

  @override
  Future<AuthResponse> register(RegisterRequest request) async {
    AuthService.validateRegister(request);
    final email = AuthService.normalizeEmail(request.email);
    if (_find(email) != null) {
      throw const ValidationException('An account with that email already exists.');
    }
    final code = AuthService.numericCode(6);
    final account = _MockAccount(
      user: UserSession(
        id: _store.ids.next('user'),
        fullName: request.fullName.trim(),
        email: email,
        emailVerified: false,
      ),
      passwordDigest: await PasswordHasher.hash(request.password),
      verificationCode: code,
    );
    _accounts.add(account);
    _current = account;
    await _issueToken(account);
    return _response(account, mockCode: code);
  }

  @override
  Future<AuthResponse> signIn(LoginRequest request) async {
    AuthService.validateLogin(request);
    final email = AuthService.normalizeEmail(request.email);
    final account = _find(email);
    final check = await PasswordHasher.verify(
      password: request.password,
      legacySalt: email,
      stored: account?.passwordDigest,
    );
    if (account == null || !check.matches) {
      throw const ValidationException('Email or password is incorrect.');
    }
    if (check.legacy) await _migratePassword(account, request.password);
    _current = account;
    await _issueToken(account);
    return _response(account, mockCode: account.verificationCode);
  }

  @override
  Future<String?> requestPasswordReset(String email) async {
    final account = _find(AuthService.normalizeEmail(email));
    if (account == null) return null;
    account.resetCode = AuthService.numericCode(6);
    await _save();
    return account.resetCode;
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    AuthService.validatePassword(newPassword);
    final account = _find(AuthService.normalizeEmail(email));
    if (account == null || account.resetCode != code || code.length != 6) {
      throw const ValidationException('That reset code is not valid.');
    }
    account.passwordDigest = await PasswordHasher.hash(newPassword);
    account.resetCode = null;
    account.token = null;
    account.tokenDigest = null;
    await _save();
  }

  @override
  Future<AuthResponse> verifyEmail({
    required String email,
    required String code,
  }) async {
    final account = _requireCurrent(email);
    if (account.verificationCode != code) {
      throw const ValidationException('That verification code is not valid.');
    }
    account.user = account.user.copyWith(emailVerified: true);
    account.verificationCode = null;
    await _save();
    return _response(account);
  }

  @override
  Future<AuthResponse> createFamily({
    required String familyName,
    required String founderPin,
    String country = 'Pakistan',
    String currencyCode = 'PKR',
  }) async {
    final account = _current;
    if (account == null || !account.user.emailVerified) {
      throw const ValidationException('Verify your email before creating a family.');
    }
    final name = familyName.trim();
    if (name.length < 2) {
      throw const ValidationException('Enter a family name.');
    }
    AuthService.validatePin(founderPin);
    final householdId = _store.ids.next('household');
    final code = AuthService.numericCode(6);
    _store.createHousehold(
      id: householdId,
      name: name,
      country: country,
      currencyCode: currencyCode,
      founderId: account.user.id,
      founderName: account.user.fullName,
    );
    final family = FamilySession(
      householdId: householdId,
      name: name,
      inviteCode: code,
      onboarding: OnboardingStage.salary,
      salaryConfigured: false,
    );
    account.family = family;
    _store.members.add(
      HouseholdMember(
        id: account.user.id,
        name: account.user.fullName,
        role: AppRole.earner,
        permissions: FamilyPermissions.earnerAdmin,
        householdId: householdId,
        pinDigest: await PinHasher.hash(founderPin),
      ),
    );
    await _save();
    return _response(account, mockCode: code);
  }

  @override
  Future<AuthResponse> joinFamily(String inviteCode) async {
    final account = _current;
    if (account == null || !account.user.emailVerified) {
      throw const ValidationException('Verify your email before joining a family.');
    }
    final code = inviteCode.trim().toUpperCase();
    account.family = _familyForCode(code).copyWith(
      onboarding: OnboardingStage.complete,
    );
    await _save();
    return _response(account);
  }

  @override
  Future<FamilySession> previewFamily(String inviteCode) async {
    if (_current == null || !_current!.user.emailVerified) {
      throw const ValidationException('Verify your email before joining a family.');
    }
    return _familyForCode(inviteCode.trim().toUpperCase());
  }

  FamilySession _familyForCode(String code) {
    final FamilySession found;
    if (code == MockAccess.inviteCode) {
      found = const FamilySession(
        householdId: MockAccess.householdId,
        name: 'North House',
        inviteCode: MockAccess.inviteCode,
        onboarding: OnboardingStage.complete,
      );
    } else {
      FamilySession? match;
      for (final existing in _accounts) {
        final family = existing.family;
        if (family != null && family.inviteCode == code) {
          match = family;
          break;
        }
      }
      if (match == null) {
        throw const ValidationException('That invitation code was not found.');
      }
      found = match;
    }
    return found.copyWith(
      salaryConfigured: _store.profileFor(found.householdId).salaryConfigured,
    );
  }

  @override
  Future<AuthResponse> updateOnboarding({
    required OnboardingStage stage,
    required bool salaryConfigured,
  }) async {
    final account = _current;
    final family = account?.family;
    if (account == null || family == null) {
      throw const ValidationException('Create or join a household first.');
    }
    account.family = family.copyWith(
      onboarding: stage,
      salaryConfigured: salaryConfigured,
    );
    await _save();
    return _response(account);
  }

  @override
  Future<void> inviteMember(String email) async {
    final family = _current?.family;
    if (family == null) {
      throw const ValidationException('Create or join a family first.');
    }
    if (!AuthService.normalizeEmail(email).contains('@')) {
      throw const ValidationException('Enter a valid email.');
    }
    _invites[AuthService.normalizeEmail(email)] = family.inviteCode;
    await _save();
  }

  @override
  Future<void> signOut() async {
    final account = _current;
    if (account != null) {
      account.token = null;
      account.tokenDigest = null;
    }
    _current = null;
    _store.currentMemberId = null;
    await _tokens.clear();
    await _save();
  }

  void _load() {
    final rawAccounts = _store.localAccounts['accounts'];
    if (rawAccounts is List) {
      for (final item in rawAccounts) {
        if (item is Map) {
          _accounts.add(
            _MockAccount.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    final rawInvites = _store.localAccounts['invites'];
    if (rawInvites is Map) {
      for (final entry in rawInvites.entries) {
        final code = entry.value;
        if (code is String) _invites['${entry.key}'] = code;
      }
    }
    if (_find(MockAccess.demoEmail) == null) {
      final email = MockAccess.demoEmail;
      _accounts.add(_MockAccount(
        user: UserSession(
          id: 'user-amina',
          fullName: 'Amina Qureshi',
          email: email,
          emailVerified: true,
        ),
        passwordDigest: SecretHash.of(MockAccess.demoPassword, salt: email),
        family: const FamilySession(
          householdId: MockAccess.householdId,
          name: 'North House',
          inviteCode: MockAccess.inviteCode,
        ),
      ));
    }
  }

  Future<void> _issueToken(_MockAccount account) async {
    final token = AuthService.newToken();
    account.token = token;
    account.tokenDigest = SecretHash.of(token, salt: account.user.id);
    await _save();
    await _tokens.saveToken(token);
  }

  Future<void> _migratePassword(_MockAccount account, String password) async {
    final previous = account.passwordDigest;
    account.passwordDigest = await PasswordHasher.hash(password);
    try {
      await _save();
    } catch (error) {
      account.passwordDigest = previous;
      rethrow;
    }
  }

  Future<void> _save() async {
    final previous = _store.localAccounts;
    _store.localAccounts = {
      'accounts': [for (final account in _accounts) account.toJson()],
      'invites': Map<String, String>.from(_invites),
    };
    try {
      await _store.persist();
    } catch (error) {
      _store.localAccounts = previous;
      rethrow;
    }
  }

  _MockAccount? _find(String email) {
    for (final account in _accounts) {
      if (account.user.email == email) return account;
    }
    return null;
  }

  _MockAccount _requireCurrent(String email) {
    final account = _current ?? _find(AuthService.normalizeEmail(email));
    if (account == null) {
      throw const ValidationException('Sign in before continuing.');
    }
    _current = account;
    return account;
  }

  AuthResponse _response(_MockAccount account, {String? mockCode}) {
    return AuthResponse(
      token: account.token ?? '',
      user: account.user,
      family: account.family,
      mockCode: mockCode,
    );
  }
}

class RemoteAuthRepository implements AuthRepository {
  RemoteAuthRepository(this._client, this._tokens);

  final ApiClient _client;
  final TokenStore _tokens;

  AuthResponse _decode(Object? json) =>
      AuthResponse.fromJson(json as Map<String, dynamic>);

  Future<AuthResponse> _save(AuthResponse response) async {
    if (response.token.isNotEmpty) await _tokens.saveToken(response.token);
    return response;
  }

  @override
  Future<AuthResponse?> restore(String token) async {
    if (token.isEmpty) return null;
    return _client.get(ApiEndpoints.authSession, (json) {
      if (json == null) return null;
      return _decode(json);
    });
  }

  @override
  Future<AuthResponse> register(RegisterRequest request) async {
    AuthService.validateRegister(request);
    final response = await _client.post(
      ApiEndpoints.authRegister,
      {
        'fullName': request.fullName,
        'email': request.email,
        'password': request.password,
        'acceptedTerms': request.acceptedTerms,
      },
      _decode,
    );
    return _save(response);
  }

  @override
  Future<AuthResponse> signIn(LoginRequest request) async {
    AuthService.validateLogin(request);
    final response = await _client.post(
      ApiEndpoints.authLogin,
      {'email': request.email, 'password': request.password},
      _decode,
    );
    return _save(response);
  }

  @override
  Future<String?> requestPasswordReset(String email) async {
    await _client.postVoid(ApiEndpoints.authForgotPassword, {'email': email});
    return null;
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    AuthService.validatePassword(newPassword);
    await _client.postVoid(ApiEndpoints.authResetPassword, {
      'email': email,
      'code': code,
      'newPassword': newPassword,
    });
  }

  @override
  Future<AuthResponse> verifyEmail({
    required String email,
    required String code,
  }) async {
    final response = await _client.post(
      ApiEndpoints.authVerifyEmail,
      {'email': email, 'code': code},
      _decode,
    );
    return _save(response);
  }

  @override
  Future<AuthResponse> createFamily({
    required String familyName,
    required String founderPin,
    String country = 'Pakistan',
    String currencyCode = 'PKR',
  }) async {
    AuthService.validatePin(founderPin);
    final response = await _client.post(
      ApiEndpoints.authFamilies,
      {
        'name': familyName,
        'pin': founderPin,
        'country': country,
        'currencyCode': currencyCode,
      },
      _decode,
    );
    return _save(response);
  }

  @override
  Future<AuthResponse> joinFamily(String inviteCode) async {
    final response = await _client.post(
      ApiEndpoints.authJoinFamily,
      {'inviteCode': inviteCode},
      _decode,
    );
    return _save(response);
  }

  @override
  Future<FamilySession> previewFamily(String inviteCode) async {
    final json = await _client.get(
      '${ApiEndpoints.authFamilyPreview}?code=$inviteCode',
      (json) => json as Map<String, dynamic>,
    );
    return FamilySession.fromJson(json);
  }

  @override
  Future<AuthResponse> updateOnboarding({
    required OnboardingStage stage,
    required bool salaryConfigured,
  }) async {
    final response = await _client.post(
      ApiEndpoints.authOnboarding,
      {
        'onboarding': stage.name,
        'salaryConfigured': salaryConfigured,
      },
      _decode,
    );
    return _save(response);
  }

  @override
  Future<void> inviteMember(String email) {
    return _client.postVoid(ApiEndpoints.authInvitations, {'email': email});
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.postVoid(ApiEndpoints.authSignOut, const <String, dynamic>{});
    } on ApiException {
      // Local credentials are still removed.
    }
    await _tokens.clear();
  }
}
