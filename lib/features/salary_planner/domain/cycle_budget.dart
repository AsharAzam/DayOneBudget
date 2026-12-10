import 'dart:math' as math;

import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/features/approvals/domain/approval_record.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/purchase_scheduler/domain/scheduled_purchase.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';

enum AllocationIdeaKind {
  urgentFirst,
  protectSavings,
  holdForNext;

  String toJson() => name;

  static AllocationIdeaKind fromJson(Object? json) => enumByName(values, json);
}

/// A display-only alternative. Applying it is a separate explicit action.
class AllocationIdea {
  const AllocationIdea({
    required this.kind,
    required this.suggestedSavings,
    required this.suggestedRequestTotal,
    required this.requestCount,
  });

  final AllocationIdeaKind kind;
  final double suggestedSavings;
  final double suggestedRequestTotal;
  final int requestCount;

  Map<String, dynamic> toJson() => {
        'kind': kind.toJson(),
        'suggestedSavings': suggestedSavings,
        'suggestedRequestTotal': suggestedRequestTotal,
        'requestCount': requestCount,
      };

  factory AllocationIdea.fromJson(Map<String, dynamic> json) {
    return AllocationIdea(
      kind: AllocationIdeaKind.fromJson(json['kind']),
      suggestedSavings: (json['suggestedSavings'] as num).toDouble(),
      suggestedRequestTotal: (json['suggestedRequestTotal'] as num).toDouble(),
      requestCount: json['requestCount'] as int,
    );
  }
}

class RequestBudgetLine {
  const RequestBudgetLine({
    required this.request,
    required this.amount,
    required this.allocated,
    required this.overdue,
    required this.carriedForward,
  });

  final PurchaseRequest request;
  final double amount;
  final bool allocated;
  final bool overdue;
  final bool carriedForward;

  Map<String, dynamic> toJson() => {
        'request': request.toJson(),
        'amount': amount,
        'allocated': allocated,
        'overdue': overdue,
        'carriedForward': carriedForward,
      };

  factory RequestBudgetLine.fromJson(Map<String, dynamic> json) {
    return RequestBudgetLine(
      request:
          PurchaseRequest.fromJson(json['request'] as Map<String, dynamic>),
      amount: (json['amount'] as num).toDouble(),
      allocated: json['allocated'] as bool? ?? false,
      overdue: json['overdue'] as bool? ?? false,
      carriedForward: json['carriedForward'] as bool? ?? false,
    );
  }
}

class CycleBudget {
  const CycleBudget({
    required this.cycle,
    required this.today,
    required this.isCurrent,
    required this.isPreview,
    required this.salaryReceived,
    required this.expectedSalary,
    required this.fixedExpenses,
    required this.approvedAllocated,
    required this.installments,
    required this.savings,
    this.actualSpent = 0,
    this.extraSpend = 0,
    required this.expenses,
    required this.approvedLines,
    required this.waitingLines,
    required this.ideas,
    required this.timeline,
    this.earners = const [],
  });

  final SalaryCycle cycle;
  final DateTime today;
  final bool isCurrent;
  final bool isPreview;
  final double salaryReceived;
  final double expectedSalary;
  final double fixedExpenses;
  final double approvedAllocated;
  final double installments;
  final double savings;

  /// Every recorded payment in this cycle, including amounts already reserved.
  final double actualSpent;

  /// Spending that is not already inside fixed costs or allocation holds.
  final double extraSpend;
  final List<CycleExpense> expenses;
  final List<RequestBudgetLine> approvedLines;
  final List<RequestBudgetLine> waitingLines;
  final List<AllocationIdea> ideas;
  final List<SalaryCycle> timeline;
  final List<EarnerCycleIncome> earners;

  double get salaryPending {
    final gap = expectedSalary - salaryReceived;
    return gap < 0 ? 0 : gap;
  }

  double get flexible =>
      salaryReceived -
      fixedExpenses -
      approvedAllocated -
      installments -
      savings -
      extraSpend;

  bool get isOverBudget => flexible < 0;

  int get daysRemaining {
    final elapsed = dateOnly(today).difference(cycle.start).inDays;
    final used = elapsed < 0 ? 0 : elapsed;
    final remaining = cycle.lengthDays - used;
    return remaining < 0 ? 0 : remaining;
  }

