import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class NotificationsController extends AsyncNotifier<List<AppNotification>> {
  @override
  Future<List<AppNotification>> build() async {
    ref.watch(householdEpochProvider);
    final session = ref.watch(sessionControllerProvider);
    if (session == null) return const [];
    final repository = ref.read(notificationsRepositoryProvider);
    await repository.refreshRecurringReminders(
      householdId: session.member.householdId,
    );
    return repository.list();
  }

  Future<void> markAllRead() async {
    await ref.read(notificationsRepositoryProvider).markAllRead();
    ref.read(householdEpochProvider.notifier).bump();
  }

  Future<void> markRead(String id) async {
    await ref.read(notificationsRepositoryProvider).markRead(id);
    ref.read(householdEpochProvider.notifier).bump();
  }

  Future<void> savePreference(NotificationPreference preference) async {
    await ref.read(notificationsRepositoryProvider).savePreference(preference);
    ref.read(householdEpochProvider.notifier).bump();
  }
}

final notificationsControllerProvider =
    AsyncNotifierProvider<NotificationsController, List<AppNotification>>(
  NotificationsController.new,
);

final notificationPreferenceProvider =
    FutureProvider<NotificationPreference>((ref) async {
  ref.watch(householdEpochProvider);
  final session = ref.watch(sessionControllerProvider);
  if (session == null) {
    return const NotificationPreference(
      householdId: '',
      memberId: '',
    );
  }
  return ref.read(notificationsRepositoryProvider).preference();
});
