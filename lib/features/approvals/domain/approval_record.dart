import 'package:day_one_budget/features/approvals/domain/approval_action.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';

class ApprovalEvent {
  const ApprovalEvent({
    required this.id,
    required this.requestId,
    required this.action,
    required this.status,
    required this.actorId,
    required this.actorName,
    required this.reason,
    required this.createdAt,
    this.targetCycleId,
  });

  final String id;
  final String requestId;
  final ApprovalAction action;
  final RequestStatus status;
  final String actorId;
  final String actorName;
  final String reason;
  final DateTime createdAt;
  final String? targetCycleId;

  Map<String, dynamic> toJson() => {
        'id': id,
        'requestId': requestId,
        'action': action.toJson(),
        'status': status.toJson(),
        'actorId': actorId,
        'actorName': actorName,
        'reason': reason,
        'createdAt': createdAt.toIso8601String(),
        'targetCycleId': targetCycleId,
      };

  factory ApprovalEvent.fromJson(Map<String, dynamic> json) {
    return ApprovalEvent(
      id: json['id'] as String,
      requestId: json['requestId'] as String,
      action: ApprovalAction.values.byName(json['action'] as String),
      status: RequestStatus.fromJson(json['status']),
      actorId: json['actorId'] as String,
      actorName: json['actorName'] as String,
      reason: json['reason'] as String? ?? '',
      createdAt: DateTime.parse(json['createdAt'] as String),
      targetCycleId: json['targetCycleId'] as String?,
    );
  }
}

class CarryForwardItem {
  const CarryForwardItem({
    required this.id,
    required this.requestId,
    required this.targetCycleId,
    required this.reason,
    required this.createdAt,
  });

  final String id;
  final String requestId;
  final String targetCycleId;
  final String reason;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'requestId': requestId,
        'targetCycleId': targetCycleId,
        'reason': reason,
        'createdAt': createdAt.toIso8601String(),
      };

  factory CarryForwardItem.fromJson(Map<String, dynamic> json) {
    return CarryForwardItem(
      id: json['id'] as String,
      requestId: json['requestId'] as String,
      targetCycleId: json['targetCycleId'] as String,
      reason: json['reason'] as String? ?? '',
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}

/// An approved request waiting to be placed in a salary cycle.
/// Holding it here does not change salary or recorded expenses.
class AllocationHold {
  const AllocationHold({
    required this.id,
    required this.requestId,
    required this.cycleId,
    required this.estimatedAmount,
    required this.createdAt,
  });

  final String id;
  final String requestId;
  final String cycleId;
  final double estimatedAmount;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'requestId': requestId,
        'cycleId': cycleId,
        'estimatedAmount': estimatedAmount,
        'createdAt': createdAt.toIso8601String(),
      };

  factory AllocationHold.fromJson(Map<String, dynamic> json) {
    return AllocationHold(
      id: json['id'] as String,
      requestId: json['requestId'] as String,
      cycleId: json['cycleId'] as String,
      estimatedAmount: (json['estimatedAmount'] as num).toDouble(),
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}
