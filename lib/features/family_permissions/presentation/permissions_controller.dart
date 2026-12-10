import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PermissionsController extends AsyncNotifier<List<HouseholdMember>> {
  @override
  Future<List<HouseholdMember>> build() {
    ref.watch(householdEpochProvider);
    final session = ref.watch(sessionControllerProvider);
    if (session == null || !session.permissions.canManageMemberPermissions) {
      return Future.value(const []);
    }
    return ref.read(permissionsRepositoryProvider).list();
  }

  Future<void> save(String memberId, FamilyPermissions permissions) async {
    final session = ref.read(sessionControllerProvider);
    if (session == null) return;
    final updated = await ref.read(permissionsRepositoryProvider).update(
          actor: session,
          memberId: memberId,
          permissions: permissions,
        );
    ref.read(sessionControllerProvider.notifier).applyMember(updated);
    ref.read(householdEpochProvider.notifier).bump();
  }
}

final permissionsControllerProvider =
    AsyncNotifierProvider<PermissionsController, List<HouseholdMember>>(
  PermissionsController.new,
);
