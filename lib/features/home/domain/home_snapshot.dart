import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';
import 'package:day_one_budget/features/purchase_scheduler/domain/scheduled_purchase.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';

class EarnerCardData {
  const EarnerCardData({
    required this.memberId,
    required this.name,
    required this.salaryDay,
    required this.frequency,
    required this.cycle,
    this.anchorDate,
    required this.received,
  });

  final String memberId;
  final String name;
  final int? salaryDay;
  final SalaryFrequency frequency;
  final DateTime? anchorDate;
  final EarnerSalaryCycle cycle;
  final int received;

  int get pending => cycle.pending(received);

  double? get progress {
    final expected = cycle.expectedSalary;
    if (expected == null || expected <= 0) return null;
    final ratio = received / expected;
    if (ratio < 0) return 0;
    if (ratio > 1) return 1;
    return ratio;
  }
}

class HouseholdActivity {
  const HouseholdActivity({
    required this.id,
    required this.title,
    required this.kind,
    required this.date,
    required this.amount,
    required this.inflow,
  });

  final String id;
  final String title;
  final String kind;
  final DateTime date;
  final int amount;
  final bool inflow;
}

class HomeSnapshot {
  const HomeSnapshot({
    required this.plan,
    required this.requests,
    required this.notifications,
    required this.upcoming,
    this.salary,
    this.cashFlow,
    this.earners = const [],
    this.activity = const [],
    this.upcomingRecurring = const [],
  });

  final SalaryPlan? plan;
  final SalarySummary? salary;
  final HouseholdCashFlow? cashFlow;
  final List<EarnerCardData> earners;
  final List<HouseholdActivity> activity;
  final List<PurchaseRequest> requests;
  final List<AppNotification> notifications;
  final List<ScheduledPurchase> upcoming;
  final List<RecurringOccurrence> upcomingRecurring;

  int get openDecisions =>
      requests.where((request) => request.status.isOpen).length;

  int get unreadNotifications =>
      notifications.where((item) => !item.read).length;
}