  Map<String, dynamic> toJson() => {
        'cycle': cycle.toJson(),
        'today': today.toIso8601String(),
        'isCurrent': isCurrent,
        'isPreview': isPreview,
        'salaryReceived': salaryReceived,
        'expectedSalary': expectedSalary,
        'fixedExpenses': fixedExpenses,
        'approvedAllocated': approvedAllocated,
        'installments': installments,
        'savings': savings,
        'actualSpent': actualSpent,
        'extraSpend': extraSpend,
        'expenses': expenses.map((item) => item.toJson()).toList(),
        'approvedLines': approvedLines.map((item) => item.toJson()).toList(),
        'waitingLines': waitingLines.map((item) => item.toJson()).toList(),
        'ideas': ideas.map((item) => item.toJson()).toList(),
        'timeline': timeline.map((item) => item.toJson()).toList(),
        'earners': earners.map((item) => item.toJson()).toList(),
      };

  factory CycleBudget.fromJson(Map<String, dynamic> json) {
    return CycleBudget(
      cycle: SalaryCycle.fromJson(json['cycle'] as Map<String, dynamic>),
      today: DateTime.parse(json['today'] as String),
      isCurrent: json['isCurrent'] as bool? ?? false,
      isPreview: json['isPreview'] as bool? ?? false,
      salaryReceived: (json['salaryReceived'] as num).toDouble(),
      expectedSalary: (json['expectedSalary'] as num?)?.toDouble() ??
          (json['salaryReceived'] as num).toDouble(),
      fixedExpenses: (json['fixedExpenses'] as num).toDouble(),
      approvedAllocated: (json['approvedAllocated'] as num).toDouble(),
      installments: (json['installments'] as num).toDouble(),
      savings: (json['savings'] as num).toDouble(),
      actualSpent: (json['actualSpent'] as num?)?.toDouble() ?? 0,
      extraSpend: (json['extraSpend'] as num?)?.toDouble() ?? 0,
      expenses: decodeList(json['expenses'], CycleExpense.fromJson),
      approvedLines:
          decodeList(json['approvedLines'], RequestBudgetLine.fromJson),
      waitingLines:
          decodeList(json['waitingLines'], RequestBudgetLine.fromJson),
      ideas: decodeList(json['ideas'], AllocationIdea.fromJson),
      timeline: decodeList(json['timeline'], SalaryCycle.fromJson),
      earners: decodeList(json['earners'], EarnerCycleIncome.fromJson),
    );
  }
}

class CycleBudgetCalculator {
  const CycleBudgetCalculator();

  CycleBudget build({
    required SalaryCycle cycle,
    required DateTime today,
    required bool isCurrent,
    required bool isPreview,
    required List<CycleExpense> expenses,
    required List<PurchaseRequest> requests,
    required List<AllocationHold> allocations,
    required List<CarryForwardItem> carryForward,
    required List<ScheduledPurchase> scheduled,
    required double savings,
    required List<SalaryCycle> timeline,
    double? confirmedIncome,
    List<ActualExpense> actualExpenses = const [],
    List<EarnerCycleIncome> earners = const [],
  }) {
    final day = dateOnly(today);
    final cycleExpenses =
        expenses.where((expense) => expense.cycleId == cycle.id).toList();
    var fixed = 0.0;
    for (final expense in cycleExpenses) {
      fixed += expense.amount;
    }
    final carried = carryForward.map((item) => item.requestId).toSet();
    final holds = <String, AllocationHold>{};
    for (final hold in allocations) {
      holds[hold.requestId] = hold;
    }
    final requestsById = {for (final request in requests) request.id: request};

    var allocatedTotal = 0.0;
    for (final hold in allocations) {
      if (hold.cycleId != cycle.id) continue;
      final request = requestsById[hold.requestId];
      if (request == null || request.status != RequestStatus.approved) {
        continue;
      }
      allocatedTotal += hold.estimatedAmount;
    }

    var installmentTotal = 0.0;
    for (final item in scheduled) {
      if (cycle.contains(item.plannedDate)) {
        installmentTotal += item.estimatedAmount;
      }
    }

    final approved = <RequestBudgetLine>[];
    final waiting = <RequestBudgetLine>[];
    for (final request in requests) {
      final hold = holds[request.id];
      final line = RequestBudgetLine(
        request: request,
        amount: hold != null && hold.cycleId == cycle.id
            ? hold.estimatedAmount
            : request.estimatedPrice,
        allocated: hold != null && hold.cycleId == cycle.id,
        overdue: dateOnly(request.neededBy).isBefore(day),
        carriedForward: carried.contains(request.id),
      );
      if (request.status == RequestStatus.approved) {
        if (hold != null && hold.cycleId != cycle.id) continue;
        approved.add(line);
      } else if (request.status == RequestStatus.pending ||
          request.status == RequestStatus.deferred) {
        waiting.add(line);
      }
    }
    approved.sort(_compareLines);
    waiting.sort(_compareLines);

    final effect = ActualSpendEffect.forCycle(
      cycleId: cycle.id,
      expenses: actualExpenses,
      allocations: allocations,
      scheduled: [
        for (final item in scheduled)
          if (cycle.contains(item.plannedDate)) item,
      ],
    );
    final budget = CycleBudget(
      cycle: cycle,
      today: day,
      isCurrent: isCurrent,
      isPreview: isPreview,
      salaryReceived: confirmedIncome ?? cycle.income,
      expectedSalary: cycle.income,
      fixedExpenses: fixed,
      approvedAllocated: allocatedTotal,
      installments: installmentTotal,
      savings: savings,
      actualSpent: effect.actualSpent.toDouble(),
      extraSpend: effect.extraSpend.toDouble(),
      expenses: cycleExpenses,
      approvedLines: approved,
      waitingLines: waiting,
      ideas: const [],
      timeline: timeline,
      earners: earners,
    );
    return CycleBudget(
      cycle: budget.cycle,
      today: budget.today,
      isCurrent: budget.isCurrent,
      isPreview: budget.isPreview,
      salaryReceived: budget.salaryReceived,
      expectedSalary: budget.expectedSalary,
      fixedExpenses: budget.fixedExpenses,
      approvedAllocated: budget.approvedAllocated,
      installments: budget.installments,
      savings: budget.savings,
      actualSpent: budget.actualSpent,
      extraSpend: budget.extraSpend,
      expenses: budget.expenses,
      approvedLines: budget.approvedLines,
      waitingLines: budget.waitingLines,
      ideas: _ideas(budget),
      timeline: budget.timeline,
      earners: budget.earners,
    );
  }

