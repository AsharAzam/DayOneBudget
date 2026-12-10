import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/features/notifications/data/local_notification_port.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';
import 'package:day_one_budget/features/notifications/presentation/notifications_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final notifications = ref.watch(notificationsControllerProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.notifications),
        actions: [
          TextButton(
            onPressed: () => ref
                .read(notificationsControllerProvider.notifier)
                .markAllRead(),
            child: Text(strings.markAllRead),
          ),
        ],
      ),
      body: notifications.when(
        loading: () => LoadingView(message: strings.loading),
        error: (error, _) => ErrorState(
          title: strings.errorTitle,
          message: error.toString(),
          retryLabel: strings.retry,
          onRetry: () => ref.invalidate(notificationsControllerProvider),
        ),
        data: (items) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              const _DeviceNotice(),
              _PreferenceCard(strings: strings),
              const SizedBox(height: 12),
              if (items.isEmpty)
                EmptyState(
                  title: strings.emptyNotifications,
                  message: strings.emptyNotificationsBody,
                )
              else
                for (var index = 0; index < items.length; index++) ...[
                  if (index > 0) const SizedBox(height: 10),
                  _NotificationTile(item: items[index], strings: strings),
                ],
            ],
          );
        },
      ),
    );
  }
}

class _DeviceNotice extends ConsumerStatefulWidget {
  const _DeviceNotice();

  @override
  ConsumerState<_DeviceNotice> createState() => _DeviceNoticeState();
}

class _DeviceNoticeState extends ConsumerState<_DeviceNotice> {
  late final Future<DeviceNotificationPermission> _permission;

  @override
  void initState() {
    super.initState();
    _permission = ref.read(localNotificationPortProvider).permissionStatus();
  }

  @override
  Widget build(BuildContext context) {
    final asked = ref.watch(mockStoreProvider).deviceNotificationAsked;
    return FutureBuilder<DeviceNotificationPermission>(
      future: _permission,
      builder: (context, snapshot) {
        if (!asked || snapshot.data != DeviceNotificationPermission.denied) {
          return const SizedBox.shrink();
        }
        final strings = ref.watch(stringsProvider);
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(strings.deviceNotificationsOff),
        );
      },
    );
  }
}

class _PreferenceCard extends ConsumerWidget {
  const _PreferenceCard({required this.strings});

  final AppStrings strings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preference = ref.watch(notificationPreferenceProvider);
    return preference.maybeWhen(
      data: (value) => AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(strings.notificationPreferences),
            _PreferenceSwitch(
              label: strings.dueSoonReminders,
              value: value.dueSoon,
              controlKey: const Key('notification-due-soon'),
              onChanged: (enabled) => ref
                  .read(notificationsControllerProvider.notifier)
                  .savePreference(value.copyWith(dueSoon: enabled)),
            ),
            _PreferenceSwitch(
              label: strings.overdueReminders,
              value: value.overdue,
              controlKey: const Key('notification-overdue'),
              onChanged: (enabled) => ref
                  .read(notificationsControllerProvider.notifier)
                  .savePreference(value.copyWith(overdue: enabled)),
            ),
            _PreferenceSwitch(
              label: strings.requestUpdateReminders,
              value: value.requestUpdates,
              controlKey: const Key('notification-request-updates'),
              onChanged: (enabled) => ref
                  .read(notificationsControllerProvider.notifier)
                  .savePreference(value.copyWith(requestUpdates: enabled)),
            ),
          ],
        ),
      ),
      orElse: () => const SizedBox.shrink(),
    );
  }
}

class _PreferenceSwitch extends StatelessWidget {
  const _PreferenceSwitch({
    required this.label,
    required this.value,
    required this.controlKey,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final Key controlKey;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label)),
        Switch(key: controlKey, value: value, onChanged: onChanged),
      ],
    );
  }
}

class _NotificationTile extends ConsumerWidget {
  const _NotificationTile({required this.item, required this.strings});

  final AppNotification item;
  final AppStrings strings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      key: Key('notification-${item.id}'),
      onTap: () =>
          ref.read(notificationsControllerProvider.notifier).markRead(item.id),
      child: AppCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              item.read
                  ? Icons.notifications_none_rounded
                  : Icons.notifications_active_rounded,
              color: item.read ? AppColors.muted : AppColors.emerald,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(strings.notificationText(item)),
                  const SizedBox(height: 4),
                  Text(
                    formatDayMonth(item.createdAt),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
