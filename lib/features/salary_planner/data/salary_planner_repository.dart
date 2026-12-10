import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/network/api_client.dart';
import 'package:day_one_budget/core/network/api_endpoints.dart';
import 'package:day_one_budget/features/approvals/domain/approval_action.dart';
import 'package:day_one_budget/features/approvals/domain/approval_record.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';
import 'package:day_one_budget/features/salary_planner/domain/cycle_budget.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';

abstract class SalaryPlannerRepository {
  Future<SalaryPlan> currentPlan();

  Future<SalaryPlan> updateExpense({
    required AppSession actor,
    required String expenseId,
    required double amount,
    required bool updateFutureAmount,
  });

  Future<SalaryPlan> addOneOff({
    required AppSession actor,
    required String name,
    required double amount,
    required ExpenseCategory category,
  });

  Future<CycleBudget> openCycle(String? cycleId);

  Future<CycleBudget> allocateRequest({
    required AppSession actor,
    required String requestId,
  });

  Future<CycleBudget> deferApproved({
    required AppSession actor,
    required String requestId,
    required String reason,
    required DateTime targetCycleStart,
  });

  Future<CycleBudget> setSavings({
    required AppSession actor,
    required double amount,
  });

  Future<SalarySummary> salarySummary(String? cycleId);

  Future<SalarySummary> confirmSalary({
    required AppSession actor,
    required int amount,
    required DateTime receivedDate,
    SalaryPaymentMethod? paymentMethod,
    String? notes,
    String? earnerMemberId,
  });
}

class MockSalaryPlannerRepository implements SalaryPlannerRepository {
  MockSalaryPlannerRepository(this._store);

  final MockHouseholdStore _store;
  final _service = const SalaryPlannerService();

  HouseholdLedger get _book => _store.activeLedger;

  @override
  Future<SalaryPlan> currentPlan() async {
    final cycle = _store.currentCycle();
    _freezeOpenedCycles(cycle);
    final materialized = _service.materialize(
      cycle: cycle,
      templates: _templatesFor(cycle),
      existing: _book.cycleExpenses,
    );
    _book.cycleExpenses
      ..removeWhere((expense) => expense.cycleId == cycle.id)
      ..addAll(materialized);
    _book.recordedCycles[cycle.id] = cycle;
    await _store.persist();
    return SalaryPlan(
      cycle: cycle,
      expenses: List<CycleExpense>.unmodifiable(materialized),
      templates: List<RecurringExpenseTemplate>.unmodifiable(_book.templates),
      today: dateOnly(_store.today()),
      confirmedIncome: _confirmed(cycle.id).toDouble(),
    );
  }

  @override
  Future<SalaryPlan> updateExpense({
    required AppSession actor,
    required String expenseId,
    required double amount,
    required bool updateFutureAmount,
  }) async {
    PermissionPolicy.assertCanEditSalary(actor);
    if (updateFutureAmount) {
      PermissionPolicy.assertCanUpdateFutureAmount(actor);
    }
    final index =
        _book.cycleExpenses.indexWhere((expense) => expense.id == expenseId);
    if (index < 0) {
      throw const ValidationException(
          'That expense is not in the household plan.');
    }
    final current = _book.cycleExpenses[index];
    if (current.cycleId != _store.currentCycle().id) {
      throw const ValidationException(
          'This salary cycle is kept as it was.');
    }
    RecurringExpenseTemplate? template;
    if (current.templateId != null) {
      for (final item in _book.templates) {
        if (item.id == current.templateId) template = item;
      }
    }
    final result = _service.editAmount(
      expense: current,
      template: template,
      newAmount: amount,
      updateFutureAmount: updateFutureAmount,
    );
    _book.cycleExpenses[index] = result.expense;
    final updatedTemplate = result.template;
    if (updatedTemplate != null) {
      _store.replaceTemplate(updatedTemplate);
    }
    return currentPlan();
  }

