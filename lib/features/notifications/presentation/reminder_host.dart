import 'dart:async';

import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/app_router.dart';
import 'package:day_one_budget/features/notifications/data/notification_destination.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Starts device reminders after the books are restored and refreshes them
/// when the app returns to the foreground.
class ReminderHost extends ConsumerStatefulWidget {
  const ReminderHost({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<ReminderHost> createState() => _ReminderHostState();
}

class _ReminderHostState extends ConsumerState<ReminderHost>
    with WidgetsBindingObserver {
  StreamSubscription<String>? _taps;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _taps = ref.read(localNotificationPortProvider).taps.listen(_open);
    Future<void>.microtask(_sync);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _taps?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _sync();
  }

  Future<void> _sync() async {
    final scheduler = ref.read(deviceReminderSchedulerProvider);
    await scheduler.syncAll();
    if (!mounted) return;
    final payload = scheduler.port.takeLaunchPayload();
    if (payload != null) _open(payload);
  }

  void _open(String payload) {
    if (!mounted) return;
    final location = notificationDestination(
      payload: payload,
      session: ref.read(sessionControllerProvider),
      store: ref.read(mockStoreProvider),
    );
    ref.read(routerProvider).go(location);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
