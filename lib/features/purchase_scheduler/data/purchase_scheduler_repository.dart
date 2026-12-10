import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/network/api_client.dart';
import 'package:day_one_budget/core/network/api_endpoints.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/purchase_scheduler/domain/scheduled_purchase.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';

abstract class PurchaseSchedulerRepository {
  Future<SalaryCycle> currentCycle();

  Future<List<ScheduledPurchase>> list();

  Future<ScheduledPurchase> add({
    required AppSession actor,
    required String name,
    required double estimatedAmount,
    required DateTime plannedDate,
    required String note,
  });

  Future<void> remove({
    required AppSession actor,
    required String id,
  });
}

class MockPurchaseSchedulerRepository implements PurchaseSchedulerRepository {
  MockPurchaseSchedulerRepository(this._store);

  final MockHouseholdStore _store;

  HouseholdLedger get _book => _store.activeLedger;

  @override
  Future<SalaryCycle> currentCycle() async => _store.currentCycle();

  @override
  Future<List<ScheduledPurchase>> list() async {
    final copy = [..._book.scheduled]
      ..sort((a, b) => a.plannedDate.compareTo(b.plannedDate));
    return copy;
  }

  @override
  Future<ScheduledPurchase> add({
    required AppSession actor,
    required String name,
    required double estimatedAmount,
    required DateTime plannedDate,
    required String note,
  }) async {
    PermissionPolicy.assertCanSchedule(actor);
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Enter a name for the planned purchase.');
    }
    if (estimatedAmount <= 0) {
      throw const ValidationException(
          'Enter an estimated amount greater than zero.');
    }
    final cycle = _store.currentCycle();
    final day = dateOnly(plannedDate);
    if (!cycle.contains(day)) {
      throw const ValidationException(
        'Choose a date inside the current salary cycle.',
      );
    }
    final purchase = ScheduledPurchase(
      id: _store.ids.next('plan'),
      name: trimmed,
      estimatedAmount: estimatedAmount,
      plannedDate: day,
      note: note.trim(),
    );
    _book.scheduled.add(purchase);
    await _store.persist();
    return purchase;
  }

  @override
  Future<void> remove({required AppSession actor, required String id}) async {
    PermissionPolicy.assertCanSchedule(actor);
    _book.scheduled.removeWhere((item) => item.id == id);
    await _store.persist();
  }
}

class RemotePurchaseSchedulerRepository implements PurchaseSchedulerRepository {
  RemotePurchaseSchedulerRepository(this._client, this._householdId);

  final ApiClient _client;
  final String _householdId;

  @override
  Future<SalaryCycle> currentCycle() async {
    final plan = await _client.get(
      ApiEndpoints.salaryPlan(_householdId),
      (json) => SalaryPlan.fromJson(json as Map<String, dynamic>),
    );
    return plan.cycle;
  }

  @override
  Future<List<ScheduledPurchase>> list() {
    return _client.get(
      ApiEndpoints.schedule(_householdId),
      (json) => (json as List<dynamic>)
          .map((item) =>
              ScheduledPurchase.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  @override
  Future<ScheduledPurchase> add({
    required AppSession actor,
    required String name,
    required double estimatedAmount,
    required DateTime plannedDate,
    required String note,
  }) {
    return _client.post(
      ApiEndpoints.schedule(_householdId),
      {
        'name': name,
        'estimatedAmount': estimatedAmount,
        'plannedDate': plannedDate.toIso8601String(),
        'note': note,
      },
      (json) => ScheduledPurchase.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<void> remove({required AppSession actor, required String id}) {
    return _client.delete(ApiEndpoints.scheduleItem(_householdId, id));
  }
}
