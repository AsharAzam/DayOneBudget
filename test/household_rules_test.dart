import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/ai_assistant/data/ai_repository.dart';
import 'package:day_one_budget/features/ai_assistant/domain/ai_language.dart';
import 'package:day_one_budget/features/ai_assistant/domain/ai_reply_composer.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/approvals/data/approvals_repository.dart';
import 'package:day_one_budget/features/approvals/domain/approval_action.dart';
import 'package:day_one_budget/features/family_permissions/data/permissions_repository.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/household_requests/data/requests_repository.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';
import 'package:day_one_budget/features/purchase_scheduler/data/purchase_scheduler_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/session/data/session_repository.dart';
import 'package:day_one_budget/features/smart_scan/data/smart_scan_repository.dart';
import 'package:day_one_budget/features/smart_scan/domain/smart_scan_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late MockHouseholdStore store;
  late MockSalaryPlannerRepository salary;
  late MockRequestsRepository requests;
  late MockApprovalsRepository approvals;
  late MockPurchaseSchedulerRepository scheduler;
  late MockSmartScanRepository scan;
  late MockSessionRepository session;

  late MemoryTokenStore tokens;

  setUp(() {
    store = MockHouseholdStore(clock: () => DateTime(2026, 12, 7));
    tokens = MemoryTokenStore();
    salary = MockSalaryPlannerRepository(store);
    requests = MockRequestsRepository(store);
    approvals = MockApprovalsRepository(store);
    scheduler = MockPurchaseSchedulerRepository(store);
    scan = MockSmartScanRepository(store, delay: Duration.zero);
    session = MockSessionRepository(store, tokens);
  });

  AppSession member(String id) => AppSession(member: store.findMember(id)!);

  Future<void> expectError<T extends Object>(Future<Object?> future) async {
    try {
      await future;
      fail('Expected $T');
    } on T {
      return;
    }
  }

  test('permissions json has no gender and approval is earner-only', () {
    expect(
        FamilyPermissions.earnerAdmin.toJson().containsKey('gender'), isFalse);
    final forced =
        FamilyPermissions.earnerAdmin.sanitizedFor(AppRole.householdMember);
    expect(forced.canApproveRequests, isFalse);
    expect(forced.canSubmitRequests, isTrue);
  });

  test('only an authorized earner can decide a request', () async {
    final shoes =
        store.requests.firstWhere((request) => request.id == 'req-shoes');
    await expectError<PermissionDeniedException>(
      approvals.decide(
        actor: member('hira'),
        requestId: shoes.id,
        action: ApprovalAction.approve,
        note: '',
      ),
    );
    await expectError<PermissionDeniedException>(
      approvals.decide(
        actor: member('omar'),
        requestId: shoes.id,
        action: ApprovalAction.reject,
        note: '',
      ),
    );

    final granted = await MockPermissionsRepository(store).update(
      actor: member('amina'),
      memberId: 'hira',
      permissions: FamilyPermissions.earnerAdmin,
    );
    expect(granted.permissions.canApproveRequests, isFalse);

    final scheduledBefore = store.scheduled.length;
    final expenseAmounts = [
      for (final expense in store.cycleExpenses) expense.amount
    ];
    final updated = await approvals.decide(
      actor: member('amina'),
      requestId: shoes.id,
      action: ApprovalAction.approve,
      note: 'Agreed for this cycle',
    );
    expect(updated.status, RequestStatus.approved);
    expect(store.scheduled.length, scheduledBefore);
    expect([for (final expense in store.cycleExpenses) expense.amount],
        expenseAmounts);
    expect(store.allocations.map((item) => item.requestId), contains('req-shoes'));
    expect(store.household.salaryAmount, 250000);
  });

  test('defer carries a request forward and reject keeps history', () async {
    final expenses = [for (final expense in store.cycleExpenses) expense.amount];
    final rice = store.requests.firstWhere((request) => request.id == 'req-rice');
    final filter =
        store.requests.firstWhere((request) => request.id == 'req-filter');
    final next = store.calculator.upcoming(
      salaryDay: store.household.salaryDay,
      income: store.household.salaryAmount,
      from: store.today(),
    )[1];

    await expectError<ValidationException>(
      approvals.decide(
        actor: member('amina'),
        requestId: rice.id,
        action: ApprovalAction.defer,
        note: '',
        targetCycleStart: next.start,
      ),
    );
    await expectError<ValidationException>(
      approvals.decide(
        actor: member('amina'),
        requestId: rice.id,
        action: ApprovalAction.defer,
        note: 'After the bill',
      ),
    );

    final deferred = await approvals.decide(
      actor: member('amina'),
      requestId: rice.id,
      action: ApprovalAction.defer,
      note: 'After the bill',
      targetCycleStart: next.start,
    );
    expect(deferred.status, RequestStatus.deferred);
    expect(deferred.targetCycleId, next.id);
    expect(store.carryForward.map((item) => item.requestId), contains(rice.id));
    expect(store.allocations.map((item) => item.requestId), isNot(contains(rice.id)));
    expect(
      store.notifications.map((item) => item.kind),
      contains(NotificationKind.requestDeferred),
    );

    await expectError<ValidationException>(
      approvals.decide(
        actor: member('amina'),
        requestId: filter.id,
        action: ApprovalAction.reject,
        note: '',
      ),
    );
    final rejected = await approvals.decide(
      actor: member('amina'),
      requestId: filter.id,
      action: ApprovalAction.reject,
      note: 'Not needed this year',
    );
    expect(rejected.status, RequestStatus.rejected);
    expect(store.requests.map((item) => item.id), contains(filter.id));
    expect(
      store.carryForward.map((item) => item.requestId),
      isNot(contains(filter.id)),
    );
    expect(
      store.approvalHistory.where((event) => event.requestId == filter.id).length,
      greaterThan(1),
    );
    await expectError<ValidationException>(
      approvals.decide(
        actor: member('amina'),
        requestId: filter.id,
        action: ApprovalAction.reject,
        note: 'Again',
      ),
    );
    expect([for (final expense in store.cycleExpenses) expense.amount], expenses);
    expect(store.household.salaryAmount, 250000);
  });

  test('household data stays shared when people switch', () async {
    final hira = await session.signIn('hira', pin: MockAccess.hiraPin);
    expect(await tokens.readToken(), isNull);
    await requests.submit(
      actor: hira,
      draft: PurchaseRequestDraft(
        productName: 'Notebooks',
        category: ExpenseCategory.education,
        estimatedPrice: 600,
        priority: RequestPriority.normal,
        neededBy: DateTime(2026, 12, 20),
        note: '',
        fromSmartScan: false,
      ),
    );
    await session.signOut();
    final amina = await session.signIn('amina', pin: MockAccess.aminaPin);
    final list = await requests.list();
    expect(list.map((request) => request.productName), contains('Notebooks'));
    expect(amina.member.id, 'amina');
  });

  test(
      'future amount is explicit and does not rewrite the open cycle by itself',
      () async {
    final amina = member('amina');
    final omar = member('omar');
    final hira = member('hira');
    final december = await salary.currentPlan();
    final rent =
        december.expenses.firstWhere((expense) => expense.templateId == 'rent');

    await expectError<PermissionDeniedException>(
      salary.updateExpense(
        actor: hira,
        expenseId: rent.id,
        amount: 1,
        updateFutureAmount: false,
      ),
    );
    await expectError<PermissionDeniedException>(
      salary.updateExpense(
        actor: omar,
        expenseId: rent.id,
        amount: 81000,
        updateFutureAmount: true,
      ),
    );
    expect(
        store.templates.firstWhere((item) => item.id == 'rent').defaultAmount,
        80000);

    await salary.updateExpense(
      actor: amina,
      expenseId: rent.id,
      amount: 81000,
      updateFutureAmount: false,
    );
    expect(
        store.templates.firstWhere((item) => item.id == 'rent').defaultAmount,
        80000);
    expect(
        store.cycleExpenses
            .firstWhere((expense) => expense.id == rent.id)
            .amount,
        81000);

    store.clock = () => DateTime(2027, 1, 10);
    final january = await salary.currentPlan();
    expect(
        january.expenses
            .firstWhere((expense) => expense.templateId == 'rent')
            .amount,
        80000);
    expect(
        store.cycleExpenses
            .firstWhere((expense) => expense.id == rent.id)
            .amount,
        81000);
  });

  test('smart scan identifies one product and waits for review', () async {
    await expectError<ScanPolicyException>(
      scan.identifyDetected(
        products: const [
          DetectedProduct.sampleMilk,
          DetectedProduct.sampleMilk
        ],
        language: AiLanguage.english,
      ),
    );
    await expectError<ScanPolicyException>(
      scan.identifyDetected(products: const [], language: AiLanguage.urdu),
    );

    final before = store.requests.length;
    final suggestion = await scan.identifySample(AiLanguage.romanUrdu);
    expect(suggestion.productName, 'Full cream doodh 1 liter');
    expect(suggestion.priceUncertain, isTrue);
    expect(suggestion.stockUncertain, isTrue);
    expect(store.requests, hasLength(before));

    final created = await scan.submitReviewed(
      actor: member('hira'),
      draft: PurchaseRequestDraft(
        productName: suggestion.productName,
        category: suggestion.category,
        estimatedPrice: suggestion.estimatedPrice,
        priority: suggestion.priority,
        neededBy: DateTime(2026, 12, 12),
        note: 'Reviewed',
        fromSmartScan: true,
      ),
    );
    expect(created.status, RequestStatus.pending);
    expect(created.fromSmartScan, isTrue);
    expect(store.requests, hasLength(before + 1));
  });

  test('planned purchases must sit inside the salary cycle and do not pay',
      () async {
    final cycle = await scheduler.currentCycle();
    await expectError<ValidationException>(
      scheduler.add(
        actor: member('amina'),
        name: 'Late bill',
        estimatedAmount: 100,
        plannedDate: cycle.end,
        note: '',
      ),
    );
    final added = await scheduler.add(
      actor: member('omar'),
      name: 'Milk run',
      estimatedAmount: 280,
      plannedDate: cycle.start.add(const Duration(days: 2)),
      note: 'No payment',
    );
    expect(added.estimatedAmount, 280);
    expect(store.requests.where((request) => request.productName == 'Milk run'),
        isEmpty);
  });

  test('assistant replies in English, Urdu, and Roman Urdu without paying',
      () async {
    final plan = await salary.currentPlan();
    final ai = MockAiRepository(delay: Duration.zero);
    final english = await ai.reply(
        prompt: 'How much is left?', language: AiLanguage.english, plan: plan);
    final urdu = await ai.reply(
        prompt: 'باقی کتنا ہے؟', language: AiLanguage.urdu, plan: plan);
    final roman = await ai.reply(
        prompt: 'kitna baqi hai?', language: AiLanguage.romanUrdu, plan: plan);
    expect(english, contains('Nothing is purchased automatically'));
    expect(urdu, contains('خود بخود نہیں'));
    expect(roman, contains('automatic nahi'));
    expect(AiReplyComposer.reply(prompt: 'scan', language: AiLanguage.english),
        contains('one product'));
  });
}
