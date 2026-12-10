import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/network/api_client.dart';
import 'package:day_one_budget/core/network/api_endpoints.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';

abstract class SalarySettingsRepository {
  Future<HouseholdProfile> saveExpectedSalary({
    required String householdId,
    required String memberId,
    required int amount,
    required int salaryDay,
    AppSession? actor,
  });

  Future<HouseholdProfile> addEarnerSalary({
    required AppSession actor,
    required String memberId,
    required int amount,
    required int salaryDay,
  });

  Future<HouseholdProfile> setEarnerActive({
    required AppSession actor,
    required String memberId,
    required bool active,
  });
}

class MockSalarySettingsRepository implements SalarySettingsRepository {
  MockSalarySettingsRepository(this._store);

  final MockHouseholdStore _store;

  @override
  Future<HouseholdProfile> saveExpectedSalary({
    required String householdId,
    required String memberId,
    required int amount,
    required int salaryDay,
    AppSession? actor,
  }) async {
    if (actor != null) {
      PermissionPolicy.assertCanConfirmSalary(actor);
      if (actor.member.householdId != householdId) {
        throw const PermissionDeniedException(
          'Only an authorized earner can edit this household salary.',
        );
      }
    }
    _validate(amount, salaryDay);
    final profile = _profile(householdId);
    final member = _store.findMember(memberId);
    if (member == null || member.householdId != householdId) {
      throw const PermissionDeniedException(
        'That earner is not in this household.',
      );
    }
    if (member.role != AppRole.earner) {
      throw const PermissionDeniedException(
        'Only an earner can have a salary configuration.',
      );
    }
    if (actor == null && memberId != member.id) {
      throw const PermissionDeniedException(
        'Only an authorized earner can edit this household salary.',
      );
    }
    _upsert(
      profile,
      EarnerSalaryConfig(
        memberId: member.id,
        earnerName: member.name,
        currencyCode: profile.currencyCode,
        expectedAmount: amount,
        salaryDay: salaryDay,
      ),
    );
    await _store.persist();
    return profile;
  }

  @override
  Future<HouseholdProfile> addEarnerSalary({
    required AppSession actor,
    required String memberId,
    required int amount,
    required int salaryDay,
  }) async {
    PermissionPolicy.assertCanConfirmSalary(actor);
    return saveExpectedSalary(
      householdId: actor.member.householdId,
      memberId: memberId,
      amount: amount,
      salaryDay: salaryDay,
      actor: actor,
    );
  }

  @override
  Future<HouseholdProfile> setEarnerActive({
    required AppSession actor,
    required String memberId,
    required bool active,
  }) async {
    PermissionPolicy.assertCanConfirmSalary(actor);
    if (actor.member.householdId != _store.activeProfile.id) {
      throw const PermissionDeniedException(
        'Only an authorized earner can edit this household salary.',
      );
    }
    final profile = _profile(actor.member.householdId);
    final index =
        profile.earners.indexWhere((item) => item.memberId == memberId);
    if (index < 0) {
      throw const ValidationException('That earner has no salary profile.');
    }
    final current = profile.earners[index];
    profile.earners[index] = current.copyWith(active: active, updatedAt: _store.today());
    profile.applyEarnerTotals();
    await _store.persist();
    return profile;
  }

  HouseholdProfile _profile(String householdId) {
    if (householdId == _store.household.id) return _store.household;
    final created = _store.extraHouseholds[householdId];
    if (created == null) {
      throw const ValidationException('That household was not found.');
    }
    return created;
  }

  void _validate(int amount, int salaryDay) {
    if (amount <= 0) {
      throw const ValidationException('Enter an amount greater than zero.');
    }
    if (salaryDay < 1 || salaryDay > 31) {
      throw const ValidationException('Choose a salary day from 1 to 31.');
    }
  }

  void _upsert(HouseholdProfile profile, EarnerSalaryConfig next) {
    final index =
        profile.earners.indexWhere((item) => item.memberId == next.memberId);
    if (index < 0) {
      profile.earners.add(next);
    } else {
      final current = profile.earners[index];
      profile.earners[index] = current.copyWith(
        earnerName: next.earnerName,
        expectedAmount: next.expectedAmount,
        salaryDay: next.salaryDay,
        updatedAt: _store.today(),
      );
    }
    profile.applyEarnerTotals();
  }
}

class RemoteSalarySettingsRepository implements SalarySettingsRepository {
  RemoteSalarySettingsRepository(this._client, this._householdId);

  final ApiClient _client;
  final String _householdId;

  @override
  Future<HouseholdProfile> saveExpectedSalary({
    required String householdId,
    required String memberId,
    required int amount,
    required int salaryDay,
    AppSession? actor,
  }) async {
    if (actor != null) PermissionPolicy.assertCanConfirmSalary(actor);
    await _client.put(
      ApiEndpoints.salarySettings(householdId),
      {
        'memberId': memberId,
        'amount': amount,
        'salaryDay': salaryDay,
      },
      (json) => json,
    );
    return HouseholdProfile(
      id: householdId,
      name: '',
      salaryDay: salaryDay,
      salaryAmount: amount.toDouble(),
    );
  }

  @override
  Future<HouseholdProfile> addEarnerSalary({
    required AppSession actor,
    required String memberId,
    required int amount,
    required int salaryDay,
  }) {
    return saveExpectedSalary(
      householdId: _householdId,
      memberId: memberId,
      amount: amount,
      salaryDay: salaryDay,
      actor: actor,
    );
  }

  @override
  Future<HouseholdProfile> setEarnerActive({
    required AppSession actor,
    required String memberId,
    required bool active,
  }) async {
    PermissionPolicy.assertCanConfirmSalary(actor);
    await _client.put(
      ApiEndpoints.salarySettings(_householdId),
      {
        'memberId': memberId,
        'active': active,
      },
      (json) => json,
    );
    return HouseholdProfile(
      id: _householdId,
      name: '',
      salaryDay: 1,
      salaryAmount: 0,
    );
  }
}
