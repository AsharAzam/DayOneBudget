import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class RequestsController extends AsyncNotifier<List<PurchaseRequest>> {
  @override
  Future<List<PurchaseRequest>> build() {
    ref.watch(householdEpochProvider);
    final session = ref.watch(sessionControllerProvider);
    if (session == null || !session.permissions.canViewRequests) {
      return Future.value(const []);
    }
    return ref.read(requestsRepositoryProvider).list();
  }

  Future<void> submit(PurchaseRequestDraft draft) async {
    final session = ref.read(sessionControllerProvider);
    if (session == null) {
      throw const PermissionDeniedException(
          'Sign in before submitting a request.');
    }
    await ref
        .read(requestsRepositoryProvider)
        .submit(actor: session, draft: draft);
    ref.read(householdEpochProvider.notifier).bump();
  }
}

final requestsControllerProvider =
    AsyncNotifierProvider<RequestsController, List<PurchaseRequest>>(
        RequestsController.new);
