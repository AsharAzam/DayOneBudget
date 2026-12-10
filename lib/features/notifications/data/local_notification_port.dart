import 'dart:async';

import 'package:day_one_budget/features/notifications/domain/app_notification.dart';

enum DeviceNotificationPermission { unknown, granted, denied }

/// Platform seam for on-device notifications. Business code depends on this,
/// not on the plugin.
abstract class LocalNotificationPort {
  Future<void> initialize();

  Future<DeviceNotificationPermission> permissionStatus();

  /// Asks the operating system once. A denial stays denied.
  Future<DeviceNotificationPermission> requestPermission();

  Future<void> show(AppNotification notification);

  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    required String payload,
  });

  Future<void> cancel(int id);

  Future<Set<int>> pendingIds();

  Stream<String> get taps;

  /// Payload from a notification that launched the process, if any.
  String? takeLaunchPayload();
}

class NoopLocalNotificationPort implements LocalNotificationPort {
  const NoopLocalNotificationPort();

  static final StreamController<String> _silent =
      StreamController<String>.broadcast();

  @override
  Future<void> initialize() async {}

  @override
  Future<DeviceNotificationPermission> permissionStatus() async {
    return DeviceNotificationPermission.denied;
  }

  @override
  Future<DeviceNotificationPermission> requestPermission() async {
    return DeviceNotificationPermission.denied;
  }

  @override
  Future<void> show(AppNotification notification) async {}

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    required String payload,
  }) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<Set<int>> pendingIds() async => const {};

  @override
  Stream<String> get taps => _silent.stream;

  @override
  String? takeLaunchPayload() => null;
}

/// Stable 31-bit id. Dart's [String.hashCode] changes between process runs.
int stableNotificationId(String key) {
  var hash = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  if (hash == 0) return 1;
  return hash;
}
