import 'package:day_one_budget/core/domain/expense_category.dart';

class InventoryItem {
  const InventoryItem({
    required this.id,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.category,
    required this.lowStock,
  });

  final String id;
  final String name;
  final double quantity;
  final String unit;
  final ExpenseCategory category;
  final bool lowStock;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'quantity': quantity,
        'unit': unit,
        'category': category.toJson(),
        'lowStock': lowStock,
      };

  factory InventoryItem.fromJson(Map<String, dynamic> json) {
    return InventoryItem(
      id: json['id'] as String,
      name: json['name'] as String,
      quantity: (json['quantity'] as num).toDouble(),
      unit: json['unit'] as String,
      category: ExpenseCategory.fromJson(json['category']),
      lowStock: json['lowStock'] as bool? ?? false,
    );
  }
}
