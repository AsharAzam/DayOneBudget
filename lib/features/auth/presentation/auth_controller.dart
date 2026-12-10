import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/features/auth/domain/auth_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final authSplashDelayProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 700),
);

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    Future<void>.microtask(_restore);
    return const AuthState.loading();
  }

  Future<void> _restore() async {
    final delay = ref.read(authSplashDelayProvider);
    await Future<void>.delayed(delay);
    try {
      await _restoreSession();
    } on StateError {
      // The provider was disposed while the splash delay was running.
    }
  }

  Future<void> _restoreSession() async {
    final tokens = ref.read(tokenStoreProvider);
    final remembered = await tokens.readRememberedEmail();
    final token = await tokens.readToken();
    if (token == null || token.isEmpty) {
      state = AuthState.signedOut(rememberedEmail: remembered);
      return;
    }
    final restored = await ref.read(authRepositoryProvider).restore(token);
    if (restored == null) {
      state = AuthState.signedOut(rememberedEmail: remembered);
      return;
    }
    state = AuthState(
      status: AuthStatus.signedIn,
      user: restored.user,
      family: restored.family,
      rememberedEmail: remembered,
      mockCode: restored.mockCode,
    );
  }

  Future<void> register(RegisterRequest request) async {
    final response = await ref.read(authRepositoryProvider).register(request);
    state = AuthState(
      status: AuthStatus.signedIn,
      user: response.user,
      family: response.family,
      rememberedEmail: state.rememberedEmail,
      mockCode: response.mockCode,
    );
  }

  Future<void> signIn(LoginRequest request, {required bool rememberEmail}) async {
    final response = await ref.read(authRepositoryProvider).signIn(request);
    final email = rememberEmail ? request.email.trim() : null;
    await ref.read(tokenStoreProvider).saveRememberedEmail(email);
    state = AuthState(
      status: AuthStatus.signedIn,
      user: response.user,
      family: response.family,
      rememberedEmail: email,
      mockCode: response.mockCode,
    );
  }

  Future<String?> requestPasswordReset(String email) {
    return ref.read(authRepositoryProvider).requestPasswordReset(email);
  }

  Future<void> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) {
    return ref.read(authRepositoryProvider).resetPassword(
          email: email,
          code: code,
          newPassword: newPassword,
        );
  }

  Future<void> verifyEmail(String code) async {
    final email = state.user?.email;
    if (email == null) return;
    final response = await ref.read(authRepositoryProvider).verifyEmail(
          email: email,
          code: code,
        );
    state = state.copyWith(user: response.user, clearMockCode: true);
  }

  Future<void> createFamily({
    required String familyName,
    required String founderPin,
    String country = 'Pakistan',
    String currencyCode = 'PKR',
  }) async {
    final response = await ref.read(authRepositoryProvider).createFamily(
          familyName: familyName,
          founderPin: founderPin,
          country: country,
          currencyCode: currencyCode,
        );
    state = state.copyWith(family: response.family, mockCode: response.mockCode);
    ref.read(householdEpochProvider.notifier).bump();
  }

  Future<void> joinFamily(String inviteCode) async {
    final response = await ref.read(authRepositoryProvider).joinFamily(inviteCode);
    state = state.copyWith(family: response.family, clearMockCode: true);
    ref.read(householdEpochProvider.notifier).bump();
  }

  Future<FamilySession> previewFamily(String inviteCode) {
    return ref.read(authRepositoryProvider).previewFamily(inviteCode);
  }

  Future<void> updateOnboarding({
    required OnboardingStage stage,
    required bool salaryConfigured,
  }) async {
    final response = await ref.read(authRepositoryProvider).updateOnboarding(
          stage: stage,
          salaryConfigured: salaryConfigured,
        );
    state = state.copyWith(family: response.family, clearMockCode: true);
  }

  Future<void> inviteMember(String email) {
    return ref.read(authRepositoryProvider).inviteMember(email);
  }

  Future<void> signOut() async {
    final remembered = state.rememberedEmail;
    await ref.read(authRepositoryProvider).signOut();
    state = AuthState.signedOut(rememberedEmail: remembered);
  }
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);
