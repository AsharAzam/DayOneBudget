import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/purchase_scheduler/domain/scheduled_purchase.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';

class ExpenseLinkChoice {
  const ExpenseLinkChoice({
    required this.id,
    required this.label,
    required this.reserved,
  });

  final String id;
  final String label;
  final int reserved;
}

class ExpenseLinkOptions {
  const ExpenseLinkOptions({
    required this.allocations,
    required this.installments,
  });

  final List<ExpenseLinkChoice> allocations;
  final List<ExpenseLinkChoice> installments;
}

class ExpenseSettlement {
  const ExpenseSettlement({
    this.reserved,
    required this.released,
    required this.excess,
  });

  final int? reserved;
  final int released;
  final int excess;
}

class PurchaseView {
  const PurchaseView({
    required this.expense,
    required this.settlement,
    required this.memberName,
    this.allocationLabel,
    this.installmentLabel,
    this.requestLabel,
  });

  final ActualExpense expense;
  final ExpenseSettlement settlement;
  final String memberName;
  final String? allocationLabel;
  final String? installmentLabel;
  final String? requestLabel;
}

class PurchaseList {
  const PurchaseList({
    required this.purchases,
    required this.cycles,
    required this.members,
  });

  final List<PurchaseView> purchases;
  final List<SalaryCycle> cycles;
  final List<HouseholdMember> members;
}

class ExpenseHistory {
  const ExpenseHistory({
    required this.cycle,
    required this.timeline,
    required this.expenses,
    required this.total,
    required this.count,
    required this.byCategory,
    required this.settlements,
  });

  final SalaryCycle cycle;
  final List<SalaryCycle> timeline;
  final List<ActualExpense> expenses;
  final int total;
  final int count;
  final Map<ExpenseCategory, int> byCategory;
  final Map<String, ExpenseSettlement> settlements;
}

abstract class ActualExpenseRepository {
  Future<ExpenseHistory> history({
    required AppSession actor,
    String? cycleId,
    ExpenseCategory? category,
  });

  Future<PurchaseList> purchases({
    required AppSession actor,
    String? cycleId,
    ExpenseCategory? category,
    ExpensePaymentMethod? paymentMethod,
    String? memberId,
    String? search,
    DateTime? from,
    DateTime? to,
  });

  Future<PurchaseView> purchase({
    required AppSession actor,
    required String expenseId,
  });

  Future<ExpenseLinkOptions> linkOptions({
    required AppSession actor,
    required DateTime expenseDate,
    String? exceptExpenseId,
  });

  Future<ActualExpense> get({
    required AppSession actor,
    required String expenseId,
  });

  Future<ActualExpense> create({
    required AppSession actor,
    required String title,
    required int amount,
    required ExpenseCategory category,
    required DateTime expenseDate,
    required ExpensePaymentMethod paymentMethod,
    required String currencyCode,
    String? description,
    String? linkedRecurringExpenseId,
    String? linkedRequestId,
    String? linkedAllocationId,
    String? linkedScheduledPurchaseId,
  });

  Future<ActualExpense> update({
    required AppSession actor,
    required String expenseId,
    required String title,
    required int amount,
    required ExpenseCategory category,
    required DateTime expenseDate,
    required ExpensePaymentMethod paymentMethod,
    String? description,
    bool updateLinks = false,
    String? linkedRecurringExpenseId,
    String? linkedRequestId,
    String? linkedAllocationId,
    String? linkedScheduledPurchaseId,
  });

  Future<void> delete({
    required AppSession actor,
    required String expenseId,
  });
}

class MockActualExpenseRepository implements ActualExpenseRepository {
  MockActualExpenseRepository(this._store);

  final MockHouseholdStore _store;

  HouseholdLedger get _book => _store.activeLedger;

  @override
  Future<ExpenseHistory> history({
    required AppSession actor,
    String? cycleId,
    ExpenseCategory? category,
  }) async {
    _guard(actor, write: false);
    final timeline = _timeline();
    final cycle = _selected(timeline, cycleId);
    final inCycle = _forCycle(cycle.id);
    final visible = category == null
        ? inCycle
        : inCycle.where((item) => item.category == category).toList();
    visible.sort((a, b) => b.expenseDate.compareTo(a.expenseDate));
    final totals = <ExpenseCategory, int>{};
    var total = 0;
    for (final expense in inCycle) {
      total += expense.amount;
      totals[expense.category] =
          (totals[expense.category] ?? 0) + expense.amount;
    }
    return ExpenseHistory(
      cycle: cycle,
      timeline: timeline,
      expenses: visible,
      total: total,
      count: inCycle.length,
      byCategory: totals,
      settlements: {for (final expense in inCycle) expense.id: _settlement(expense)},
    );
  }

