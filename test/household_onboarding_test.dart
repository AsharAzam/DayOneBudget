import 'package:day_one_budget/app/router/route_guard.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/data/auth_repository.dart';
import 'package:day_one_budget/features/auth/domain/auth_models.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a new household starts without a salary and demo data stays separate',
      () async {
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final auth = MockAuthRepository(store, MemoryTokenStore());
    final registered = await auth.register(
      const RegisterRequest(
        fullName: 'Sana Khan',
        email: 'sana@example.com',
        password: 'House1234',
        acceptedTerms: true,
      ),
    );
    await auth.verifyEmail(
      email: 'sana@example.com',
      code: registered.mockCode!,
    );
    final created = await auth.createFamily(
      familyName: 'Khan House',
      founderPin: '2468',
      country: 'Pakistan',
    );
    final family = created.family!;
    expect(family.onboarding, OnboardingStage.salary);
    expect(family.salaryConfigured, isFalse);
    final profile = store.profileFor(family.householdId);
    expect(profile.salaryAmount, 0);
    expect(profile.salaryConfigured, isFalse);
    expect(profile.country, 'Pakistan');
    expect(profile.currencyCode, 'PKR');
    expect(profile.earners.single.expectedAmount, isNull);
    expect(store.household.salaryAmount, 250000);
    expect(store.salaryPayments, isEmpty);

    final salary = MockSalarySettingsRepository(store);
    await salary.saveExpectedSalary(
      householdId: family.householdId,
      memberId: registered.user.id,
      amount: 180000,
      salaryDay: 12,
    );
    expect(profile.salaryAmount, 180000);
    expect(profile.salaryDay, 12);
    expect(profile.earners.single.expectedAmount, 180000);
    expect(store.household.salaryAmount, 250000);
    expect(store.salaryPayments, isEmpty);

    final reviewed = await auth.updateOnboarding(
      stage: OnboardingStage.invite,
      salaryConfigured: true,
    );
    expect(reviewed.family!.onboarding, OnboardingStage.invite);
    final finished = await auth.updateOnboarding(
      stage: OnboardingStage.complete,
      salaryConfigured: true,
    );
    expect(finished.family!.onboarding, OnboardingStage.complete);

    await auth.signOut();
    final again = await auth.signIn(
      const LoginRequest(email: 'sana@example.com', password: 'House1234'),
    );
    expect(again.family!.onboarding, OnboardingStage.complete);
    expect(again.family!.salaryConfigured, isTrue);
    expect(
      RouteGuard.redirect(
        session: null,
        account: AuthState(
          status: AuthStatus.signedIn,
          user: again.user,
          family: again.family,
        ),
        location: RoutePaths.home,
      ),
      RoutePaths.continueAs,
    );
  });

  test('skip leaves salary empty and join does not ask for a new salary',
      () async {
    final store = MockHouseholdStore();
    final auth = MockAuthRepository(store, MemoryTokenStore());
    final registered = await auth.register(
      const RegisterRequest(
        fullName: 'Sana Khan',
        email: 'sana@example.com',
        password: 'House1234',
        acceptedTerms: true,
      ),
    );
    await auth.verifyEmail(email: 'sana@example.com', code: registered.mockCode!);
    await auth.createFamily(familyName: 'Khan House', founderPin: '2468');
    final skipped = await auth.updateOnboarding(
      stage: OnboardingStage.complete,
      salaryConfigured: false,
    );
    expect(store.profileFor(skipped.family!.householdId).salaryAmount, 0);
    expect(
      RouteGuard.redirect(
        session: null,
        account: AuthState(
          status: AuthStatus.signedIn,
          user: skipped.user,
          family: skipped.family,
        ),
        location: RoutePaths.salarySetup,
      ),
      RoutePaths.continueAs,
    );

    await auth.signOut();
    final joiner = await auth.register(
      const RegisterRequest(
        fullName: 'Ali Raza',
        email: 'ali@example.com',
        password: 'House1234',
        acceptedTerms: true,
      ),
    );
    await auth.verifyEmail(email: 'ali@example.com', code: joiner.mockCode!);
    final preview = await auth.previewFamily(MockAccess.inviteCode);
    expect(preview.name, 'North House');
    expect(preview.salaryConfigured, isTrue);
    final joined = await auth.joinFamily(MockAccess.inviteCode);
    expect(joined.family!.onboarding, OnboardingStage.complete);
    expect(joined.family!.householdId, MockAccess.householdId);
    expect(store.extraHouseholds.length, 1);
  });

  test('salary edits change future income and keep recorded cycles', () async {
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final past = store.currentCycle();
    store.recordedCycles[past.id] = past;
    final salary = MockSalarySettingsRepository(store);
    final amina = AppSession(member: store.findMember('amina')!);
    final hira = AppSession(member: store.findMember('hira')!);

    await expectError<PermissionDeniedException>(
      salary.saveExpectedSalary(
        householdId: store.household.id,
        memberId: 'amina',
        amount: 90000,
        salaryDay: 7,
        actor: hira,
      ),
    );

    await salary.saveExpectedSalary(
      householdId: store.household.id,
      memberId: 'amina',
      amount: 180000,
      salaryDay: 9,
      actor: amina,
    );
    expect(store.recordedCycles[past.id]!.income, 250000);
    expect(store.household.salaryAmount, 180000);
    expect(store.household.salaryDay, 9);
    expect(store.salaryPayments, isEmpty);

    await salary.addEarnerSalary(
      actor: amina,
      memberId: 'omar',
      amount: 40000,
      salaryDay: 20,
    );
    expect(store.household.salaryAmount, 220000);
    expect(store.household.salaryDay, 9);
    expect(
      store.household.earners
          .firstWhere((item) => item.memberId == 'omar')
          .salaryDay,
      20,
    );
    expect(store.recordedCycles[past.id]!.income, 250000);
  });
}

Future<void> expectError<T extends Object>(Future<Object?> future) async {
  try {
    await future;
    fail('expected $T');
  } on T {
    return;
  }
}
