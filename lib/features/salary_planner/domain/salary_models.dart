import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';

class SalaryCycle {
  const SalaryCycle({
    required this.id,
    required this.start,
    required this.end,
    required this.income,
  });

  final String id;
  final DateTime start;
  final DateTime end;
  final double income;

  int get lengthDays => end.difference(start).inDays;

  bool contains(DateTime date) {
    final day = dateOnly(date);
    return !day.isBefore(start) && day.isBefore(end);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
        'income': income,
      };

  factory SalaryCycle.fromJson(Map<String, dynamic> json) {
    return SalaryCycle(
      id: json['id'] as String,
      start: DateTime.parse(json['start'] as String),
      end: DateTime.parse(json['end'] as String),
      income: (json['income'] as num).toDouble(),
    );
  }
}

/// A copy of one recurring template taken when a salary cycle opens.
/// Later template edits do not change this copy.
class CycleRecurringSnapshot {
  const CycleRecurringSnapshot({
    required this.cycleId,
    required this.templateId,
    required this.name,
    required this.amount,
    required this.category,
  });

  final String cycleId;
  final String templateId;
  final String name;
  final double amount;
  final ExpenseCategory category;

  RecurringExpenseTemplate toTemplate() {
    return RecurringExpenseTemplate(
      id: templateId,
      name: name,
      defaultAmount: amount,
      category: category,
    );
  }
}

/// One earner's expected and received salary inside a single household cycle.
class EarnerCycleIncome {
  const EarnerCycleIncome({
    required this.memberId,
    required this.name,
    required this.currencyCode,
    required this.expectedAmount,
    required this.receivedAmount,
    required this.active,
    required this.configured,
    this.salaryDay,
  });

  final String memberId;
  final String name;
  final String currencyCode;
  final int expectedAmount;
  final int receivedAmount;
  final bool active;
  final bool configured;
  final int? salaryDay;

  Map<String, dynamic> toJson() => {
        'memberId': memberId,
        'name': name,
        'currencyCode': currencyCode,
        'expectedAmount': expectedAmount,
        'receivedAmount': receivedAmount,
        'active': active,
        'configured': configured,
        'salaryDay': salaryDay,
      };

  factory EarnerCycleIncome.fromJson(Map<String, dynamic> json) {
    return EarnerCycleIncome(
      memberId: json['memberId'] as String,
      name: json['name'] as String? ?? '',
      currencyCode: json['currencyCode'] as String? ?? 'PKR',
      expectedAmount: (json['expectedAmount'] as num?)?.round() ?? 0,
      receivedAmount: (json['receivedAmount'] as num?)?.round() ?? 0,
      active: json['active'] as bool? ?? true,
      configured: json['configured'] as bool? ?? false,
      salaryDay: (json['salaryDay'] as num?)?.round(),
    );
  }
}

enum RecurrenceFrequency { monthly, weekly, biweekly, daily }

String recurrenceFrequencyLabel(RecurrenceFrequency frequency) {
  switch (frequency) {
    case RecurrenceFrequency.daily:
      return 'Daily';
    case RecurrenceFrequency.weekly:
      return 'Weekly';
    case RecurrenceFrequency.biweekly:
      return 'Every 2 weeks';
    case RecurrenceFrequency.monthly:
      return 'Monthly';
  }
}

/// A planning estimate. Weekly and daily amounts are not added to monthly ones.
double estimatedMonthlyAmount(num amount, RecurrenceFrequency frequency) {
  final value = amount.toDouble();
  switch (frequency) {
    case RecurrenceFrequency.daily:
      return value * 365 / 12;
    case RecurrenceFrequency.weekly:
      return value * 52 / 12;
    case RecurrenceFrequency.biweekly:
      return value * 26 / 12;
    case RecurrenceFrequency.monthly:
      return value;
  }
}

double estimatedMonthlyTotal(Iterable<RecurringExpenseTemplate> templates) {
  var total = 0.0;
  for (final template in templates) {
    if (!template.active || template.archived) continue;
    total += estimatedMonthlyAmount(template.defaultAmount, template.frequency);
  }
  return total;
}

class RecurringExpenseTemplate {
  const RecurringExpenseTemplate({
    required this.id,
    required this.name,
    required this.defaultAmount,
    required this.category,
    this.frequency = RecurrenceFrequency.monthly,
    this.dueDay,
    this.anchorDate,
    this.active = true,
    this.effectiveFrom,
    this.effectiveUntil,
    this.preferredEarnerId,
    this.note = '',
    this.archived = false,
  });

  final String id;
  final String name;
  final double defaultAmount;
  final ExpenseCategory category;
  final RecurrenceFrequency frequency;
  final int? dueDay;

  /// First due date for daily, weekly, and biweekly templates.
  final DateTime? anchorDate;
  final bool active;
  final DateTime? effectiveFrom;
  final DateTime? effectiveUntil;
  final String? preferredEarnerId;
  final String note;

  /// Archived templates stay in the books but are left out of totals and
  /// future occurrence generation. Existing occurrences are not removed.
  final bool archived;

