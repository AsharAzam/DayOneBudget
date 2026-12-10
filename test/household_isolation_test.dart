import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/home/presentation/home_screen.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:day_one_budget/features/approvals/data/approvals_repository.dart';
import 'package:day_one_budget/features/approvals/domain/approval_action.dart';
import 'package:day_one_budget/features/auth/data/auth_repository.dart';
import 'package:day_one_budget/features/auth/domain/auth_models.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/family_permissions/data/permissions_repository.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/household_inventory/data/inventory_repository.dart';
import 'package:day_one_budget/features/household_requests/data/requests_repository.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/notifications/data/notifications_repository.dart';
import 'package:day_one_budget/features/purchase_scheduler/data/purchase_scheduler_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_settings_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a new household starts with an empty book and North House stays intact',
      () {
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final created = store.createHousehold(
      id: 'household-khan',
      name: 'Khan House',
      country: 'Pakistan',
      currencyCode: 'PKR',
      founderId: 'user-sana',
      founderName: 'Sana Khan',
    );
    final khan = store.ledgerFor(created.id);
    final north = store.ledgerFor(store.household.id);

    expect(khan.templates, isEmpty);
    expect(khan.cycleExpenses, isEmpty);
    expect(khan.requests, isEmpty);
    expect(khan.allocations, isEmpty);
    expect(khan.carryForward, isEmpty);
    expect(khan.approvalHistory, isEmpty);
    expect(khan.salaryPayments, isEmpty);
    expect(khan.recordedCycles, isEmpty);
    expect(khan.savingsByCycle, isEmpty);
    expect(khan.scheduled, isEmpty);
    expect(khan.inventory, isEmpty);
    expect(khan.notifications, isEmpty);
    expect(identical(khan, north), isFalse);

    expect(store.household.salaryAmount, 250000);
    expect(store.household.salaryDay, 7);
    expect(north.templates.map((item) => item.name), contains('Rent'));
    expect(north.requests.map((item) => item.productName),
        containsAll(['School shoes', 'Rice 10kg', 'Water filter cartridge']));
    expect(north.inventory.map((item) => item.name), contains('Milk'));
    expect(north.scheduled, hasLength(2));
    expect(north.salaryPayments, isEmpty);

    final missing = store.ledgerFor('household-missing');
    expect(missing.requests, isEmpty);
    expect(missing.salaryPayments, isEmpty);
    expect(north.requests, hasLength(3));
  });

  test('households keep separate expenses, requests, and same-cycle payments',
      () async {
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final auth = MockAuthRepository(store, MemoryTokenStore());
    final created = await _createFounder(auth);
    final founderId = created.userId;
    final khanId = created.householdId;
    final founder = AppSession(member: store.findMember(founderId)!);
    final amina = AppSession(member: store.findMember('amina')!);
    final salary = MockSalarySettingsRepository(store);
    final planner = MockSalaryPlannerRepository(store);
    final requests = MockRequestsRepository(store);
    final inventory = MockInventoryRepository(store);
    final scheduler = MockPurchaseSchedulerRepository(store);
    final notifications = MockNotificationsRepository(store);

    expect(store.ledgerFor(khanId).templates, isEmpty);
    expect(store.ledgerFor(store.household.id).templates, hasLength(5));

    await salary.saveExpectedSalary(
      householdId: khanId,
      memberId: founderId,
      amount: 120000,
      salaryDay: 7,
      actor: founder,
    );
    expect(store.household.salaryAmount, 250000);
    expect(store.profileFor(khanId).salaryAmount, 120000);

    store.currentMemberId = founderId;
    store.templates.add(
      const RecurringExpenseTemplate(
        id: 'khan-rent',
        name: 'Khan rent',
        defaultAmount: 30000,
        category: ExpenseCategory.rent,
      ),
    );
    await requests.submit(
      actor: founder,
      draft: PurchaseRequestDraft(
        productName: 'Khan milk',
        category: ExpenseCategory.groceries,
        estimatedPrice: 250,
        priority: RequestPriority.normal,
        neededBy: DateTime(2026, 12, 12),
        note: 'For Khan House',
        fromSmartScan: false,
      ),
    );
    await inventory.add(
      actor: founder,
      name: 'Khan soap',
      quantity: 2,
      unit: 'bar',
      category: ExpenseCategory.household,
      lowStock: false,
    );
    final khanCycle = store.currentCycle();
    await scheduler.add(
      actor: founder,
      name: 'Khan internet',
      estimatedAmount: 2000,
      plannedDate: khanCycle.start.add(const Duration(days: 2)),
      note: 'Khan only',
    );
    await planner.confirmSalary(
      actor: founder,
      amount: 40000,
      receivedDate: DateTime(2026, 12, 8),
      notes: 'Khan transfer',
    );
    final khanBudget = await planner.openCycle(null);

    store.currentMemberId = 'amina';
    await planner.confirmSalary(
      actor: amina,
      amount: 90000,
      receivedDate: DateTime(2026, 12, 8),
      notes: 'North transfer',
    );
    final northBudget = await planner.openCycle(null);
    final cycleId = northBudget.cycle.id;

    expect(khanBudget.cycle.id, cycleId);
    expect(khanBudget.expenses.map((item) => item.name), ['Khan rent']);
    expect(northBudget.expenses.map((item) => item.name), contains('Rent'));
    expect(northBudget.expenses.map((item) => item.name),
        isNot(contains('Khan rent')));
    expect(store.ledgerFor(khanId).recordedCycles[cycleId]!.income, 120000);
    expect(store.ledgerFor(store.household.id).recordedCycles[cycleId]!.income,
        250000);

    expect(
      store.ledgerFor(khanId).salaryPayments.map((item) => item.amount),
      [40000],
    );
    expect(
      store.ledgerFor(khanId).salaryPayments.single.salaryCycleId,
      cycleId,
    );
    expect(
      store.ledgerFor(store.household.id).salaryPayments.map((item) => item.amount),
      [90000],
    );
    expect(
      store.ledgerFor(store.household.id).salaryPayments.single.salaryCycleId,
      cycleId,
    );
    expect(
      store.ledgerFor(khanId).salaryPayments.single.notes,
      'Khan transfer',
    );

    store.currentMemberId = founderId;
    expect(
      (await requests.list()).map((item) => item.productName),
      ['Khan milk'],
    );
    expect((await inventory.list()).map((item) => item.name), ['Khan soap']);
    expect((await scheduler.list()).map((item) => item.name), ['Khan internet']);
    expect((await notifications.list()).map((item) => item.subject),
        ['Khan milk']);
    expect((await planner.salarySummary(null)).payments.single.amount, 40000);

    store.currentMemberId = 'hira';
    final northRequests = await requests.list();
    expect(northRequests.map((item) => item.productName),
        contains('School shoes'));
    expect(northRequests.map((item) => item.productName),
        isNot(contains('Khan milk')));
    expect((await inventory.list()).map((item) => item.name), contains('Milk'));
    expect((await inventory.list()).map((item) => item.name),
        isNot(contains('Khan soap')));
    expect((await scheduler.list()).map((item) => item.name),
        contains('Internet bill'));
    expect((await notifications.list()).map((item) => item.subject),
        contains('School shoes'));
    expect(store.salaryPayments.single.amount, 90000);

    store.currentMemberId = founderId;
    expect((await requests.list()).map((item) => item.productName),
        isNot(contains('School shoes')));
    expect(store.ledgerFor(store.household.id).requests, hasLength(3));
    expect(store.household.salaryAmount, 250000);

    await expectError<ValidationException>(
      MockApprovalsRepository(store).decide(
        actor: founder,
        requestId: 'req-shoes',
        action: ApprovalAction.approve,
        note: '',
      ),
    );
    expect(
      store.ledgerFor(store.household.id).requests
          .firstWhere((item) => item.id == 'req-shoes')
          .status,
      RequestStatus.pending,
    );
    expect(store.ledgerFor(khanId).allocations, isEmpty);

    final hiraBefore = store.findMember('hira')!.permissions;
    await expectError<PermissionDeniedException>(
      MockPermissionsRepository(store).update(
        actor: founder,
        memberId: 'hira',
        permissions: FamilyPermissions.householdLimited,
      ),
    );
    expect(
      store.findMember('hira')!.permissions.canUseSmartScan,
      hiraBefore.canUseSmartScan,
    );
  });

  test('joining an existing household uses that household book', () async {
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final auth = MockAuthRepository(store, MemoryTokenStore());
    final created = await _createFounder(auth);
    final founderId = created.userId;
    final khanId = created.householdId;
    store.currentMemberId = founderId;
    await MockRequestsRepository(store).submit(
      actor: AppSession(member: store.findMember(founderId)!),
      draft: PurchaseRequestDraft(
        productName: 'Khan milk',
        category: ExpenseCategory.groceries,
        estimatedPrice: 250,
        priority: RequestPriority.normal,
        neededBy: DateTime(2026, 12, 12),
        note: 'Khan only',
        fromSmartScan: false,
      ),
    );
    final north = store.ledgerFor(MockAccess.householdId);
    final northRequests = north.requests.length;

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
    final joined = await auth.joinFamily(MockAccess.inviteCode);

    expect(joined.family!.householdId, MockAccess.householdId);
    expect(store.extraHouseholds.length, 1);
    expect(identical(store.ledgerFor(MockAccess.householdId), north), isTrue);
    expect(north.requests, hasLength(northRequests));
    expect(north.requests.map((item) => item.productName),
        contains('School shoes'));
    expect(north.requests.map((item) => item.productName),
        isNot(contains('Khan milk')));
    expect(
      store.ledgerFor(khanId).requests.map((item) => item.productName),
      ['Khan milk'],
    );

    store.currentMemberId = 'amina';
    expect(
      (await MockRequestsRepository(store).list())
          .map((item) => item.productName),
      contains('School shoes'),
    );
    expect(store.ledgerFor(khanId).requests.single.productName, 'Khan milk');
  });

  test('unknown and new households do not inherit North House salary', () async {
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final before = store.extraHouseholds.length;
    final north = store.profileFor(store.household.id);
    expect(north.salaryAmount, 250000);
    expect(north.salaryDay, 7);
    expect(north.salaryConfigured, isTrue);

    final unknown = store.profileFor('household-does-not-exist');
    expect(unknown.salaryAmount, 0);
    expect(unknown.salaryConfigured, isFalse);
    expect(unknown.salaryDay, isNot(7));
    expect(identical(unknown, store.household), isFalse);
    expect(store.extraHouseholds.length, before);
    expect(store.ledgerFor(unknown.id).templates, isEmpty);
    expect(store.ledgerFor(unknown.id).salaryPayments, isEmpty);
    expect(store.ledgerFor(unknown.id).requests, isEmpty);
    expect(store.profileFor(store.household.id).salaryDay, 7);
    expect(store.household.salaryAmount, 250000);

    final created = store.createHousehold(
      id: 'household-azam',
      name: 'Azam Family',
      country: 'Pakistan',
      currencyCode: 'PKR',
      founderId: 'user-azam',
      founderName: 'Azam',
    );
    expect(created.salaryAmount, 0);
    expect(created.salaryConfigured, isFalse);
    expect(created.salaryDay, isNot(7));
    expect(store.profileFor(created.id).salaryAmount, isNot(250000));

    store.members.add(
      HouseholdMember(
        id: 'user-azam',
        name: 'Azam',
        role: AppRole.earner,
        permissions: FamilyPermissions.earnerAdmin,
        householdId: created.id,
        pinDigest: 'unused',
      ),
    );
    store.currentMemberId = 'amina';
    expect(store.activeProfile.salaryAmount, 250000);
    expect(store.activeProfile.salaryDay, 7);
    expect(store.currentCycle().income, 250000);

    store.currentMemberId = 'user-azam';
    expect(store.activeProfile.id, created.id);
    expect(store.activeProfile.salaryAmount, 0);
    expect(store.activeProfile.salaryDay, isNot(7));
    expect(store.currentCycle().income, 0);
    expect(store.currentCycle().start, isNot(DateTime(2026, 12, 7)));
    expect(store.ledgerFor(created.id).requests, isEmpty);
    expect(store.ledgerFor(store.household.id).requests, hasLength(3));

    store.currentMemberId = 'amina';
    expect(store.activeProfile.salaryAmount, 250000);
    expect(store.activeProfile.salaryDay, 7);
  });

  test('joining a household loads that household salary', () async {
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final auth = MockAuthRepository(store, MemoryTokenStore());
    final created = await _createFounder(auth);
    await MockSalarySettingsRepository(store).saveExpectedSalary(
      householdId: created.householdId,
      memberId: created.userId,
      amount: 180000,
      salaryDay: 12,
      actor: AppSession(member: store.findMember(created.userId)!),
    );
    final code = created.inviteCode;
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
    final preview = await auth.previewFamily(code);
    expect(preview.householdId, created.householdId);
    expect(preview.salaryConfigured, isTrue);
    final joined = await auth.joinFamily(code);
    expect(joined.family!.householdId, created.householdId);
    expect(joined.family!.salaryConfigured, isTrue);
    final profile = store.profileFor(joined.family!.householdId);
    expect(profile.salaryAmount, 180000);
    expect(profile.salaryDay, 12);
    expect(store.household.salaryAmount, 250000);
    expect(store.household.salaryDay, 7);
    expect(store.ledgerFor(created.householdId).requests, isEmpty);
    expect(store.ledgerFor(store.household.id).requests, hasLength(3));
  });

  testWidgets('dashboard prompts for salary when the household is not configured',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final tokens = MemoryTokenStore();
    final auth = MockAuthRepository(store, tokens);
    final created = await _createFounder(auth);
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(tokens),
        mockStoreProvider.overrideWithValue(store),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.notifier).signIn(
          created.userId,
          pin: '2468',
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('salary-not-configured')), findsOneWidget);
    expect(
      find.text("Your household income isn't set up yet."),
      findsOneWidget,
    );
    expect(find.byKey(const Key('setup-salary-action')), findsOneWidget);
    expect(find.byKey(const Key('salary-confirmation-card')), findsNothing);
    expect(find.text('Rs 250,000'), findsNothing);
  });
}

Future<({String userId, String householdId, String inviteCode})> _createFounder(
  MockAuthRepository auth,
) async {
  final registered = await auth.register(
    const RegisterRequest(
      fullName: 'Sana Khan',
      email: 'sana@example.com',
      password: 'House1234',
      acceptedTerms: true,
    ),
  );
  await auth.verifyEmail(email: 'sana@example.com', code: registered.mockCode!);
  final family = await auth.createFamily(
    familyName: 'Khan House',
    founderPin: '2468',
  );
  return (
    userId: registered.user.id,
    householdId: family.family!.householdId,
    inviteCode: family.mockCode!,
  );
}

Future<void> expectError<T extends Object>(Future<Object?> future) async {
  try {
    await future;
    fail('expected $T');
  } on T {
    return;
  }
}
