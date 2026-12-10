import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/network/api_client.dart';
import 'package:day_one_budget/core/network/api_endpoints.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/domain/pin_hash.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';

abstract class SessionRepository {
  Future<AppSession> signIn(String memberId, {required String pin});
  Future<void> signOut();
}

class MockSessionRepository implements SessionRepository {
  MockSessionRepository(this._store, TokenStore _);

  final MockHouseholdStore _store;

  @override
  Future<AppSession> signIn(String memberId, {required String pin}) async {
    final member = _store.findMember(memberId);
    if (member == null) {
      throw const ValidationException('That household member was not found.');
    }
    final check = await PinHasher.verify(
      pin: pin,
      memberId: member.id,
      stored: member.pinDigest,
    );
    if (!check.matches) {
      throw const ValidationException('That PIN does not match.');
    }
    var active = member;
    if (check.legacy) {
      active = member.copyWith(pinDigest: await PinHasher.hash(pin));
      _store.updateMember(active);
    }
    final previousMember = _store.currentMemberId;
    _store.currentMemberId = active.id;
    try {
      await _store.persist();
    } catch (error) {
      if (check.legacy) _store.updateMember(member);
      _store.currentMemberId = previousMember;
      rethrow;
    }
    return AppSession(member: active);
  }

  @override
  Future<void> signOut() async {
    _store.currentMemberId = null;
    await _store.persist();
  }
}

class RemoteSessionRepository implements SessionRepository {
  RemoteSessionRepository(this._client, TokenStore _);

  final ApiClient _client;

  @override
  Future<AppSession> signIn(String memberId, {required String pin}) async {
    final body = await _client.post<Map<String, dynamic>>(
      ApiEndpoints.session,
      {'memberId': memberId, 'pin': pin},
      (json) => json as Map<String, dynamic>,
    );
    return AppSession(
      member: HouseholdMember.fromJson(body['member'] as Map<String, dynamic>),
    );
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.postVoid(ApiEndpoints.signOut, const <String, dynamic>{});
    } on ApiException {
      // The account token stays until the account signs out.
    }
  }
}
