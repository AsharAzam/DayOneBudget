import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/features/approvals/domain/approval_action.dart';
import 'package:day_one_budget/features/approvals/domain/approval_record.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/household_requests/domain/request_query.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ApprovalsController extends AsyncNotifier<List<PurchaseRequest>> {
  @override
  Future<List<PurchaseRequest>> build() {
    ref.watch(householdEpochProvider);
    final session = ref.watch(sessionControllerProvider);
    if (session == null) return Future.value(const []);
    return ref.read(requestsRepositoryProvider).list();
  }

  Future<void> decide({
    required String requestId,
    required ApprovalAction action,
    required String note,
    DateTime? targetCycleStart,
  }) async {
    final session = ref.read(sessionControllerProvider);
    if (session == null || !PermissionPolicy.canDecide(session)) {
      throw const PermissionDeniedException(
        'Only an authorized earner can approve, defer, or reject requests.',
      );
    }
    await ref.read(approvalsRepositoryProvider).decide(
          actor: session,
          requestId: requestId,
          action: action,
          note: note,
          targetCycleStart: targetCycleStart,
        );
    ref.read(householdEpochProvider.notifier).bump();
  }
}

final approvalHistoryProvider = FutureProvider<List<ApprovalEvent>>((ref) async {
  ref.watch(householdEpochProvider);
  final session = ref.watch(sessionControllerProvider);
  if (session == null || !session.permissions.canViewRequests) {
    return const [];
  }
  return ref.read(approvalsRepositoryProvider).history();
});

final targetCyclesProvider = FutureProvider<List<SalaryCycle>>((ref) async {
  ref.watch(householdEpochProvider);
  final session = ref.watch(sessionControllerProvider);
  if (session == null || !PermissionPolicy.canDecide(session)) {
    return const [];
  }
  return ref.read(approvalsRepositoryProvider).targetCycles();
});

final pendingApprovalCountProvider = Provider<int>((ref) {
  final requests = ref.watch(approvalsControllerProvider).valueOrNull;
  if (requests == null) return 0;
  return pendingApprovalCount(requests);
});

final approvalsControllerProvider =
    AsyncNotifierProvider<ApprovalsController, List<PurchaseRequest>>(
        ApprovalsController.new);
