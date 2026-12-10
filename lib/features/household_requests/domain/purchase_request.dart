import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/format/format.dart';

enum RequestPriority {
  low,
  normal,
  high,
  urgent;

  String toJson() => name;

  static RequestPriority fromJson(Object? json) => enumByName(values, json);
}

enum RequestStatus {
  pending,
  approved,
  deferred,
  rejected;

  bool get isOpen =>
      this == RequestStatus.pending || this == RequestStatus.deferred;

  String toJson() => name;

  static RequestStatus fromJson(Object? json) => enumByName(values, json);
}

class PurchaseRequestDraft {
  const PurchaseRequestDraft({
    required this.productName,
    required this.category,
    required this.estimatedPrice,
    required this.priority,
    required this.neededBy,
    required this.note,
    required this.fromSmartScan,
    this.brand = '',
    this.packageSize = '',
    this.quantity = 1,
    this.unit = '',
    this.stockEstimate = '',
    this.aiExplanation = '',
  });

  final String productName;
  final ExpenseCategory category;
  final double estimatedPrice;
  final RequestPriority priority;
  final DateTime neededBy;
  final String note;
  final bool fromSmartScan;
  final String brand;
  final String packageSize;
  final double quantity;
  final String unit;
  final String stockEstimate;
  final String aiExplanation;

  Map<String, dynamic> toJson() => {
        'productName': productName,
        'category': category.toJson(),
        'estimatedPrice': estimatedPrice,
        'priority': priority.toJson(),
        'neededBy': neededBy.toIso8601String(),
        'note': note,
        'fromSmartScan': fromSmartScan,
        'brand': brand,
        'packageSize': packageSize,
        'quantity': quantity,
        'unit': unit,
        'stockEstimate': stockEstimate,
        'aiExplanation': aiExplanation,
      };
}

class PurchaseRequest {
  const PurchaseRequest({
    required this.id,
    required this.householdId,
    required this.requesterId,
    required this.requesterName,
    required this.productName,
    required this.category,
    required this.estimatedPrice,
    required this.priority,
    required this.status,
    required this.note,
    required this.neededBy,
    required this.createdAt,
    required this.fromSmartScan,
    this.decisionNote = '',
    this.decidedById,
    this.brand = '',
    this.packageSize = '',
    this.quantity = 1,
    this.unit = '',
    this.stockEstimate = '',
    this.aiExplanation = '',
    this.targetCycleId,
    this.decidedAt,
  });

  final String id;
  final String householdId;
  final String requesterId;
  final String requesterName;
  final String productName;
  final ExpenseCategory category;
  final double estimatedPrice;
  final RequestPriority priority;
  final RequestStatus status;
  final String note;
  final DateTime neededBy;
  final DateTime createdAt;
  final bool fromSmartScan;
  final String decisionNote;
  final String? decidedById;
  final String brand;
  final String packageSize;
  final double quantity;
  final String unit;
  final String stockEstimate;
  final String aiExplanation;
  final String? targetCycleId;
  final DateTime? decidedAt;

  PurchaseRequest copyWith({
    RequestStatus? status,
    RequestPriority? priority,
    DateTime? neededBy,
    double? estimatedPrice,
    String? decisionNote,
    String? decidedById,
    DateTime? decidedAt,
    String? targetCycleId,
    bool clearTargetCycle = false,
  }) {
    return PurchaseRequest(
      id: id,
      householdId: householdId,
      requesterId: requesterId,
      requesterName: requesterName,
      productName: productName,
      category: category,
      estimatedPrice: estimatedPrice ?? this.estimatedPrice,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      note: note,
      neededBy: neededBy ?? this.neededBy,
      createdAt: createdAt,
      fromSmartScan: fromSmartScan,
      decisionNote: decisionNote ?? this.decisionNote,
      decidedById: decidedById ?? this.decidedById,
      brand: brand,
      packageSize: packageSize,
      quantity: quantity,
      unit: unit,
      stockEstimate: stockEstimate,
      aiExplanation: aiExplanation,
      targetCycleId: clearTargetCycle ? null : targetCycleId ?? this.targetCycleId,
      decidedAt: decidedAt ?? this.decidedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'householdId': householdId,
        'requesterId': requesterId,
        'requesterName': requesterName,
        'productName': productName,
        'category': category.toJson(),
        'estimatedPrice': estimatedPrice,
        'priority': priority.toJson(),
        'status': status.toJson(),
        'note': note,
        'neededBy': neededBy.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
        'fromSmartScan': fromSmartScan,
        'decisionNote': decisionNote,
        'decidedById': decidedById,
        'brand': brand,
        'packageSize': packageSize,
        'quantity': quantity,
        'unit': unit,
        'stockEstimate': stockEstimate,
        'aiExplanation': aiExplanation,
        'targetCycleId': targetCycleId,
        'decidedAt': decidedAt?.toIso8601String(),
      };

  factory PurchaseRequest.fromJson(Map<String, dynamic> json) {
    return PurchaseRequest(
      id: json['id'] as String,
      householdId: json['householdId'] as String,
      requesterId: json['requesterId'] as String,
      requesterName: json['requesterName'] as String,
      productName: json['productName'] as String,
      category: ExpenseCategory.fromJson(json['category']),
      estimatedPrice: (json['estimatedPrice'] as num).toDouble(),
      priority: RequestPriority.fromJson(json['priority']),
      status: RequestStatus.fromJson(json['status']),
      note: json['note'] as String? ?? '',
      neededBy: DateTime.parse(json['neededBy'] as String),
      createdAt: DateTime.parse(json['createdAt'] as String),
      fromSmartScan: json['fromSmartScan'] as bool? ?? false,
      decisionNote: json['decisionNote'] as String? ?? '',
      decidedById: json['decidedById'] as String?,
      brand: json['brand'] as String? ?? '',
      packageSize: json['packageSize'] as String? ?? '',
      quantity: (json['quantity'] as num?)?.toDouble() ?? 1,
      unit: json['unit'] as String? ?? '',
      stockEstimate: json['stockEstimate'] as String? ?? '',
      aiExplanation: json['aiExplanation'] as String? ?? '',
      targetCycleId: json['targetCycleId'] as String?,
      decidedAt: json['decidedAt'] == null
          ? null
          : DateTime.parse(json['decidedAt'] as String),
    );
  }
}