  @override
  Future<PurchaseList> purchases({
    required AppSession actor,
    String? cycleId,
    ExpenseCategory? category,
    ExpensePaymentMethod? paymentMethod,
    String? memberId,
    String? search,
    DateTime? from,
    DateTime? to,
  }) async {
    _guard(actor, write: false);
    final query = search?.trim().toLowerCase() ?? '';
    final start = from == null ? null : dateOnly(from);
    final end = to == null ? null : dateOnly(to);
    final householdId = _store.activeProfile.id;
    final matched = <PurchaseView>[];
    for (final expense in _book.actualExpenses) {
      if (expense.householdId != householdId) continue;
      if (cycleId != null && expense.salaryCycleId != cycleId) continue;
      if (category != null && expense.category != category) continue;
      if (paymentMethod != null && expense.paymentMethod != paymentMethod) {
        continue;
      }
      if (memberId != null && expense.createdByMemberId != memberId) continue;
      if (query.isNotEmpty && !expense.title.toLowerCase().contains(query)) {
        continue;
      }
      final day = dateOnly(expense.expenseDate);
      if (start != null && day.isBefore(start)) continue;
      if (end != null && day.isAfter(end)) continue;
      matched.add(_purchaseView(expense));
    }
    matched.sort((a, b) => b.expense.expenseDate.compareTo(a.expense.expenseDate));
    return PurchaseList(
      purchases: matched,
      cycles: _recentCycles(6),
      members: [
        for (final member in _store.members)
          if (member.householdId == householdId) member,
      ],
    );
  }

  @override
  Future<PurchaseView> purchase({
    required AppSession actor,
    required String expenseId,
  }) async {
    _guard(actor, write: false);
    return _purchaseView(_find(expenseId));
  }

  PurchaseView _purchaseView(ActualExpense expense) {
    String? allocation;
    if (expense.linkedAllocationId != null) {
      for (final hold in _book.allocations) {
        if (hold.id != expense.linkedAllocationId) continue;
        allocation = hold.requestId;
        for (final request in _book.requests) {
          if (request.id == hold.requestId) allocation = request.productName;
        }
      }
    }
    String? installment;
    if (expense.linkedScheduledPurchaseId != null) {
      for (final item in _book.scheduled) {
        if (item.id == expense.linkedScheduledPurchaseId) installment = item.name;
      }
    }
    String? requestLabel;
    if (expense.linkedRequestId != null) {
      requestLabel = expense.linkedRequestId;
      for (final request in _book.requests) {
        if (request.id == expense.linkedRequestId) {
          requestLabel = request.productName;
        }
      }
    }
    final member = _store.findMember(expense.createdByMemberId);
    return PurchaseView(
      expense: expense,
      settlement: _settlement(expense),
      memberName: member?.name ?? expense.createdByMemberId,
      allocationLabel: allocation,
      installmentLabel: installment,
      requestLabel: requestLabel,
    );
  }

  List<SalaryCycle> _recentCycles(int count) {
    final cycles = <SalaryCycle>[];
    var cursor = _store.currentCycle();
    for (var index = 0; index < count; index++) {
      cycles.add(cursor);
      final previous = _store.calculator.cycleContaining(
        salaryDay: _salaryDay,
        income: _store.activeProfile.salaryAmount,
        date: cursor.start.subtract(const Duration(days: 1)),
      );
      if (previous.id == cursor.id) break;
      cursor = previous;
    }
    return cycles.reversed.toList();
  }

