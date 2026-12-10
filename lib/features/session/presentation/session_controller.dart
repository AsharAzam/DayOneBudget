import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SessionController extends Notifier<AppSession?> {
  @override
  AppSession? build() {
    Future<void>.microtask(_restoreMember);
    return null;
  }

  /// Restores the member selected at the last successful PIN entry.
  Future<void> _restoreMember() async {
    if (state != null) return;
    final store = ref.read(mockStoreProvider);
    final id = store.currentMemberId;
    if (id == null) return;
    final member = store.findMember(id);
    if (member == null || state != null) return;
    state = AppSession(member: member);
  }

  Future<void> signIn(String memberId, {required String pin}) async {
    final session =
        await ref.read(sessionRepositoryProvider).signIn(memberId, pin: pin);
    state = session;
    ref.read(householdEpochProvider.notifier).bump();
  }

  Future<void> signOut() async {
    await ref.read(sessionRepositoryProvider).signOut();
    state = null;
    ref.read(householdEpochProvider.notifier).bump();
  }

  void applyMember(HouseholdMember member) {
    final current = state;
    if (current == null || current.member.id != member.id) return;
    state = current.copyWith(member: member);
  }
}

final sessionControllerProvider =
    NotifierProvider<SessionController, AppSession?>(
  SessionController.new,
);
