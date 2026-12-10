import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/features/purchase_scheduler/domain/scheduled_purchase.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PurchaseSchedulerController
    extends AsyncNotifier<List<ScheduledPurchase>> {
  @override
  Future<List<ScheduledPurchase>> build() {
    ref.watch(householdEpochProvider);
    final session = ref.watch(sessionControllerProvider);
    if (session == null || !session.permissions.canSchedulePurchases) {
      return Future.value(const []);
    }
    return ref.read(purchaseSchedulerRepositoryProvider).list();
  }

  Future<SalaryCycle> currentCycle() {
    return ref.read(purchaseSchedulerRepositoryProvider).currentCycle();
  }

  Future<void> add({
    required String name,
    required double estimatedAmount,
    required DateTime plannedDate,
    required String note,
  }) async {
    final session = ref.read(sessionControllerProvider);
    if (session == null) return;
    await ref.read(purchaseSchedulerRepositoryProvider).add(
          actor: session,
          name: name,
          estimatedAmount: estimatedAmount,
          plannedDate: plannedDate,
          note: note,
        );
    ref.read(householdEpochProvider.notifier).bump();
  }

  Future<void> remove(String id) async {
    final session = ref.read(sessionControllerProvider);
    if (session == null) return;
    await ref
        .read(purchaseSchedulerRepositoryProvider)
        .remove(actor: session, id: id);
    ref.read(householdEpochProvider.notifier).bump();
  }
}

final purchaseSchedulerControllerProvider =
    AsyncNotifierProvider<PurchaseSchedulerController, List<ScheduledPurchase>>(
  PurchaseSchedulerController.new,
);
