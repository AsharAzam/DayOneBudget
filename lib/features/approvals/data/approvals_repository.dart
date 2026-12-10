import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/network/api_client.dart';
import 'package:day_one_budget/core/network/api_endpoints.dart';
import 'package:day_one_budget/features/approvals/domain/approval_action.dart';
import 'package:day_one_budget/features/approvals/domain/approval_record.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';

abstract class ApprovalsRepository {
  Future<PurchaseRequest> decide({
    required AppSession actor,
    required String requestId,
    required ApprovalAction action,
    required String note,
    DateTime? targetCycleStart,
  });

  Future<List<ApprovalEvent>> history({String? requestId});

  Future<List<CarryForwardItem>> carryForward();

  Future<List<AllocationHold>> allocations();

  Future<List<SalaryCycle>> targetCycles();
}

class MockApprovalsRepository implements ApprovalsRepository {
  MockApprovalsRepository(this._store);

  final MockHouseholdStore _store;

  HouseholdLedger get _book => _store.activeLedger;

  @override
  Future<PurchaseRequest> decide({
    required AppSession actor,
    required String requestId,
    required ApprovalAction action,
    required String note,
    DateTime? targetCycleStart,
  }) async {
    PermissionPolicy.assertCanDecide(actor);
    final index =
        _book.requests.indexWhere((request) => request.id == requestId);
    if (index < 0) {
      throw const ValidationException(
          'That request is no longer in the household.');
    }
    final current = _book.requests[index];
    if (!current.status.isOpen) {
      throw const ValidationException('This request is already closed.');
    }
    final reason = note.trim();
    final SalaryCycle? target = switch (action) {
      ApprovalAction.approve => null,
      ApprovalAction.defer => _requireDefer(reason, targetCycleStart),
      ApprovalAction.reject => _requireReject(reason),
    };
    final status = switch (action) {
      ApprovalAction.approve => RequestStatus.approved,
      ApprovalAction.defer => RequestStatus.deferred,
      ApprovalAction.reject => RequestStatus.rejected,
    };
    final updated = current.copyWith(
      status: status,
      decisionNote: reason,
      decidedById: actor.member.id,
      decidedAt: _store.today(),
      targetCycleId: target?.id,
      clearTargetCycle: action != ApprovalAction.defer,
    );
    _book.requests[index] = updated;
    _book.approvalHistory.insert(
      0,
      ApprovalEvent(
        id: _store.ids.next('decision'),
        requestId: current.id,
        action: action,
        status: status,
        actorId: actor.member.id,
        actorName: actor.member.name,
        reason: reason,
        createdAt: _store.today(),
        targetCycleId: target?.id,
      ),
    );
    _applyQueues(action, updated, target, reason);
    _store.addNotification(
      AppNotification(
        id: _store.ids.next('note'),
        kind: switch (action) {
          ApprovalAction.approve => NotificationKind.requestApproved,
          ApprovalAction.defer => NotificationKind.requestDeferred,
          ApprovalAction.reject => NotificationKind.requestRejected,
        },
        actorName: actor.member.name,
        subject: current.productName,
        createdAt: _store.today(),
        read: false,
        detail: reason,
      ),
    );
    await _store.persist();
    return updated;
  }

  SalaryCycle _requireDefer(String reason, DateTime? targetCycleStart) {
    if (reason.isEmpty) {
      throw const ValidationException(
          'Enter a reason before deferring this request.');
    }
    if (targetCycleStart == null) {
      throw const ValidationException(
          'Choose the salary cycle that should carry this request.');
    }
    final cycle = _store.calculator.cycleContaining(
      salaryDay: _store.activeProfile.salaryDay,
      income: _store.activeProfile.salaryAmount,
      date: targetCycleStart,
    );
    if (dateOnly(cycle.start) != dateOnly(targetCycleStart)) {
      throw const ValidationException('Choose a salary cycle.');
    }
    return cycle;
  }

  SalaryCycle? _requireReject(String reason) {
    if (reason.isEmpty) {
      throw const ValidationException(
          'Enter a reason before rejecting this request.');
    }
    return null;
  }

  void _applyQueues(
    ApprovalAction action,
    PurchaseRequest request,
    SalaryCycle? target,
    String reason,
  ) {
    _book.carryForward.removeWhere((item) => item.requestId == request.id);
    _book.allocations.removeWhere((item) => item.requestId == request.id);
    switch (action) {
      case ApprovalAction.approve:
        _book.allocations.insert(
          0,
          AllocationHold(
            id: _store.ids.next('allocation'),
            requestId: request.id,
            cycleId: _store.currentCycle().id,
            estimatedAmount: request.estimatedPrice,
            createdAt: _store.today(),
          ),
        );
      case ApprovalAction.defer:
        _book.carryForward.insert(
          0,
          CarryForwardItem(
            id: _store.ids.next('carry'),
            requestId: request.id,
            targetCycleId: target!.id,
            reason: reason,
            createdAt: _store.today(),
          ),
        );
      case ApprovalAction.reject:
        break;
    }
  }

  @override
  Future<List<ApprovalEvent>> history({String? requestId}) async {
    final events = requestId == null
        ? [..._book.approvalHistory]
        : _book.approvalHistory
            .where((event) => event.requestId == requestId)
            .toList();
    events.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return events;
  }

  @override
  Future<List<CarryForwardItem>> carryForward() async {
    return [..._book.carryForward];
  }

  @override
  Future<List<AllocationHold>> allocations() async {
    return [..._book.allocations];
  }

  @override
  Future<List<SalaryCycle>> targetCycles() async {
    return _store.calculator.upcoming(
      salaryDay: _store.activeProfile.salaryDay,
      income: _store.activeProfile.salaryAmount,
      from: _store.today(),
    );
  }
}

class RemoteApprovalsRepository implements ApprovalsRepository {
  RemoteApprovalsRepository(this._client, this._householdId);

  final ApiClient _client;
  final String _householdId;

  @override
  Future<PurchaseRequest> decide({
    required AppSession actor,
    required String requestId,
    required ApprovalAction action,
    required String note,
    DateTime? targetCycleStart,
  }) {
    return _client.post(
      ApiEndpoints.decision(_householdId, requestId),
      {
        'action': action.toJson(),
        'note': note,
        'targetCycleStart': targetCycleStart?.toIso8601String(),
      },
      (json) => PurchaseRequest.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<List<ApprovalEvent>> history({String? requestId}) async {
    final events = await _client.get(
      ApiEndpoints.approvalHistory(_householdId),
      (json) => decodeList(
        json,
        (item) => ApprovalEvent.fromJson(item),
      ),
    );
    if (requestId == null) return events;
    return events.where((event) => event.requestId == requestId).toList();
  }

  @override
  Future<List<CarryForwardItem>> carryForward() {
    return _client.get(
      ApiEndpoints.carryForward(_householdId),
      (json) => decodeList(json, CarryForwardItem.fromJson),
    );
  }

  @override
  Future<List<AllocationHold>> allocations() {
    return _client.get(
      ApiEndpoints.allocations(_householdId),
      (json) => decodeList(json, AllocationHold.fromJson),
    );
  }

  @override
  Future<List<SalaryCycle>> targetCycles() {
    return _client.get(
      ApiEndpoints.targetCycles(_householdId),
      (json) => decodeList(json, SalaryCycle.fromJson),
    );
  }
}
