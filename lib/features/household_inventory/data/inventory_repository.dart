import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/network/api_client.dart';
import 'package:day_one_budget/core/network/api_endpoints.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/household_inventory/domain/inventory_item.dart';

abstract class InventoryRepository {
  Future<List<InventoryItem>> list();

  Future<InventoryItem> add({
    required AppSession actor,
    required String name,
    required double quantity,
    required String unit,
    required ExpenseCategory category,
    required bool lowStock,
  });
}

class MockInventoryRepository implements InventoryRepository {
  MockInventoryRepository(this._store);

  final MockHouseholdStore _store;

  HouseholdLedger get _book => _store.activeLedger;

  @override
  Future<List<InventoryItem>> list() async =>
      List<InventoryItem>.unmodifiable(_book.inventory);

  @override
  Future<InventoryItem> add({
    required AppSession actor,
    required String name,
    required double quantity,
    required String unit,
    required ExpenseCategory category,
    required bool lowStock,
  }) async {
    PermissionPolicy.assertCanManageInventory(actor);
    final trimmed = name.trim();
    final trimmedUnit = unit.trim();
    if (trimmed.isEmpty || trimmedUnit.isEmpty) {
      throw const ValidationException('Enter an item name and unit.');
    }
    if (quantity < 0) {
      throw const ValidationException('Quantity cannot be negative.');
    }
    final item = InventoryItem(
      id: _store.ids.next('item'),
      name: trimmed,
      quantity: quantity,
      unit: trimmedUnit,
      category: category,
      lowStock: lowStock,
    );
    _book.inventory.insert(0, item);
    await _store.persist();
    return item;
  }
}

class RemoteInventoryRepository implements InventoryRepository {
  RemoteInventoryRepository(this._client, this._householdId);

  final ApiClient _client;
  final String _householdId;

  @override
  Future<List<InventoryItem>> list() {
    return _client.get(
      ApiEndpoints.inventory(_householdId),
      (json) => (json as List<dynamic>)
          .map((item) => InventoryItem.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  @override
  Future<InventoryItem> add({
    required AppSession actor,
    required String name,
    required double quantity,
    required String unit,
    required ExpenseCategory category,
    required bool lowStock,
  }) {
    return _client.post(
      ApiEndpoints.inventory(_householdId),
      {
        'name': name,
        'quantity': quantity,
        'unit': unit,
        'category': category.toJson(),
        'lowStock': lowStock,
      },
      (json) => InventoryItem.fromJson(json as Map<String, dynamic>),
    );
  }
}
