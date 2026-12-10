import 'package:day_one_budget/core/widgets/status_badges.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';

PriorityKind priorityKindOf(RequestPriority priority) => switch (priority) {
      RequestPriority.low => PriorityKind.low,
      RequestPriority.normal => PriorityKind.normal,
      RequestPriority.high => PriorityKind.high,
      RequestPriority.urgent => PriorityKind.urgent,
    };

RequestStatusKind statusKindOf(RequestStatus status) => switch (status) {
      RequestStatus.pending => RequestStatusKind.pending,
      RequestStatus.approved => RequestStatusKind.approved,
      RequestStatus.deferred => RequestStatusKind.deferred,
      RequestStatus.rejected => RequestStatusKind.rejected,
    };