  bool get isPaused => !active && !archived;

  RecurringExpenseTemplate copyWith({
    String? name,
    double? defaultAmount,
    ExpenseCategory? category,
    RecurrenceFrequency? frequency,
    int? dueDay,
    DateTime? anchorDate,
    bool? active,
    DateTime? effectiveFrom,
    DateTime? effectiveUntil,
    String? preferredEarnerId,
    String? note,
    bool? archived,
    bool clearDueDay = false,
    bool clearAnchor = false,
    bool clearUntil = false,
  }) {
    return RecurringExpenseTemplate(
      id: id,
      name: name ?? this.name,
      defaultAmount: defaultAmount ?? this.defaultAmount,
      category: category ?? this.category,
      frequency: frequency ?? this.frequency,
      dueDay: clearDueDay ? null : dueDay ?? this.dueDay,
      anchorDate: clearAnchor ? null : anchorDate ?? this.anchorDate,
      active: active ?? this.active,
      effectiveFrom: effectiveFrom ?? this.effectiveFrom,
      effectiveUntil: clearUntil ? null : effectiveUntil ?? this.effectiveUntil,
      preferredEarnerId: preferredEarnerId ?? this.preferredEarnerId,
      note: note ?? this.note,
      archived: archived ?? this.archived,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'defaultAmount': defaultAmount,
        'category': category.toJson(),
      };

  factory RecurringExpenseTemplate.fromJson(Map<String, dynamic> json) {
    return RecurringExpenseTemplate(
      id: json['id'] as String,
      name: json['name'] as String,
      defaultAmount: (json['defaultAmount'] as num).toDouble(),
      category: ExpenseCategory.fromJson(json['category']),
    );
  }
}

/// One observed configuration of a recurring template.
///
/// [effectiveFrom] is inclusive and [effectiveUntil] is exclusive. A revision
/// never claims to describe a date before it was recorded.
class RecurringTemplateRevision {
  const RecurringTemplateRevision({
    required this.id,
    required this.householdId,
    required this.templateId,
    required this.effectiveFrom,
    required this.name,
    required this.amount,
    required this.category,
    required this.frequency,
    this.effectiveUntil,
    this.dueDay,
    this.anchorDate,
    this.windowStart,
    this.windowEnd,
    this.note = '',
    this.preferredEarnerId,
  });

  final String id;
  final String householdId;
  final String templateId;
  final DateTime effectiveFrom;
  final DateTime? effectiveUntil;
  final String name;
  final double amount;
  final ExpenseCategory category;
  final RecurrenceFrequency frequency;
  final int? dueDay;
  final DateTime? anchorDate;
  final DateTime? windowStart;
  final DateTime? windowEnd;
  final String note;
  final String? preferredEarnerId;

  bool covers(DateTime due) {
    final day = dateOnly(due);
    if (day.isBefore(dateOnly(effectiveFrom))) return false;
    if (effectiveUntil != null && !day.isBefore(dateOnly(effectiveUntil!))) {
      return false;
    }
    if (windowStart != null && day.isBefore(dateOnly(windowStart!))) {
      return false;
    }
    if (windowEnd != null && !day.isBefore(dateOnly(windowEnd!))) return false;
    return true;
  }

  RecurringTemplateRevision copyWith({DateTime? effectiveUntil}) {
    return RecurringTemplateRevision(
      id: id,
      householdId: householdId,
      templateId: templateId,
      effectiveFrom: effectiveFrom,
      effectiveUntil: effectiveUntil ?? this.effectiveUntil,
      name: name,
      amount: amount,
      category: category,
      frequency: frequency,
      dueDay: dueDay,
      anchorDate: anchorDate,
      windowStart: windowStart,
      windowEnd: windowEnd,
      note: note,
      preferredEarnerId: preferredEarnerId,
    );
  }
}

class CycleExpense {
  const CycleExpense({
    required this.id,
    required this.cycleId,
    required this.templateId,
    required this.name,
    required this.amount,
    required this.category,
    required this.isRecurringInstance,
  });

  final String id;
  final String cycleId;
  final String? templateId;
  final String name;
  final double amount;
  final ExpenseCategory category;
  final bool isRecurringInstance;

  CycleExpense copyWith({double? amount}) {
    return CycleExpense(
      id: id,
      cycleId: cycleId,
      templateId: templateId,
      name: name,
      amount: amount ?? this.amount,
      category: category,
      isRecurringInstance: isRecurringInstance,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'cycleId': cycleId,
        'templateId': templateId,
        'name': name,
        'amount': amount,
        'category': category.toJson(),
        'isRecurringInstance': isRecurringInstance,
      };

  factory CycleExpense.fromJson(Map<String, dynamic> json) {
    return CycleExpense(
      id: json['id'] as String,
      cycleId: json['cycleId'] as String,
      templateId: json['templateId'] as String?,
      name: json['name'] as String,
      amount: (json['amount'] as num).toDouble(),
      category: ExpenseCategory.fromJson(json['category']),
      isRecurringInstance: json['isRecurringInstance'] as bool? ?? false,
    );
  }
}

class SalaryPlan {
  const SalaryPlan({
    required this.cycle,
    required this.expenses,
    required this.templates,
    required this.today,
    this.confirmedIncome,
  });

