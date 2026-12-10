import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/network/api_client.dart';
import 'package:day_one_budget/core/network/api_endpoints.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';

abstract class RequestsRepository {
  Future<List<PurchaseRequest>> list();

  Future<PurchaseRequest> submit({
    required AppSession actor,
    required PurchaseRequestDraft draft,
  });
}

class MockRequestsRepository implements RequestsRepository {
  MockRequestsRepository(this._store);

  final MockHouseholdStore _store;

  HouseholdLedger get _book => _store.activeLedger;

  @override
  Future<List<PurchaseRequest>> list() async {
    final householdId = _store.activeProfile.id;
    final copy = [
      for (final request in _book.requests)
        if (request.householdId == householdId) request,
    ]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return copy;
  }

  @override
  Future<PurchaseRequest> submit({
    required AppSession actor,
    required PurchaseRequestDraft draft,
  }) async {
    PermissionPolicy.assertCanSubmit(actor);
    final name = draft.productName.trim();
    if (name.isEmpty) {
      throw const ValidationException('Enter the product name.');
    }
    if (draft.estimatedPrice <= 0) {
      throw const ValidationException(
          'Enter an estimated price greater than zero.');
    }
    if (draft.quantity <= 0) {
      throw const ValidationException('Enter a quantity greater than zero.');
    }
    final request = PurchaseRequest(
      id: _store.ids.next('request'),
      householdId: _store.activeProfile.id,
      requesterId: actor.member.id,
      requesterName: actor.member.name,
      productName: name,
      category: draft.category,
      estimatedPrice: draft.estimatedPrice,
      priority: draft.priority,
      status: RequestStatus.pending,
      note: draft.note.trim(),
      neededBy: draft.neededBy,
      createdAt: _store.today(),
      fromSmartScan: draft.fromSmartScan,
      brand: draft.brand,
      packageSize: draft.packageSize,
      quantity: draft.quantity,
      unit: draft.unit,
      stockEstimate: draft.stockEstimate,
      aiExplanation: draft.aiExplanation.trim(),
    );
    _book.requests.insert(0, request);
    _store.addNotification(
      AppNotification(
        id: _store.ids.next('note'),
        kind: NotificationKind.requestSubmitted,
        actorName: actor.member.name,
        subject: name,
        createdAt: _store.today(),
        read: false,
      ),
    );
    await _store.persist();
    return request;
  }
}

class RemoteRequestsRepository implements RequestsRepository {
  RemoteRequestsRepository(this._client, this._householdId);

  final ApiClient _client;
  final String _householdId;

  @override
  Future<List<PurchaseRequest>> list() {
    return _client.get(
      ApiEndpoints.requests(_householdId),
      (json) => (json as List<dynamic>)
          .map((item) => PurchaseRequest.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  @override
  Future<PurchaseRequest> submit({
    required AppSession actor,
    required PurchaseRequestDraft draft,
  }) {
    return _client.post(
      ApiEndpoints.requests(_householdId),
      draft.toJson(),
      (json) => PurchaseRequest.fromJson(json as Map<String, dynamic>),
    );
  }
}