  @override
  Future<ExpenseLinkOptions> linkOptions({
    required AppSession actor,
    required DateTime expenseDate,
    String? exceptExpenseId,
  }) async {
    _guard(actor, write: false);
    final day = dateOnly(expenseDate);
    final cycle = _store.calculator.cycleContaining(
      salaryDay: _salaryDay,
      income: _store.activeProfile.salaryAmount,
      date: day,
    );
    final takenAllocations = _taken(
      exceptExpenseId: exceptExpenseId,
      read: (item) => item.linkedAllocationId,
    );
    final takenInstallments = _taken(
      exceptExpenseId: exceptExpenseId,
      read: (item) => item.linkedScheduledPurchaseId,
    );
    final allocations = <ExpenseLinkChoice>[];
    for (final hold in _book.allocations) {
      if (hold.cycleId != cycle.id || takenAllocations.contains(hold.id)) {
        continue;
      }
      var label = hold.requestId;
      for (final request in _book.requests) {
        if (request.id == hold.requestId) label = request.productName;
      }
      allocations.add(ExpenseLinkChoice(
        id: hold.id,
        label: label,
        reserved: hold.estimatedAmount.round(),
      ));
    }
    final installments = <ExpenseLinkChoice>[];
    for (final item in _book.scheduled) {
      if (!cycle.contains(item.plannedDate) ||
          takenInstallments.contains(item.id)) {
        continue;
      }
      installments.add(ExpenseLinkChoice(
        id: item.id,
        label: item.name,
        reserved: item.estimatedAmount.round(),
      ));
    }
    return ExpenseLinkOptions(
      allocations: allocations,
      installments: installments,
    );
  }

  @override
  Future<ActualExpense> get({
    required AppSession actor,
    required String expenseId,
  }) async {
    _guard(actor, write: false);
    return _find(expenseId);
  }

  @override
  Future<ActualExpense> create({
    required AppSession actor,
    required String title,
    required int amount,
    required ExpenseCategory category,
    required DateTime expenseDate,
    required ExpensePaymentMethod paymentMethod,
    required String currencyCode,
    String? description,
    String? linkedRecurringExpenseId,
    String? linkedRequestId,
    String? linkedAllocationId,
    String? linkedScheduledPurchaseId,
  }) async {
    _guard(actor, write: true);
    final cleaned = _title(title);
    _amount(amount);
    _currency(currencyCode);
    final day = dateOnly(expenseDate);
    final cycle = _store.calculator.cycleContaining(
      salaryDay: _salaryDay,
      income: _store.activeProfile.salaryAmount,
      date: day,
    );
    final links = _checkedLinks(
      cycleId: cycle.id,
      recurringId: linkedRecurringExpenseId,
      requestId: linkedRequestId,
      allocationId: linkedAllocationId,
      scheduledId: linkedScheduledPurchaseId,
    );
    final now = _store.today();
    final expense = ActualExpense(
      id: _store.ids.next('actual-expense'),
      householdId: _store.activeProfile.id,
      salaryCycleId: cycle.id,
      title: cleaned,
      category: category,
      amount: amount,
      currencyCode: _store.activeProfile.currencyCode,
      expenseDate: day,
      paymentMethod: paymentMethod,
      description: _note(description),
      createdByMemberId: actor.member.id,
      linkedRecurringExpenseId: links.recurringId,
      linkedRequestId: links.requestId,
      linkedAllocationId: links.allocationId,
      linkedScheduledPurchaseId: links.scheduledId,
      createdAt: now,
      updatedAt: now,
    );
    _book.actualExpenses.add(expense);
    await _store.persist();
    return expense;
  }

  @override
  Future<ActualExpense> update({
    required AppSession actor,
    required String expenseId,
    required String title,
    required int amount,
    required ExpenseCategory category,
    required DateTime expenseDate,
    required ExpensePaymentMethod paymentMethod,
    String? description,
    bool updateLinks = false,
    String? linkedRecurringExpenseId,
    String? linkedRequestId,
    String? linkedAllocationId,
    String? linkedScheduledPurchaseId,
  }) async {
    _guard(actor, write: true);
    final index = _index(expenseId);
    final current = _book.actualExpenses[index];
    final cleaned = _title(title);
    _amount(amount);
    final day = dateOnly(expenseDate);
    final cycle = _cycleById(current.salaryCycleId);
    if (!cycle.contains(day)) {
      throw const ValidationException(
        'Choose a date inside this salary cycle.',
      );
    }
    final links = _checkedLinks(
      cycleId: current.salaryCycleId,
      recurringId: updateLinks
          ? linkedRecurringExpenseId
          : current.linkedRecurringExpenseId,
      requestId: updateLinks ? linkedRequestId : current.linkedRequestId,
      allocationId:
          updateLinks ? linkedAllocationId : current.linkedAllocationId,
      scheduledId: updateLinks
          ? linkedScheduledPurchaseId
          : current.linkedScheduledPurchaseId,
      exceptExpenseId: current.id,
    );
    final updated = current.copyWith(
      title: cleaned,
      category: category,
      amount: amount,
      expenseDate: day,
      paymentMethod: paymentMethod,
      description: _note(description),
      clearDescription: _note(description) == null,
      linkedRecurringExpenseId: links.recurringId,
      clearRecurring: true,
      linkedRequestId: links.requestId,
      clearRequest: true,
      linkedAllocationId: links.allocationId,
      clearAllocation: true,
      linkedScheduledPurchaseId: links.scheduledId,
      clearScheduled: true,
      updatedAt: _store.today(),
    );
    _book.actualExpenses[index] = updated;
    await _store.persist();
    return updated;
  }

