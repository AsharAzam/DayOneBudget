import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/network/api_client.dart';
import 'package:day_one_budget/core/network/api_endpoints.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';

abstract class PermissionsRepository {
  Future<List<HouseholdMember>> list();

  Future<HouseholdMember> update({
    required AppSession actor,
    required String memberId,
    required FamilyPermissions permissions,
  });
}

class MockPermissionsRepository implements PermissionsRepository {
  MockPermissionsRepository(this._store);

  final MockHouseholdStore _store;

  @override
  Future<List<HouseholdMember>> list() async {
    if (_store.currentMemberId == null) {
      return List<HouseholdMember>.unmodifiable(_store.members);
    }
    final householdId = _store.activeProfile.id;
    return List<HouseholdMember>.unmodifiable(
      _store.members.where((member) => member.householdId == householdId),
    );
  }

  @override
  Future<HouseholdMember> update({
    required AppSession actor,
    required String memberId,
    required FamilyPermissions permissions,
  }) async {
    PermissionPolicy.assertCanManagePermissions(actor);
    final current = _store.findMember(memberId);
    if (current == null) {
      throw const ValidationException('That household member was not found.');
    }
    if (current.householdId != actor.member.householdId) {
      throw const PermissionDeniedException(
        'That household member was not found.',
      );
    }
    if (actor.member.id == memberId &&
        !permissions.canManageMemberPermissions) {
      throw const ValidationException(
        'Keep your own permission to manage access, or another earner must change it.',
      );
    }
    final updated =
        current.copyWith(permissions: permissions.sanitizedFor(current.role));
    _store.updateMember(updated);
    await _store.persist();
    return updated;
  }
}

class RemotePermissionsRepository implements PermissionsRepository {
  RemotePermissionsRepository(this._client, this._householdId);

  final ApiClient _client;
  final String _householdId;

  @override
  Future<List<HouseholdMember>> list() {
    return _client.get(
      ApiEndpoints.permissions(_householdId),
      (json) => (json as List<dynamic>)
          .map((item) => HouseholdMember.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  @override
  Future<HouseholdMember> update({
    required AppSession actor,
    required String memberId,
    required FamilyPermissions permissions,
  }) {
    return _client.put(
      ApiEndpoints.memberPermissions(_householdId, memberId),
      permissions.toJson(),
      (json) => HouseholdMember.fromJson(json as Map<String, dynamic>),
    );
  }
}
