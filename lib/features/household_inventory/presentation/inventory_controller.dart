import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/features/household_inventory/domain/inventory_item.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class InventoryController extends AsyncNotifier<List<InventoryItem>> {
  @override
  Future<List<InventoryItem>> build() {
    ref.watch(householdEpochProvider);
    final session = ref.watch(sessionControllerProvider);
    if (session == null || !session.permissions.canViewInventory) {
      return Future.value(const []);
    }
    return ref.read(inventoryRepositoryProvider).list();
  }

  Future<void> add({
    required String name,
    required double quantity,
    required String unit,
    required ExpenseCategory category,
    required bool lowStock,
  }) async {
    final session = ref.read(sessionControllerProvider);
    if (session == null) return;
    await ref.read(inventoryRepositoryProvider).add(
          actor: session,
          name: name,
          quantity: quantity,
          unit: unit,
          category: category,
          lowStock: lowStock,
        );
    ref.read(householdEpochProvider.notifier).bump();
  }
}

final inventoryControllerProvider =
    AsyncNotifierProvider<InventoryController, List<InventoryItem>>(
        InventoryController.new);