  final SalaryCycle cycle;
  final List<CycleExpense> expenses;
  final List<RecurringExpenseTemplate> templates;
  final DateTime today;

  /// Confirmed salary for this cycle. A missing value keeps older payloads working.
  final double? confirmedIncome;

  double get receivedIncome => confirmedIncome ?? cycle.income;

  int get daysElapsed {
    final elapsed = dateOnly(today).difference(cycle.start).inDays;
    if (elapsed < 0) return 0;
    if (elapsed > cycle.lengthDays) return cycle.lengthDays;
    return elapsed;
  }

  int get daysRemaining {
    final remaining = cycle.lengthDays - daysElapsed;
    return remaining < 0 ? 0 : remaining;
  }

  double get committed {
    var total = 0.0;
    for (final expense in expenses) {
      total += expense.amount;
    }
    return total;
  }

  double get remaining => receivedIncome - committed;

  bool get isOverBudget => remaining < 0;

  factory SalaryPlan.fromJson(Map<String, dynamic> json) {
    return SalaryPlan(
      cycle: SalaryCycle.fromJson(json['cycle'] as Map<String, dynamic>),
      expenses: decodeList(json['expenses'], CycleExpense.fromJson),
      templates:
          decodeList(json['templates'], RecurringExpenseTemplate.fromJson),
      today: DateTime.parse(json['today'] as String),
      confirmedIncome: (json['confirmedIncome'] as num?)?.toDouble(),
    );
  }
}

class ExpenseEditResult {
  const ExpenseEditResult({required this.expense, this.template});

  final CycleExpense expense;
  final RecurringExpenseTemplate? template;
}

class SalaryCycleCalculator {
  const SalaryCycleCalculator();

  SalaryCycle cycleContaining({
    required int salaryDay,
    required double income,
    required DateTime date,
  }) {
    if (salaryDay < 1 || salaryDay > 31) {
      throw ArgumentError.value(
          salaryDay, 'salaryDay', 'Use a day from 1 to 31.');
    }
    final day = dateOnly(date);
    var start = _onOrClamped(day.year, day.month, salaryDay);
    if (day.isBefore(start)) {
      final previous = DateTime(day.year, day.month - 1);
      start = _onOrClamped(previous.year, previous.month, salaryDay);
    }
    final monthAfterStart = DateTime(start.year, start.month + 1);
    final end =
        _onOrClamped(monthAfterStart.year, monthAfterStart.month, salaryDay);
    final id =
        '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}';
    return SalaryCycle(id: id, start: start, end: end, income: income);
  }

  List<SalaryCycle> upcoming({
    required int salaryDay,
    required double income,
    required DateTime from,
    int count = 4,
  }) {
    final cycles = <SalaryCycle>[];
    var cursor = from;
    for (var index = 0; index < count; index++) {
      final cycle = cycleContaining(
        salaryDay: salaryDay,
        income: income,
        date: cursor,
      );
      cycles.add(cycle);
      cursor = cycle.end;
    }
    return cycles;
  }

  DateTime _onOrClamped(int year, int month, int salaryDay) {
    final lastDay = DateTime(year, month + 1, 0).day;
    final day = salaryDay > lastDay ? lastDay : salaryDay;
    return DateTime(year, month, day);
  }
}

class SalaryPlannerService {
  const SalaryPlannerService();

  List<CycleExpense> materialize({
    required SalaryCycle cycle,
    required List<RecurringExpenseTemplate> templates,
    required List<CycleExpense> existing,
  }) {
    final current =
        existing.where((expense) => expense.cycleId == cycle.id).toList();
    final already = current
        .map((expense) => expense.templateId)
        .whereType<String>()
        .toSet();
    final generated = <CycleExpense>[];
    for (final template in templates) {
      if (already.contains(template.id)) continue;
      generated.add(
        CycleExpense(
          id: '${cycle.id}:${template.id}',
          cycleId: cycle.id,
          templateId: template.id,
          name: template.name,
          amount: template.defaultAmount,
          category: template.category,
          isRecurringInstance: true,
        ),
      );
    }
    return [...current, ...generated];
  }

  /// Changes this cycle only, unless [updateFutureAmount] updates the template.
  /// Already materialized cycles are left untouched.
  ExpenseEditResult editAmount({
    required CycleExpense expense,
    required RecurringExpenseTemplate? template,
    required double newAmount,
    required bool updateFutureAmount,
  }) {
    if (newAmount <= 0) {
      throw const ValidationException('Enter an amount greater than zero.');
    }
    final updated = expense.copyWith(amount: newAmount);
    final canUpdateTemplate =
        updateFutureAmount && template != null && expense.templateId != null;
    if (!canUpdateTemplate) {
      return ExpenseEditResult(expense: updated);
    }
    return ExpenseEditResult(
      expense: updated,
      template: template.copyWith(defaultAmount: newAmount),
    );
  }
}
