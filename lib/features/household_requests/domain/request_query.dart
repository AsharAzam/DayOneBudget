import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';

enum RequestListFilter { all, pending, deferred, approved, rejected }

List<PurchaseRequest> queryRequests(
  List<PurchaseRequest> requests, {
  required String query,
  required RequestListFilter filter,
  String? requesterId,
}) {
  final needle = query.trim().toLowerCase();
  return requests.where((request) {
    if (requesterId != null && request.requesterId != requesterId) {
      return false;
    }
    final matchesFilter = switch (filter) {
      RequestListFilter.all => true,
      RequestListFilter.pending => request.status == RequestStatus.pending,
      RequestListFilter.deferred => request.status == RequestStatus.deferred,
      RequestListFilter.approved => request.status == RequestStatus.approved,
      RequestListFilter.rejected => request.status == RequestStatus.rejected,
    };
    if (!matchesFilter) return false;
    if (needle.isEmpty) return true;
    final haystack = [
      request.productName,
      request.requesterName,
      request.brand,
      request.note,
      request.aiExplanation,
    ].join(' ').toLowerCase();
    return haystack.contains(needle);
  }).toList();
}

int pendingApprovalCount(List<PurchaseRequest> requests) {
  return requests.where((request) => request.status == RequestStatus.pending).length;
}
