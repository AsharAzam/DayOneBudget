import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/salary_planner/domain/cycle_budget.dart';

enum ReportRange { current, previous, last3, last6, last12, allHistory, custom }

class EarnerContribution {
  const EarnerContribution({
    required this.memberId,
    required this.name,
    required this.received,
  });

  final String memberId;
  final String name;
  final int received;
}

/// Figures taken from each cycle's [CycleBudget]. Nothing here is recalculated
/// with a second balance formula.
class HouseholdReport {
  const HouseholdReport({
    required this.range,
    required this.cycles,
    required this.categoryTotals,
    required this.earners,
  });

  final ReportRange range;
  final List<CycleBudget> cycles;
  final Map<ExpenseCategory, int> categoryTotals;
  final List<EarnerContribution> earners;

  double get expectedIncome =>
      cycles.fold(0, (sum, cycle) => sum + cycle.expectedSalary);

  double get receivedIncome =>
      cycles.fold(0, (sum, cycle) => sum + cycle.salaryReceived);

  double get fixedCommitments =>
      cycles.fold(0, (sum, cycle) => sum + cycle.fixedExpenses);

  double get actualSpending =>
      cycles.fold(0, (sum, cycle) => sum + cycle.actualSpent);

  double get savings => cycles.fold(0, (sum, cycle) => sum + cycle.savings);

  double get flexible => cycles.fold(0, (sum, cycle) => sum + cycle.flexible);

  double get allocated =>
      cycles.fold(0, (sum, cycle) => sum + cycle.approvedAllocated);

  factory HouseholdReport.assemble({
    required ReportRange range,
    required List<CycleBudget> cycles,
    required List<ActualExpense> expenses,
  }) {
    final ids = {for (final cycle in cycles) cycle.cycle.id};
    final totals = <ExpenseCategory, int>{};
    for (final expense in expenses) {
      if (!ids.contains(expense.salaryCycleId)) continue;
      totals[expense.category] =
          (totals[expense.category] ?? 0) + expense.amount;
    }
    final received = <String, EarnerContribution>{};
    for (final cycle in cycles) {
      for (final earner in cycle.earners) {
        final current = received[earner.memberId];
        received[earner.memberId] = EarnerContribution(
          memberId: earner.memberId,
          name: earner.name,
          received: (current?.received ?? 0) + earner.receivedAmount,
        );
      }
    }
    final earners = received.values.toList()
      ..sort((a, b) => b.received.compareTo(a.received));
    return HouseholdReport(
      range: range,
      cycles: cycles,
      categoryTotals: totals,
      earners: earners,
    );
  }
}
