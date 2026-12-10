import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/features/home/domain/home_snapshot.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/purchase_scheduler/domain/scheduled_purchase.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HomeController extends AsyncNotifier<HomeSnapshot> {
  @override
  Future<HomeSnapshot> build() async {
    ref.watch(householdEpochProvider);
    final session = ref.watch(sessionControllerProvider);
    if (session == null) {
      return const HomeSnapshot(
        plan: null,
        requests: [],
        notifications: [],
        upcoming: [],
      );
    }
    final canViewSalary = session.permissions.canViewSalaryPlan;
    final planner = ref.read(salaryPlannerRepositoryProvider);
    final plan = canViewSalary ? await planner.currentPlan() : null;
    final salary = canViewSalary ? await planner.salarySummary(null) : null;
    final requests = session.permissions.canViewRequests
        ? await ref.read(requestsRepositoryProvider).list()
        : const <PurchaseRequest>[];
    final notifications =
        await ref.read(notificationsRepositoryProvider).list();
    final upcoming = session.permissions.canSchedulePurchases
        ? await ref.read(purchaseSchedulerRepositoryProvider).list()
        : const <ScheduledPurchase>[];
    HouseholdCashFlow? cashFlow;
    final earners = <EarnerCardData>[];
    final activity = <HouseholdActivity>[];
    final canExpenses = canViewSalary || session.permissions.canManageExpenses;
    final upcomingRecurring = canExpenses
        ? await ref.read(recurringExpenseRepositoryProvider).upcoming(
              actor: session,
              limit: 3,
            )
        : const <RecurringOccurrence>[];
    if (canViewSalary && plan != null) {
      final salaryBook = ref.read(independentSalaryRepositoryProvider);
      final end = plan.cycle.end.subtract(const Duration(days: 1));
      cashFlow = await salaryBook.cashFlow(
        actor: session,
        from: plan.cycle.start,
        to: end.isBefore(plan.cycle.start) ? plan.cycle.start : end,
      );
      final today = dateOnly(ref.read(mockStoreProvider).today());
      final payments = ref.read(mockStoreProvider).activeLedger.salaryPayments;
      for (final earner in ref.read(mockStoreProvider).activeProfile.earners) {
        if (!earner.active || !earner.isConfigured) continue;
        final cycle = await salaryBook.cycleOn(
          actor: session,
          earnerId: earner.memberId,
          date: today,
        );
        earners.add(EarnerCardData(
          memberId: earner.memberId,
          name: earner.earnerName,
          salaryDay: earner.salaryDay,
          frequency: earner.frequency,
          anchorDate: earner.anchorDate,
          cycle: cycle,
          received: receivedForEarnerCycle(cycle, payments),
        ));
      }
      activity.addAll(recentActivity(ref.read(mockStoreProvider).activeLedger));
    }
    return HomeSnapshot(
      plan: plan,
      salary: salary,
      cashFlow: cashFlow,
      earners: earners,
      activity: activity,
      requests: requests,
      notifications: notifications,
      upcoming: upcoming,
      upcomingRecurring: upcomingRecurring,
    );
  }
}

/// One payment is counted once, for the earner whose cycle contains it.
int receivedForEarnerCycle(EarnerSalaryCycle cycle, List<SalaryPayment> payments) {
  var total = 0;
  for (final payment in payments) {
    if (payment.earnerMemberId != cycle.earnerId) continue;
    if (payment.status != SalaryPaymentStatus.confirmed) continue;
    final tagged = payment.earnerCycleId == cycle.id;
    final dated = cycle.contains(payment.receivedDate);
    if (tagged || dated) total += payment.amount;
  }
  return total;
}

List<HouseholdActivity> recentActivity(HouseholdLedger ledger) {
  final items = <HouseholdActivity>[];
  for (final payment in ledger.salaryPayments) {
    if (payment.status != SalaryPaymentStatus.confirmed) continue;
    items.add(HouseholdActivity(
      id: payment.id,
      title: payment.earnerName ?? 'Salary',
      kind: 'Salary',
      date: payment.receivedDate,
      amount: payment.amount,
      inflow: true,
    ));
  }
  for (final income in ledger.otherIncomes) {
    if (income.status != OtherIncomeStatus.received) continue;
    final receivedOn = income.receivedDate;
    if (receivedOn == null) continue;
    items.add(HouseholdActivity(
      id: income.id,
      title: income.title ?? income.kind.name,
      kind: 'Other income',
      date: receivedOn,
      amount: income.amount,
      inflow: true,
    ));
  }
  for (final expense in ledger.actualExpenses) {
    items.add(HouseholdActivity(
      id: expense.id,
      title: expense.title,
      kind: 'Expense',
      date: expense.expenseDate,
      amount: expense.amount,
      inflow: false,
    ));
  }
  for (final saving in ledger.savingsContributions) {
    items.add(HouseholdActivity(
      id: saving.id,
      title: 'Savings',
      kind: 'Savings',
      date: saving.date,
      amount: saving.amount,
      inflow: false,
    ));
  }
  items.sort((a, b) => b.date.compareTo(a.date));
  return items;
}

final homeControllerProvider =
    AsyncNotifierProvider<HomeController, HomeSnapshot>(
  HomeController.new,
);