  @override
  Future<void> delete({
    required AppSession actor,
    required String expenseId,
  }) async {
    _guard(actor, write: true);
    final removed = _book.actualExpenses.length;
    _book.actualExpenses.removeWhere(
      (item) =>
          item.id == expenseId && item.householdId == _store.activeProfile.id,
    );
    if (_book.actualExpenses.length == removed) {
      throw const ValidationException('That expense is not in this household.');
    }
    await _store.persist();
  }

  void _guard(AppSession actor, {required bool write}) {
    if (write) {
      PermissionPolicy.assertCanManageExpenses(actor);
    } else if (!actor.permissions.canViewSalaryPlan &&
        !actor.permissions.canManageExpenses) {
      throw const PermissionDeniedException(
        'You do not have permission to view household expenses.',
      );
    }
    if (actor.member.householdId != _store.activeProfile.id) {
      throw const PermissionDeniedException(
        'That expense is not in this household.',
      );
    }
  }

  List<ActualExpense> _forCycle(String cycleId) {
    final householdId = _store.activeProfile.id;
    return _book.actualExpenses
        .where((item) =>
            item.householdId == householdId && item.salaryCycleId == cycleId)
        .toList();
  }

  ActualExpense _find(String expenseId) {
    for (final expense in _book.actualExpenses) {
      if (expense.id == expenseId &&
          expense.householdId == _store.activeProfile.id) {
        return expense;
      }
    }
    throw const ValidationException('That expense is not in this household.');
  }

  int _index(String expenseId) {
    final index = _book.actualExpenses.indexWhere((item) =>
        item.id == expenseId && item.householdId == _store.activeProfile.id);
    if (index < 0) {
      throw const ValidationException('That expense is not in this household.');
    }
    return index;
  }

  List<SalaryCycle> _timeline() {
    final current = _store.currentCycle();
    final previous = _store.calculator.cycleContaining(
      salaryDay: _salaryDay,
      income: _store.activeProfile.salaryAmount,
      date: current.start.subtract(const Duration(days: 1)),
    );
    final upcoming = _store.calculator.upcoming(
      salaryDay: _salaryDay,
      income: _store.activeProfile.salaryAmount,
      from: current.end,
      count: 1,
    );
    return [previous, current, ...upcoming];
  }

  SalaryCycle _selected(List<SalaryCycle> timeline, String? cycleId) {
    if (cycleId == null) return timeline[1];
    for (final cycle in timeline) {
      if (cycle.id == cycleId) return cycle;
    }
    return _cycleById(cycleId);
  }