  @override
  Future<SalaryPlan> addOneOff({
    required AppSession actor,
    required String name,
    required double amount,
    required ExpenseCategory category,
  }) async {
    PermissionPolicy.assertCanEditSalary(actor);
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Enter a name for this expense.');
    }
    if (amount <= 0) {
      throw const ValidationException('Enter an amount greater than zero.');
    }
    final cycle = _store.currentCycle();
    _book.cycleExpenses.add(
      CycleExpense(
        id: _store.ids.next('expense'),
        cycleId: cycle.id,
        templateId: null,
        name: trimmed,
        amount: amount,
        category: category,
        isRecurringInstance: false,
      ),
    );
    return currentPlan();
  }

  final _budget = const CycleBudgetCalculator();

  @override
  Future<CycleBudget> openCycle(String? cycleId) async {
    final live = await currentPlan();
    final timeline = _timeline(live.cycle);
    for (final cycle in timeline) {
      if (cycle.id != live.cycle.id && !cycle.start.isAfter(live.cycle.start)) {
        _persistClosedCycle(cycle);
      }
    }
    final selected = _selected(timeline, cycleId);
    final today = dateOnly(_store.today());
    final isCurrent = selected.id == live.cycle.id;
    final isFuture = dateOnly(selected.start).isAfter(today);
    final List<CycleExpense> expenses;
    if (isCurrent) {
      expenses = live.expenses;
    } else if (isFuture) {
      expenses = _service.materialize(
        cycle: selected,
        templates: _book.templates,
        existing: const [],
      );
    } else {
      _persistClosedCycle(selected);
      expenses = _book.cycleExpenses
          .where((expense) => expense.cycleId == selected.id)
          .toList();
    }
    final budget = _budget.build(
      cycle: _book.recordedCycles[selected.id] ?? selected,
      today: today,
      isCurrent: isCurrent,
      isPreview: isFuture,
      expenses: expenses,
      requests: _book.requests,
      allocations: _book.allocations,
      carryForward: _book.carryForward,
      scheduled: _book.scheduled,
      savings: _book.savingsByCycle[selected.id] ?? 0,
      confirmedIncome: _confirmed(selected.id).toDouble(),
      actualExpenses: _book.actualExpenses,
      earners: _earnerLines(selected.id, includeExpected: isCurrent || isFuture),
      timeline: [
        for (final cycle in timeline)
          _book.recordedCycles[cycle.id] ?? cycle,
      ],
    );
    await _store.persist();
    return budget;
  }

  @override
  Future<CycleBudget> allocateRequest({
    required AppSession actor,
    required String requestId,
  }) async {
    PermissionPolicy.assertCanEditSalary(actor);
    final request = _request(requestId);
    if (request.status != RequestStatus.approved) {
      throw const ValidationException(
        'Only an approved request can be allocated to this cycle.',
      );
    }
    final cycle = _store.currentCycle();
    final existing = _hold(requestId);
    if (existing != null) {
      if (existing.cycleId == cycle.id) return openCycle(cycle.id);
      throw const ValidationException(
        'This request is already allocated. The amount was not changed.',
      );
    }
    _book.allocations.add(
      AllocationHold(
        id: _store.ids.next('allocation'),
        requestId: request.id,
        cycleId: cycle.id,
        estimatedAmount: request.estimatedPrice,
        createdAt: _store.today(),
      ),
    );
    return openCycle(cycle.id);
  }

  @override
  Future<CycleBudget> deferApproved({
    required AppSession actor,
    required String requestId,
    required String reason,
    required DateTime targetCycleStart,
  }) async {
    PermissionPolicy.assertCanDecide(actor);
    final note = reason.trim();
    if (note.isEmpty) {
      throw const ValidationException(
        'Enter a reason before deferring this request.',
      );
    }
    final request = _request(requestId);
    if (request.status != RequestStatus.approved) {
      throw const ValidationException(
        'Only an approved request can be deferred from the salary plan.',
      );
    }
    final target = _cycleStarting(targetCycleStart);
    final current = _store.currentCycle();
    if (target == null || !target.start.isAfter(current.start)) {
      throw const ValidationException('Choose a later salary cycle.');
    }
    _book.allocations.removeWhere((item) => item.requestId == request.id);
    _book.carryForward.removeWhere((item) => item.requestId == request.id);
    _book.carryForward.insert(
      0,
      CarryForwardItem(
        id: _store.ids.next('carry'),
        requestId: request.id,
        targetCycleId: target.id,
        reason: note,
        createdAt: _store.today(),
      ),
    );
    _store.replaceRequest(
      request.copyWith(
        status: RequestStatus.deferred,
        decisionNote: note,
        decidedById: actor.member.id,
        decidedAt: _store.today(),
        targetCycleId: target.id,
      ),
    );
    _book.approvalHistory.insert(
      0,
      ApprovalEvent(
        id: _store.ids.next('decision'),
        requestId: request.id,
        action: ApprovalAction.defer,
        status: RequestStatus.deferred,
        actorId: actor.member.id,
        actorName: actor.member.name,
        reason: note,
        createdAt: _store.today(),
        targetCycleId: target.id,
      ),
    );
    _store.addNotification(
      AppNotification(
        id: _store.ids.next('note'),
        kind: NotificationKind.requestDeferred,
        actorName: actor.member.name,
        subject: request.productName,
        createdAt: _store.today(),
        read: false,
        detail: note,
      ),
    );
    return openCycle(current.id);
  }

  @override
  Future<CycleBudget> setSavings({
    required AppSession actor,
    required double amount,
  }) async {
    PermissionPolicy.assertCanEditSalary(actor);
    if (amount < 0) {
      throw const ValidationException(
          'Enter a savings amount of zero or more.');
    }
    final cycle = _store.currentCycle();
    _book.savingsByCycle[cycle.id] = amount;
    return openCycle(cycle.id);
  }

  PurchaseRequest _request(String requestId) {
    for (final request in _book.requests) {
      if (request.id == requestId) return request;
    }
    throw const ValidationException('That request is not in this household.');
  }

  AllocationHold? _hold(String requestId) {
    for (final hold in _book.allocations) {
      if (hold.requestId == requestId) return hold;
    }
    return null;
  }

  List<SalaryCycle> _timeline(SalaryCycle current) {
    final salaryDay = _store.activeProfile.salaryDay;
    final income = _store.activeProfile.salaryAmount;
    final previous = _store.calculator.cycleContaining(
      salaryDay: salaryDay,
      income: income,
      date: current.start.subtract(const Duration(days: 1)),
    );
    final upcoming = _store.calculator.upcoming(
      salaryDay: salaryDay,
      income: income,
      from: current.end,
      count: 2,
    );
    return [previous, current, ...upcoming];
  }

  SalaryCycle _selected(List<SalaryCycle> timeline, String? cycleId) {
    if (cycleId == null) return timeline[1];
    for (final cycle in timeline) {
      if (cycle.id == cycleId) return cycle;
    }
    final older = _cycleByStartId(cycleId);
    final current = timeline[1];
    if (older != null && !older.start.isAfter(current.start)) return older;
    throw const ValidationException(
        'That salary cycle is not in this household.');
  }

  /// A closed cycle whose id is its start date. Future ids stay out of this lookup.
  SalaryCycle? _cycleByStartId(String cycleId) {
    final parts = cycleId.split('-');
    if (parts.length != 3) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) return null;
    final cycle = _store.calculator.cycleContaining(
      salaryDay: _salaryDay,
      income: _store.activeProfile.salaryAmount,
      date: DateTime(year, month, day),
    );
    if (cycle.id != cycleId) return null;
    return cycle;
  }

  void _persistClosedCycle(SalaryCycle cycle) {
    _captureSnapshot(cycle);
    final existing = _book.cycleExpenses
        .where((expense) => expense.cycleId == cycle.id)
        .toList();
    if (existing.isEmpty) {
      _book.cycleExpenses.addAll(
        _service.materialize(
          cycle: cycle,
          templates: _templatesFor(cycle),
          existing: _book.cycleExpenses,
        ),
      );
    }
    _book.recordedCycles.putIfAbsent(cycle.id, () => cycle);
  }

  void _freezeOpenedCycles(SalaryCycle current) {
    _captureSnapshot(current);
    final previous = _store.calculator.cycleContaining(
      salaryDay: _salaryDay,
      income: _store.activeProfile.salaryAmount,
      date: current.start.subtract(const Duration(days: 1)),
    );
    if (previous.id == current.id) return;
    _captureSnapshot(previous);
    _book.recordedCycles.putIfAbsent(previous.id, () => previous);
  }

  void _captureSnapshot(SalaryCycle cycle) {
    if (_book.recurringSnapshots.containsKey(cycle.id)) return;
    _book.recurringSnapshots[cycle.id] = [
      for (final template in _book.templates)
        if (!template.archived)
          CycleRecurringSnapshot(
          cycleId: cycle.id,
          templateId: template.id,
          name: template.name,
          amount: template.defaultAmount,
          category: template.category,
        ),
    ];
  }

  List<RecurringExpenseTemplate> _templatesFor(SalaryCycle cycle) {
    final snapshot = _book.recurringSnapshots[cycle.id];
    if (snapshot == null) return _book.templates;
    return [for (final item in snapshot) item.toTemplate()];
  }

  int get _salaryDay {
    final day = _store.activeProfile.salaryDay;
    if (day < 1 || day > 31) return 1;
    return day;
  }

  @override
  Future<SalarySummary> salarySummary(String? cycleId) async {
    final live = await currentPlan();
    final timeline = _timeline(live.cycle);
    final selected = _selected(timeline, cycleId);
    final isCurrent = selected.id == live.cycle.id;
    final isFuture = dateOnly(selected.start).isAfter(dateOnly(_store.today()));
    final stored = _book.recordedCycles[selected.id];
    final cycle = isCurrent ? live.cycle : (stored ?? selected);
    return SalarySummary(
      cycle: cycle,
      expectedAmount: cycle.income.round(),
      payments: _paymentsFor(selected.id),
      timeline: [
        for (final item in timeline) _book.recordedCycles[item.id] ?? item,
      ],
      today: dateOnly(_store.today()),
      isCurrent: isCurrent,
      earners: _earnerLines(selected.id, includeExpected: isCurrent || isFuture),
    );
  }

  @override
  Future<SalarySummary> confirmSalary({
    required AppSession actor,
    required int amount,
    required DateTime receivedDate,
    SalaryPaymentMethod? paymentMethod,
    String? notes,
    String? earnerMemberId,
  }) async {
    PermissionPolicy.assertCanConfirmSalary(actor);
    if (actor.member.householdId != _store.activeProfile.id) {
      throw const PermissionDeniedException(
        'That salary payment is not in this household.',
      );
    }
    final earner = _earnerMember(actor, earnerMemberId);
    if (amount <= 0) {
      throw const ValidationException('Enter an amount greater than zero.');
    }
    final cycle = _store.currentCycle();
    final day = dateOnly(receivedDate);
    if (!cycle.contains(day)) {
      throw const ValidationException(
        'Choose a date inside the open salary cycle.',
      );
    }
    final pause = _store.beforeSalaryConfirm;
    if (pause != null) await pause();
    final note = notes?.trim();
    final salaryDay = _store.activeProfile.earners
            .where((item) => item.memberId == earner.id)
            .map((item) => item.salaryDay)
            .whereType<int>()
            .firstOrNull ??
        _salaryDay;
    final earnerCycle = const EarnerCycleCalculator().monthly(
      householdId: _store.activeProfile.id,
      earnerId: earner.id,
      salaryDay: salaryDay,
      date: day,
      currencyCode: householdCurrencyCode,
    );
    _book.salaryPayments.add(
      SalaryPayment(
        id: _store.ids.next('salary-payment'),
        salaryCycleId: cycle.id,
        amount: amount,
        currencyCode: householdCurrencyCode,
        receivedDate: day,
        paymentMethod: paymentMethod,
        notes: note == null || note.isEmpty ? null : note,
        status: SalaryPaymentStatus.confirmed,
        earnerMemberId: earner.id,
        earnerName: earner.name,
        householdId: _store.activeProfile.id,
        earnerCycleId: earnerCycle.id,
        createdByMemberId: actor.member.id,
        createdAt: _store.today(),
      ),
    );
    await _store.persist();
    return salarySummary(cycle.id);
  }

  int _confirmed(String cycleId) {
    var total = 0;
    for (final payment in _book.salaryPayments) {
      if (payment.salaryCycleId == cycleId &&
          payment.status == SalaryPaymentStatus.confirmed) {
        total += payment.amount;
      }
    }
    return total;
  }

  HouseholdMember _earnerMember(AppSession actor, String? requestedId) {
    final id = requestedId == null || requestedId.trim().isEmpty
        ? actor.member.id
        : requestedId.trim();
    final member = _store.findMember(id);
    if (member == null || member.householdId != actor.member.householdId) {
      throw const ValidationException('That earner is not in this household.');
    }
    if (member.role != AppRole.earner) {
      throw const ValidationException(
        'Salary can only be recorded for an earner.',
      );
    }
    return member;
  }

  List<EarnerCycleIncome> _earnerLines(
    String cycleId, {
    required bool includeExpected,
  }) {
    final payments = _paymentsFor(cycleId);
    return [
      for (final earner in _store.activeProfile.earners)
        EarnerCycleIncome(
          memberId: earner.memberId,
          name: earner.earnerName,
          currencyCode: earner.currencyCode,
          salaryDay: earner.salaryDay,
          active: earner.active,
          configured: earner.isConfigured,
          expectedAmount: includeExpected && earner.countsTowardExpected
              ? earner.expectedAmount!
              : 0,
          receivedAmount: _receivedFor(payments, earner.memberId),
        ),
    ];
  }

  int _receivedFor(List<SalaryPayment> payments, String memberId) {
    var total = 0;
    for (final payment in payments) {
      if (payment.earnerMemberId == memberId &&
          payment.status == SalaryPaymentStatus.confirmed) {
        total += payment.amount;
      }
    }
    return total;
  }

  List<SalaryPayment> _paymentsFor(String cycleId) {
    final items = _book.salaryPayments
        .where((payment) => payment.salaryCycleId == cycleId)
        .toList();
    items.sort((a, b) {
      final byDate = b.receivedDate.compareTo(a.receivedDate);
      if (byDate != 0) return byDate;
      return b.id.compareTo(a.id);
    });
    return items;
  }

  SalaryCycle? _cycleStarting(DateTime start) {
    final day = dateOnly(start);
    final live = _store.currentCycle();
    final cycles = _store.calculator.upcoming(
      salaryDay: _store.activeProfile.salaryDay,
      income: _store.activeProfile.salaryAmount,
      from: live.start,
      count: 8,
    );
    for (final cycle in cycles) {
      if (dateOnly(cycle.start) == day) return cycle;
    }
    return null;
  }
}

