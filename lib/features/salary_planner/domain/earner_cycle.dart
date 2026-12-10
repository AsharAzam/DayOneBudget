import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';

enum SalaryFrequency { monthly, weekly, biweekly }

String salaryFrequencyLabel(SalaryFrequency frequency) {
  switch (frequency) {
    case SalaryFrequency.weekly:
      return 'Weekly';
    case SalaryFrequency.biweekly:
      return 'Every 2 weeks';
    case SalaryFrequency.monthly:
      return 'Monthly';
  }
}

enum EarnerCycleStatus { open, closed, upcoming, unrecorded }

enum OtherIncomeKind {
  freelance,
  rental,
  business,
  bonus,
  commission,
  gift,
  other,
}

enum OtherIncomeStatus { expected, received }

/// Whole rupees. Financial totals in this ledger add integers, not doubles.
int rupees(int amount) {
  if (amount <= 0) {
    throw const ValidationException('Enter an amount greater than zero.');
  }
  return amount;
}

class SalaryRevision {
  const SalaryRevision({
    required this.id,
    required this.householdId,
    required this.memberId,
    required this.amount,
    required this.salaryDay,
    required this.currencyCode,
    required this.frequency,
    required this.effectiveFrom,
    required this.createdAt,
    this.anchorDate,
  });

  final String id;
  final String householdId;
  final String memberId;
  final int amount;
  final int salaryDay;
  final String currencyCode;
  final SalaryFrequency frequency;
  final DateTime effectiveFrom;
  final DateTime createdAt;

  /// Start date used for weekly and biweekly cycles. Monthly cycles use [salaryDay].
  final DateTime? anchorDate;
}

class EarnerSalaryCycle {
  const EarnerSalaryCycle({
    required this.id,
    required this.householdId,
    required this.earnerId,
    required this.start,
    required this.end,
    required this.currencyCode,
    required this.salaryDay,
    required this.frequency,
    required this.status,
    this.expectedSalary,
    this.openedAt,
    this.frozenAt,
  });

  final String id;
  final String householdId;
  final String earnerId;
  final DateTime start;
  final DateTime end;
  final int? expectedSalary;
  final String currencyCode;
  final int salaryDay;
  final SalaryFrequency frequency;
  final EarnerCycleStatus status;
  final DateTime? openedAt;
  final DateTime? frozenAt;

  bool contains(DateTime date) {
    final day = dateOnly(date);
    return !day.isBefore(start) && day.isBefore(end);
  }

  int pending(int received) {
    final expected = expectedSalary;
    if (expected == null) return 0;
    final gap = expected - received;
    return gap < 0 ? 0 : gap;
  }
}

class EarnerCycleStatement {
  const EarnerCycleStatement({
    required this.cycle,
    required this.received,
    required this.payments,
  });

  final EarnerSalaryCycle cycle;
  final int received;
  final List<Object> payments;

  int get pending => cycle.pending(received);

  bool get aboveExpected =>
      cycle.expectedSalary != null && received > cycle.expectedSalary!;
}

class OtherIncome {
  const OtherIncome({
    required this.id,
    required this.householdId,
    required this.kind,
    required this.amount,
    required this.currencyCode,
    required this.status,
    required this.createdByMemberId,
    required this.createdAt,
    this.receivedDate,
    this.expectedDate,
    this.title,
    this.description,
    this.paymentMethod,
  });

  final String id;
  final String householdId;
  final OtherIncomeKind kind;
  final int amount;
  final String currencyCode;

  /// Actual date the money arrived. Null while the income is only expected.
  final DateTime? receivedDate;

  /// Date the household expects this income. It does not confirm cash flow.
  final DateTime? expectedDate;
  final OtherIncomeStatus status;
  final String? title;
  final String? description;
  final String? paymentMethod;
  final String createdByMemberId;
  final DateTime createdAt;

  OtherIncome copyWith({
    OtherIncomeKind? kind,
    int? amount,
    DateTime? receivedDate,
    DateTime? expectedDate,
    OtherIncomeStatus? status,
    String? title,
    String? description,
    String? paymentMethod,
  }) {
    return OtherIncome(
      id: id,
      householdId: householdId,
      kind: kind ?? this.kind,
      amount: amount ?? this.amount,
      currencyCode: currencyCode,
      receivedDate: receivedDate ?? this.receivedDate,
      expectedDate: expectedDate ?? this.expectedDate,
      status: status ?? this.status,
      title: title ?? this.title,
      description: description ?? this.description,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      createdByMemberId: createdByMemberId,
      createdAt: createdAt,
    );
  }
}

enum RecurringOccurrenceStatus { scheduled, cancelled }

