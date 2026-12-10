import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/features/salary_planner/domain/cycle_budget.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SelectedCycleId extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? id) => state = id;
}

final selectedCycleIdProvider =
    NotifierProvider<SelectedCycleId, String?>(SelectedCycleId.new);

class SalaryPlannerController extends AsyncNotifier<CycleBudget?> {
  @override
  Future<CycleBudget?> build() async {
    ref.watch(householdEpochProvider);
    final cycleId = ref.watch(selectedCycleIdProvider);
    final session = ref.watch(sessionControllerProvider);
    if (session == null || !session.permissions.canViewSalaryPlan) return null;
    return ref.read(salaryPlannerRepositoryProvider).openCycle(cycleId);
  }

  Future<void> selectCycle(String cycleId) async {
    ref.read(selectedCycleIdProvider.notifier).select(cycleId);
  }

  Future<void> updateExpense({
    required String expenseId,
    required double amount,
    required bool updateFutureAmount,
  }) async {
    final session = ref.read(sessionControllerProvider);
    if (session == null) return;
    await ref.read(salaryPlannerRepositoryProvider).updateExpense(
          actor: session,
          expenseId: expenseId,
          amount: amount,
          updateFutureAmount: updateFutureAmount,
        );
    ref.read(householdEpochProvider.notifier).bump();
  }

  Future<void> addOneOff({
    required String name,
    required double amount,
    required ExpenseCategory category,
  }) async {
    final session = ref.read(sessionControllerProvider);
    if (session == null) return;
    await ref.read(salaryPlannerRepositoryProvider).addOneOff(
          actor: session,
          name: name,
          amount: amount,
          category: category,
        );
    ref.read(householdEpochProvider.notifier).bump();
  }

  Future<void> allocateRequest(String requestId) async {
    final session = ref.read(sessionControllerProvider);
    if (session == null) return;
    await ref.read(salaryPlannerRepositoryProvider).allocateRequest(
          actor: session,
          requestId: requestId,
        );
    ref.read(householdEpochProvider.notifier).bump();
  }

  Future<void> deferApproved({
    required String requestId,
    required String reason,
    required DateTime targetCycleStart,
  }) async {
    final session = ref.read(sessionControllerProvider);
    if (session == null) return;
    await ref.read(salaryPlannerRepositoryProvider).deferApproved(
          actor: session,
          requestId: requestId,
          reason: reason,
          targetCycleStart: targetCycleStart,
        );
    ref.read(householdEpochProvider.notifier).bump();
  }

  Future<void> setSavings(double amount) async {
    final session = ref.read(sessionControllerProvider);
    if (session == null) return;
    await ref.read(salaryPlannerRepositoryProvider).setSavings(
          actor: session,
          amount: amount,
        );
    ref.read(householdEpochProvider.notifier).bump();
  }
}

final salaryPlannerControllerProvider =
    AsyncNotifierProvider<SalaryPlannerController, CycleBudget?>(
        SalaryPlannerController.new);