  SalaryCycle _cycleById(String cycleId) {
    final parts = cycleId.split('-');
    if (parts.length != 3) {
      throw const ValidationException(
          'That salary cycle is not in this household.');
    }
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) {
      throw const ValidationException(
          'That salary cycle is not in this household.');
    }
    final cycle = _store.calculator.cycleContaining(
      salaryDay: _salaryDay,
      income: _store.activeProfile.salaryAmount,
      date: DateTime(year, month, day),
    );
    if (cycle.id != cycleId) {
      throw const ValidationException('That salary cycle is not in this household.');
    }
    return cycle;
  }

  int get _salaryDay {
    final day = _store.activeProfile.salaryDay;
    if (day < 1 || day > 31) return 1;
    return day;
  }

  ({
    String? recurringId,
    String? requestId,
    String? allocationId,
    String? scheduledId,
  }) _checkedLinks({
    required String cycleId,
    required String? recurringId,
    required String? requestId,
    required String? allocationId,
    required String? scheduledId,
    String? exceptExpenseId,
  }) {
    final recurring = _blank(recurringId);
    final request = _blank(requestId);
    final allocation = _blank(allocationId);
    final scheduled = _blank(scheduledId);
    final chosen = [recurring, allocation, scheduled].whereType<String>();
    if (chosen.length > 1) {
      throw const ValidationException(
        'Link this expense to only one commitment.',
      );
    }
    if (recurring != null) {
      final match = _book.cycleExpenses.any(
        (item) => item.id == recurring && item.cycleId == cycleId,
      );
      if (!match) {
        throw const ValidationException(
          'That recurring expense is not in this salary cycle.',
        );
      }
    }
    if (allocation != null) {
      final match = _book.allocations.any(
        (item) => item.id == allocation && item.cycleId == cycleId,
      );
      if (!match) {
        throw const ValidationException(
          'That allocation is not in this salary cycle.',
        );
      }
      _assertUnused(
        id: allocation,
        exceptExpenseId: exceptExpenseId,
        read: (item) => item.linkedAllocationId,
      );
    }
    if (scheduled != null) {
      ScheduledPurchase? plan;
      for (final item in _book.scheduled) {
        if (item.id == scheduled) plan = item;
      }
      final cycle = _cycleById(cycleId);
      if (plan == null || !cycle.contains(plan.plannedDate)) {
        throw const ValidationException(
          'That installment is not in this salary cycle.',
        );
      }
      _assertUnused(
        id: scheduled,
        exceptExpenseId: exceptExpenseId,
        read: (item) => item.linkedScheduledPurchaseId,
      );
    }
    return (
      recurringId: recurring,
      requestId: request,
      allocationId: allocation,
      scheduledId: scheduled,
    );
  }

  Set<String> _taken({
    required String? exceptExpenseId,
    required String? Function(ActualExpense item) read,
  }) {
    final ids = <String>{};
    for (final expense in _book.actualExpenses) {
      if (expense.id == exceptExpenseId) continue;
      final id = read(expense);
      if (id != null) ids.add(id);
    }
    return ids;
  }

  void _assertUnused({
    required String id,
    required String? exceptExpenseId,
    required String? Function(ActualExpense item) read,
  }) {
    if (_taken(exceptExpenseId: exceptExpenseId, read: read).contains(id)) {
      throw const ValidationException(
        'That commitment is already linked to an expense.',
      );
    }
  }

  ExpenseSettlement _settlement(ActualExpense expense) {
    int? reserved;
    if (expense.linkedAllocationId != null) {
      for (final hold in _book.allocations) {
        if (hold.id == expense.linkedAllocationId) {
          reserved = hold.estimatedAmount.round();
        }
      }
    } else if (expense.linkedScheduledPurchaseId != null) {
      for (final item in _book.scheduled) {
        if (item.id == expense.linkedScheduledPurchaseId) {
          reserved = item.estimatedAmount.round();
        }
      }
    }
    if (reserved == null) {
      return const ExpenseSettlement(released: 0, excess: 0);
    }
    final gap = expense.amount - reserved;
    return ExpenseSettlement(
      reserved: reserved,
      released: gap < 0 ? -gap : 0,
      excess: gap > 0 ? gap : 0,
    );
  }

  void _currency(String currencyCode) {
    if (currencyCode.trim().toUpperCase() !=
        _store.activeProfile.currencyCode.toUpperCase()) {
      throw const ValidationException('Use this household\'s currency.');
    }
  }

  void _amount(int amount) {
    if (amount <= 0) {
      throw const ValidationException('Enter an amount greater than zero.');
    }
  }

  String _title(String title) {
    final cleaned = title.trim();
    if (cleaned.isEmpty) {
      throw const ValidationException('Enter an expense title.');
    }
    return cleaned;
  }

  String? _note(String? value) {
    final cleaned = value?.trim();
    if (cleaned == null || cleaned.isEmpty) return null;
    return cleaned;
  }

  String? _blank(String? value) {
    final cleaned = value?.trim();
    if (cleaned == null || cleaned.isEmpty) return null;
    return cleaned;
  }
}
