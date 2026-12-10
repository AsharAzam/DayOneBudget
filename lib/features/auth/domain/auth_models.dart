class LoginRequest {
  const LoginRequest({required this.email, required this.password});

  final String email;
  final String password;
}

class RegisterRequest {
  const RegisterRequest({
    required this.fullName,
    required this.email,
    required this.password,
    required this.acceptedTerms,
  });

  final String fullName;
  final String email;
  final String password;
  final bool acceptedTerms;
}

class UserSession {
  const UserSession({
    required this.id,
    required this.fullName,
    required this.email,
    required this.emailVerified,
  });

  final String id;
  final String fullName;
  final String email;
  final bool emailVerified;

  UserSession copyWith({bool? emailVerified}) {
    return UserSession(
      id: id,
      fullName: fullName,
      email: email,
      emailVerified: emailVerified ?? this.emailVerified,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'fullName': fullName,
        'email': email,
        'emailVerified': emailVerified,
      };

  factory UserSession.fromJson(Map<String, dynamic> json) {
    return UserSession(
      id: json['id'] as String,
      fullName: json['fullName'] as String,
      email: json['email'] as String,
      emailVerified: json['emailVerified'] as bool? ?? false,
    );
  }
}

enum OnboardingStage { salary, invite, complete }

class FamilySession {
  const FamilySession({
    required this.householdId,
    required this.name,
    required this.inviteCode,
    this.onboarding = OnboardingStage.complete,
    this.salaryConfigured = true,
  });

  final String householdId;
  final String name;
  final String inviteCode;
  final OnboardingStage onboarding;
  final bool salaryConfigured;

  FamilySession copyWith({
    OnboardingStage? onboarding,
    bool? salaryConfigured,
  }) {
    return FamilySession(
      householdId: householdId,
      name: name,
      inviteCode: inviteCode,
      onboarding: onboarding ?? this.onboarding,
      salaryConfigured: salaryConfigured ?? this.salaryConfigured,
    );
  }

  Map<String, dynamic> toJson() => {
        'householdId': householdId,
        'name': name,
        'inviteCode': inviteCode,
        'onboarding': onboarding.name,
        'salaryConfigured': salaryConfigured,
      };

  factory FamilySession.fromJson(Map<String, dynamic> json) {
    final stage = json['onboarding'] as String?;
    return FamilySession(
      householdId: json['householdId'] as String,
      name: json['name'] as String,
      inviteCode: json['inviteCode'] as String,
      onboarding: OnboardingStage.values.firstWhere(
        (value) => value.name == stage,
        orElse: () => OnboardingStage.complete,
      ),
      salaryConfigured: json['salaryConfigured'] as bool? ?? true,
    );
  }
}

class AuthResponse {
  const AuthResponse({
    required this.token,
    required this.user,
    this.family,
    this.mockCode,
  });

  final String token;
  final UserSession user;
  final FamilySession? family;

  /// Shown only while mock mode is on. Never a password.
  final String? mockCode;

  Map<String, dynamic> toJson() => {
        'token': token,
        'user': user.toJson(),
        'family': family?.toJson(),
        'mockCode': mockCode,
      };

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    final family = json['family'];
    return AuthResponse(
      token: json['token'] as String,
      user: UserSession.fromJson(json['user'] as Map<String, dynamic>),
      family: family is Map<String, dynamic>
          ? FamilySession.fromJson(family)
          : null,
      mockCode: json['mockCode'] as String?,
    );
  }
}

enum AuthStatus { loading, signedOut, signedIn }

class AuthState {
  const AuthState({
    required this.status,
    this.user,
    this.family,
    this.rememberedEmail,
    this.mockCode,
  });

  final AuthStatus status;
  final UserSession? user;
  final FamilySession? family;
  final String? rememberedEmail;
  final String? mockCode;

  bool get isAuthenticated => status == AuthStatus.signedIn && user != null;

  bool get emailVerified => user?.emailVerified ?? false;

  const AuthState.loading() : this(status: AuthStatus.loading);

  const AuthState.signedOut({String? rememberedEmail})
      : this(status: AuthStatus.signedOut, rememberedEmail: rememberedEmail);

  AuthState copyWith({
    AuthStatus? status,
    UserSession? user,
    FamilySession? family,
    bool clearFamily = false,
    String? rememberedEmail,
    String? mockCode,
    bool clearMockCode = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      family: clearFamily ? null : family ?? this.family,
      rememberedEmail: rememberedEmail ?? this.rememberedEmail,
      mockCode: clearMockCode ? null : mockCode ?? this.mockCode,
    );
  }
}
