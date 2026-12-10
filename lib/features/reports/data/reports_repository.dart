import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/reports/domain/household_report.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/cycle_budget.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';

abstract class ReportsRepository {
  Future<HouseholdReport> load({
    required AppSession actor,
    required ReportRange range,
    DateTime? from,
    DateTime? to,
  });
}

class MockReportsRepository implements ReportsRepository {
  MockReportsRepository(this._store, this._planner);

  final MockHouseholdStore _store;
  final SalaryPlannerRepository _planner;

  @override
  Future<HouseholdReport> load({
    required AppSession actor,
    required ReportRange range,
    DateTime? from,
    DateTime? to,
  }) async {
    if (!actor.permissions.canViewSalaryPlan) {
      throw const PermissionDeniedException(
        'You do not have permission to view household reports.',
      );
    }
    if (actor.member.householdId != _store.activeProfile.id) {
      throw const PermissionDeniedException(
        'Those reports are not in this household.',
      );
    }
    final selected = _cycles(range, from: from, to: to);
    final budgets = <CycleBudget>[];
    for (final cycle in selected) {
      budgets.add(await _planner.openCycle(cycle.id));
    }
    return HouseholdReport.assemble(
      range: range,
      cycles: budgets,
      expenses: _store.activeLedger.actualExpenses,
    );
  }

  List<SalaryCycle> _cycles(
    ReportRange range, {
    DateTime? from,
    DateTime? to,
  }) {
    final current = _store.currentCycle();
    switch (range) {
      case ReportRange.current:
        return [current];
      case ReportRange.previous:
        return [_before(current)];
      case ReportRange.last3:
        return _window(3);
      case ReportRange.last6:
        return _window(6);
      case ReportRange.last12:
        return _window(12);
      case ReportRange.allHistory:
        return _recordedHistory();
      case ReportRange.custom:
        final start = from == null ? null : dateOnly(from);
        final end = to == null ? null : dateOnly(to);
        if (start == null || end == null || end.isBefore(start)) {
          throw const ValidationException('Choose a start and end date.');
        }
        return _overlapping(start, end);
    }
  }

  List<SalaryCycle> _window(int count) {
    final cycles = <SalaryCycle>[];
    var cursor = _store.currentCycle();
    for (var index = 0; index < count; index++) {
      cycles.add(cursor);
      final previous = _before(cursor);
      if (previous.id == cursor.id) break;
      cursor = previous;
    }
    return cycles.reversed.toList();
  }

  List<SalaryCycle> _overlapping(DateTime start, DateTime end) {
    final today = dateOnly(_store.today());
    var cursor = _store.currentCycle();
    if (end.isBefore(cursor.start)) {
      cursor = _store.calculator.cycleContaining(
        salaryDay: _salaryDay,
        income: _store.activeProfile.salaryAmount,
        date: end,
      );
    }
    if (cursor.start.isAfter(today)) cursor = _store.currentCycle();
    final matched = <SalaryCycle>[];
    for (var index = 0; index < 1200; index++) {
      final overlaps = cursor.start.isBefore(end.add(const Duration(days: 1))) &&
          cursor.end.isAfter(start);
      if (overlaps && !cursor.start.isAfter(today)) matched.add(cursor);
      if (!cursor.end.isAfter(start)) break;
      final previous = _before(cursor);
      if (previous.id == cursor.id) break;
      cursor = previous;
    }
    return matched.reversed.toList();
  }

  List<SalaryCycle> _recordedHistory() {
    final current = _store.currentCycle();
    final items = _store.activeLedger.recordedCycles.values.toList();
    if (!items.any((cycle) => cycle.id == current.id)) items.add(current);
    items.sort((a, b) => a.start.compareTo(b.start));
    return items;
  }

  SalaryCycle _before(SalaryCycle cycle) {
    return _store.calculator.cycleContaining(
      salaryDay: _salaryDay,
      income: _store.activeProfile.salaryAmount,
      date: cycle.start.subtract(const Duration(days: 1)),
    );
  }

  int get _salaryDay {
    final day = _store.activeProfile.salaryDay;
    if (day < 1 || day > 31) return 1;
    return day;
  }
}