class RecurringOccurrence {
  const RecurringOccurrence({
    required this.id,
    required this.householdId,
    required this.templateId,
    required this.name,
    required this.amount,
    required this.categoryName,
    required this.dueDate,
    this.paidExpenseId,
    this.preferredEarnerId,
    this.status = RecurringOccurrenceStatus.scheduled,
    this.needsReview = false,
    this.reviewFrom,
    this.reviewUntil,
  });

  final String id;
  final String householdId;
  final String templateId;
  final String name;
  final int amount;
  final String categoryName;
  final DateTime dueDate;
  final String? paidExpenseId;
  final String? preferredEarnerId;
  final RecurringOccurrenceStatus status;

  /// The amount and schedule were not on record for this date.
  final bool needsReview;

  /// Inclusive start of an unknown-history span. Null on a normal due date.
  final DateTime? reviewFrom;

  /// Exclusive end of an unknown-history span.
  final DateTime? reviewUntil;

  bool get isPaid => paidExpenseId != null;

  bool get isCancelled => status == RecurringOccurrenceStatus.cancelled;

  /// Unpaid scheduled rows with a known amount are the only commitments.
  bool get countsAsCommitment => !isPaid && !isCancelled && !needsReview;

  RecurringOccurrence copyWith({
    String? name,
    int? amount,
    String? categoryName,
    DateTime? dueDate,
    String? paidExpenseId,
    String? preferredEarnerId,
    RecurringOccurrenceStatus? status,
    bool? needsReview,
    DateTime? reviewFrom,
    DateTime? reviewUntil,
  }) {
    return RecurringOccurrence(
      id: id,
      householdId: householdId,
      templateId: templateId,
      name: name ?? this.name,
      amount: amount ?? this.amount,
      categoryName: categoryName ?? this.categoryName,
      dueDate: dueDate ?? this.dueDate,
      paidExpenseId: paidExpenseId ?? this.paidExpenseId,
      preferredEarnerId: preferredEarnerId ?? this.preferredEarnerId,
      status: status ?? this.status,
      needsReview: needsReview ?? this.needsReview,
      reviewFrom: reviewFrom ?? this.reviewFrom,
      reviewUntil: reviewUntil ?? this.reviewUntil,
    );
  }
}

class SavingsContribution {
  const SavingsContribution({
    required this.id,
    required this.householdId,
    required this.amount,
    required this.date,
    this.cycleId,
    this.currencyCode,
  });

  final String id;
  final String householdId;
  final int amount;
  final DateTime date;
  final String? cycleId;

  /// Null on rows saved before currency was recorded. Those amounts were
  /// household currency. A set code is kept as written and is not converted.
  final String? currencyCode;
}

class FinancialAuditEntry {
  const FinancialAuditEntry({
    required this.id,
    required this.householdId,
    required this.actorId,
    required this.action,
    required this.at,
    this.detail,
  });

  final String id;
  final String householdId;
  final String actorId;
  final String action;
  final DateTime at;
  final String? detail;
}

/// Inflows and outflows for a household date range.
/// This is not a sum of earner-cycle flexible balances.
class HouseholdCashFlow {
  const HouseholdCashFlow({
    required this.from,
    required this.to,
    required this.openingBalance,
    required this.salaryIn,
    required this.otherIncomeIn,
    required this.actualOut,
    required this.savingsOut,
    required this.unpaidCommitments,
    required this.outstandingReservations,
    required this.currencyCode,
  });

  final DateTime from;
  final DateTime to;

  /// Null until someone records an opening balance. Zero is a real balance.
  final int? openingBalance;
  final int salaryIn;
  final int otherIncomeIn;
  final int actualOut;
  final int savingsOut;
  final int unpaidCommitments;
  final int outstandingReservations;
  final String currencyCode;

  bool get openingConfigured => openingBalance != null;

  int get confirmedIncome => salaryIn + otherIncomeIn;

  int? get closingBalance {
    final opening = openingBalance;
    if (opening == null) return null;
    return opening + confirmedIncome - actualOut - savingsOut;
  }

  int? get availableAfterReservations {
    final closing = closingBalance;
    if (closing == null) return null;
    return closing - outstandingReservations - unpaidCommitments;
  }
}

class EarnerCycleCalculator {
  const EarnerCycleCalculator();

  static const SalaryCycleCalculator legacy = SalaryCycleCalculator();

