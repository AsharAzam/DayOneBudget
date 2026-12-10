import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/smart_scan/domain/scan_priority.dart';

enum AiField {
  productName,
  brand,
  category,
  packageSize,
  quantity,
  unit,
  stockEstimate,
  priority,
  estimatedPrice;

  static AiField? tryParse(Object? raw) {
    final name = (raw ?? '').toString();
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }
}

class AiProductResult {
  const AiProductResult({
    required this.productName,
    required this.brand,
    required this.category,
    required this.packageSize,
    required this.suggestedQuantity,
    required this.unit,
    required this.stockEstimate,
    required this.priority,
    required this.estimatedPrice,
    required this.confidence,
    required this.uncertainFields,
    required this.rationale,
  });

  final String productName;
  final String brand;
  final ExpenseCategory category;
  final String packageSize;
  final double suggestedQuantity;
  final String unit;
  final String stockEstimate;
  final RequestPriority priority;
  final double estimatedPrice;
  final double confidence;
  final Set<AiField> uncertainFields;
  final String rationale;

  bool isUncertain(AiField field) => uncertainFields.contains(field);

  bool get priceUncertain => isUncertain(AiField.estimatedPrice);

  bool get stockUncertain => isUncertain(AiField.stockEstimate);

  Map<String, dynamic> toJson() => {
        'productName': productName,
        'brand': brand,
        'category': category.toJson(),
        'packageSize': packageSize,
        'suggestedQuantity': suggestedQuantity,
        'unit': unit,
        'stockEstimate': stockEstimate,
        'priority': priority.toJson(),
        'estimatedPrice': estimatedPrice,
        'confidence': confidence,
        'uncertainFields': uncertainFields.map((field) => field.name).toList(),
        'rationale': rationale,
        'priceUncertain': priceUncertain,
        'stockUncertain': stockUncertain,
      };

  factory AiProductResult.fromJson(Map<String, dynamic> json) {
    final uncertain = <AiField>{};
    final rawFields = json['uncertainFields'];
    if (rawFields is List) {
      for (final item in rawFields) {
        final field = AiField.tryParse(item);
        if (field != null) uncertain.add(field);
      }
    }
    if (json['priceUncertain'] == true) uncertain.add(AiField.estimatedPrice);
    if (json['stockUncertain'] == true) uncertain.add(AiField.stockEstimate);
    final confidence = (json['confidence'] as num?)?.toDouble() ?? 0;
    return AiProductResult(
      productName: json['productName'] as String? ?? '',
      brand: json['brand'] as String? ?? '',
      category: _category(json['category']),
      packageSize: json['packageSize'] as String? ?? '',
      suggestedQuantity: (json['suggestedQuantity'] as num?)?.toDouble() ?? 1,
      unit: json['unit'] as String? ?? '',
      stockEstimate: json['stockEstimate'] as String? ?? '',
      priority: ScanPriorities.fromJson(json['priority']),
      estimatedPrice: (json['estimatedPrice'] as num?)?.toDouble() ?? 0,
      confidence: confidence.clamp(0, 1).toDouble(),
      uncertainFields: Set.unmodifiable(uncertain),
      rationale: json['rationale'] as String? ?? '',
    );
  }
}

ExpenseCategory _category(Object? json) {
  try {
    return ExpenseCategory.fromJson(json ?? 'other');
  } on FormatException {
    return ExpenseCategory.other;
  }
}
