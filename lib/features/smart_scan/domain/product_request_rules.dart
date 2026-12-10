import 'package:day_one_budget/core/format/format.dart';

enum ProductRequestIssue {
  missingName,
  missingQuantity,
  invalidQuantity,
  missingPrice,
  invalidPrice,
  missingDate,
  confirmDate,
  confirmQuantity,
  confirmPrice,
}

class ProductRequestCheck {
  const ProductRequestCheck({
    required this.productName,
    required this.quantityText,
    required this.priceText,
    required this.neededBy,
    required this.dateConfirmed,
    required this.quantityConfirmed,
    required this.priceConfirmed,
  });

  final String productName;
  final String quantityText;
  final String priceText;
  final DateTime? neededBy;
  final bool dateConfirmed;
  final bool quantityConfirmed;
  final bool priceConfirmed;
}

List<ProductRequestIssue> validateProductRequest(ProductRequestCheck input) {
  final issues = <ProductRequestIssue>[];
  if (input.productName.trim().isEmpty) {
    issues.add(ProductRequestIssue.missingName);
  }
  final quantityRaw = input.quantityText.trim();
  if (quantityRaw.isEmpty) {
    issues.add(ProductRequestIssue.missingQuantity);
  } else {
    final quantity = parseAmount(quantityRaw);
    if (quantity == null || quantity <= 0) {
      issues.add(ProductRequestIssue.invalidQuantity);
    }
  }
  final priceRaw = input.priceText.trim();
  if (priceRaw.isEmpty) {
    issues.add(ProductRequestIssue.missingPrice);
  } else {
    final price = parseAmount(priceRaw);
    if (price == null || price <= 0) {
      issues.add(ProductRequestIssue.invalidPrice);
    }
  }
  if (input.neededBy == null) {
    issues.add(ProductRequestIssue.missingDate);
  }
  if (!input.dateConfirmed) issues.add(ProductRequestIssue.confirmDate);
  if (!input.quantityConfirmed) {
    issues.add(ProductRequestIssue.confirmQuantity);
  }
  if (!input.priceConfirmed) issues.add(ProductRequestIssue.confirmPrice);
  return issues;
}