  List<AllocationIdea> _ideas(CycleBudget budget) {
    final unallocated =
        budget.approvedLines.where((line) => !line.allocated).toList();
    final room = math.max(0.0, budget.flexible);
    final urgentOrHigh = unallocated
        .where((line) =>
            line.request.priority == RequestPriority.urgent ||
            line.request.priority == RequestPriority.high)
        .toList();
    final urgentOnly = unallocated
        .where((line) => line.request.priority == RequestPriority.urgent)
        .toList();
    final urgentFit = _fit(urgentOrHigh, room);
    final targetSavings = math.max(budget.savings, budget.salaryReceived * 0.10);
    final savingsRoom =
        math.max(0.0, budget.flexible - (targetSavings - budget.savings));
    final savingsFit = _fit(urgentOnly, savingsRoom);
    return [
      AllocationIdea(
        kind: AllocationIdeaKind.urgentFirst,
        suggestedSavings: budget.savings,
        suggestedRequestTotal: urgentFit.$1,
        requestCount: urgentFit.$2,
      ),
      AllocationIdea(
        kind: AllocationIdeaKind.protectSavings,
        suggestedSavings: targetSavings,
        suggestedRequestTotal: savingsFit.$1,
        requestCount: savingsFit.$2,
      ),
      AllocationIdea(
        kind: AllocationIdeaKind.holdForNext,
        suggestedSavings: budget.savings,
        suggestedRequestTotal: 0,
        requestCount: unallocated.length,
      ),
    ];
  }

  (double, int) _fit(List<RequestBudgetLine> lines, double room) {
    var used = 0.0;
    var count = 0;
    for (final line in lines) {
      if (line.amount <= room - used) {
        used += line.amount;
        count += 1;
      }
    }
    return (used, count);
  }

  int _compareLines(RequestBudgetLine a, RequestBudgetLine b) {
    final priority =
        _priorityRank(a.request.priority) - _priorityRank(b.request.priority);
    if (priority != 0) return priority;
    final highlight = _highlightRank(a) - _highlightRank(b);
    if (highlight != 0) return highlight;
    return a.request.productName.compareTo(b.request.productName);
  }

  int _priorityRank(RequestPriority priority) => switch (priority) {
        RequestPriority.urgent => 0,
        RequestPriority.high => 1,
        RequestPriority.normal => 2,
        RequestPriority.low => 3,
      };

  int _highlightRank(RequestBudgetLine line) {
    if (line.overdue) return 0;
    if (line.carriedForward) return 1;
    return 2;
  }
}