  String idFor(
    String householdId,
    String earnerId,
    DateTime start, {
    SalaryFrequency frequency = SalaryFrequency.monthly,
  }) {
    final day = dateOnly(start);
    final stamp =
        '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    if (frequency == SalaryFrequency.monthly) {
      return '$householdId:$earnerId:$stamp';
    }
    return '$householdId:$earnerId:${frequency.name}:$stamp';
  }

  /// First day of the fixed-length cycle that contains [date], aligned to [anchor].
  DateTime alignedStart(DateTime anchor, int length, DateTime date) {
    if (length <= 0) {
      throw ArgumentError.value(length, 'length', 'Use a positive cycle length.');
    }
    final origin = dateOnly(anchor);
    final day = dateOnly(date);
    var remainder = day.difference(origin).inDays % length;
    if (remainder < 0) remainder += length;
    return day.subtract(Duration(days: remainder));
  }

  EarnerSalaryCycle anchored({
    required String householdId,
    required String earnerId,
    required DateTime anchor,
    required int length,
    required DateTime date,
    required String currencyCode,
    required SalaryFrequency frequency,
    int salaryDay = 1,
    int? expectedSalary,
    EarnerCycleStatus status = EarnerCycleStatus.closed,
  }) {
    final start = alignedStart(anchor, length, date);
    return _fromBounds(
      householdId: householdId,
      earnerId: earnerId,
      start: start,
      end: start.add(Duration(days: length)),
      salaryDay: salaryDay,
      currencyCode: currencyCode,
      expectedSalary: expectedSalary,
      status: status,
      frequency: frequency,
    );
  }

  EarnerSalaryCycle monthly({
    required String householdId,
    required String earnerId,
    required int salaryDay,
    required DateTime date,
    required String currencyCode,
    int? expectedSalary,
    EarnerCycleStatus status = EarnerCycleStatus.closed,
    SalaryFrequency frequency = SalaryFrequency.monthly,
  }) {
    final bounds = legacy.cycleContaining(
      salaryDay: salaryDay,
      income: 0,
      date: date,
    );
    return _fromBounds(
      householdId: householdId,
      earnerId: earnerId,
      start: bounds.start,
      end: bounds.end,
      salaryDay: salaryDay,
      currencyCode: currencyCode,
      expectedSalary: expectedSalary,
      status: status,
      frequency: frequency,
    );
  }

  EarnerSalaryCycle between({
    required String householdId,
    required String earnerId,
    required DateTime start,
    required DateTime end,
    required int salaryDay,
    required String currencyCode,
    int? expectedSalary,
    EarnerCycleStatus status = EarnerCycleStatus.closed,
    SalaryFrequency frequency = SalaryFrequency.monthly,
  }) {
    return _fromBounds(
      householdId: householdId,
      earnerId: earnerId,
      start: dateOnly(start),
      end: dateOnly(end),
      salaryDay: salaryDay,
      currencyCode: currencyCode,
      expectedSalary: expectedSalary,
      status: status,
      frequency: frequency,
    );
  }

  DateTime nextBoundary(DateTime start, int salaryDay) {
    if (salaryDay < 1 || salaryDay > 31) {
      throw ArgumentError.value(salaryDay, 'salaryDay', 'Use a day from 1 to 31.');
    }
    final origin = dateOnly(start);
    var year = origin.year;
    var month = origin.month;
    for (var attempt = 0; attempt < 4; attempt++) {
      final last = DateTime(year, month + 1, 0).day;
      final day = salaryDay > last ? last : salaryDay;
      final candidate = DateTime(year, month, day);
      if (candidate.isAfter(origin)) return candidate;
      final next = DateTime(year, month + 1);
      year = next.year;
      month = next.month;
    }
    throw StateError('The salary day did not move forward.');
  }

  List<EarnerSalaryCycle> walk({
    required String householdId,
    required String earnerId,
    required int salaryDay,
    required DateTime from,
    required DateTime until,
    required String currencyCode,
  }) {
    final cycles = <EarnerSalaryCycle>[];
    var cursor = monthly(
      householdId: householdId,
      earnerId: earnerId,
      salaryDay: salaryDay,
      date: from,
      currencyCode: currencyCode,
    );
    var guard = 0;
    while (cursor.start.isBefore(until) && guard < 2400) {
      cycles.add(cursor);
      final nextStart = cursor.end;
      final nextEnd = nextBoundary(nextStart, salaryDay);
      cursor = between(
        householdId: householdId,
        earnerId: earnerId,
        start: nextStart,
        end: nextEnd,
        salaryDay: salaryDay,
        currencyCode: currencyCode,
      );
      guard++;
    }
    return cycles;
  }

  EarnerSalaryCycle _fromBounds({
    required String householdId,
    required String earnerId,
    required DateTime start,
    required DateTime end,
    required int salaryDay,
    required String currencyCode,
    required int? expectedSalary,
    required EarnerCycleStatus status,
    required SalaryFrequency frequency,
  }) {
    return EarnerSalaryCycle(
      id: idFor(householdId, earnerId, start, frequency: frequency),
      householdId: householdId,
      earnerId: earnerId,
      start: start,
      end: end,
      expectedSalary: expectedSalary,
      currencyCode: currencyCode,
      salaryDay: salaryDay,
      frequency: frequency,
      status: status,
    );
  }
}