class RemoteSalaryPlannerRepository implements SalaryPlannerRepository {
  RemoteSalaryPlannerRepository(this._client, this._householdId);

  final ApiClient _client;
  final String _householdId;

  @override
  Future<SalaryPlan> currentPlan() {
    return _client.get(
      ApiEndpoints.salaryPlan(_householdId),
      (json) => SalaryPlan.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<SalaryPlan> updateExpense({
    required AppSession actor,
    required String expenseId,
    required double amount,
    required bool updateFutureAmount,
  }) {
    return _client.put(
      ApiEndpoints.cycleExpense(_householdId, expenseId),
      {'amount': amount, 'updateFutureAmount': updateFutureAmount},
      (json) => SalaryPlan.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<SalaryPlan> addOneOff({
    required AppSession actor,
    required String name,
    required double amount,
    required ExpenseCategory category,
  }) {
    return _client.post(
      ApiEndpoints.cycleExpenses(_householdId),
      {
        'name': name,
        'amount': amount,
        'category': category.toJson(),
        'updateFutureAmount': false,
      },
      (json) => SalaryPlan.fromJson(json as Map<String, dynamic>),
    );
  }

  CycleBudget _budget(Object? json) =>
      CycleBudget.fromJson(json as Map<String, dynamic>);

  @override
  Future<CycleBudget> openCycle(String? cycleId) {
    final path = ApiEndpoints.cycleBudget(_householdId);
    final query = cycleId == null ? path : '$path?cycleId=$cycleId';
    return _client.get(query, _budget);
  }

  @override
  Future<CycleBudget> allocateRequest({
    required AppSession actor,
    required String requestId,
  }) {
    return _client.post(
      ApiEndpoints.requestAllocation(_householdId, requestId),
      const {'apply': true},
      _budget,
    );
  }

  @override
  Future<CycleBudget> deferApproved({
    required AppSession actor,
    required String requestId,
    required String reason,
    required DateTime targetCycleStart,
  }) {
    return _client.post(
      ApiEndpoints.plannerDefer(_householdId, requestId),
      {
        'reason': reason,
        'targetCycleStart': targetCycleStart.toIso8601String(),
      },
      _budget,
    );
  }

  @override
  Future<CycleBudget> setSavings({
    required AppSession actor,
    required double amount,
  }) {
    return _client.put(
      ApiEndpoints.cycleSavings(_householdId, 'current'),
      {'amount': amount},
      _budget,
    );
  }

  SalarySummary _summary(Object? json) =>
      SalarySummary.fromJson(json as Map<String, dynamic>);

  @override
  Future<SalarySummary> salarySummary(String? cycleId) {
    final path = ApiEndpoints.salarySummary(_householdId);
    final query = cycleId == null ? path : '$path?cycleId=$cycleId';
    return _client.get(query, _summary);
  }

  @override
  Future<SalarySummary> confirmSalary({
    required AppSession actor,
    required int amount,
    required DateTime receivedDate,
    SalaryPaymentMethod? paymentMethod,
    String? notes,
    String? earnerMemberId,
  }) {
    PermissionPolicy.assertCanConfirmSalary(actor);
    return _client.post(
      ApiEndpoints.salaryPayments(_householdId),
      {
        'amount': amount,
        'receivedDate': dateOnly(receivedDate).toIso8601String(),
        'currencyCode': householdCurrencyCode,
        'paymentMethod': paymentMethod?.toJson(),
        'notes': notes,
        'earnerMemberId': earnerMemberId,
      },
      _summary,
    );
  }
}
