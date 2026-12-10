import 'dart:async';
import 'dart:io';

import 'package:day_one_budget/features/notifications/data/local_notification_port.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Android and iOS adapter. Tests use [LocalNotificationPort] doubles instead.
class FlutterLocalNotificationPort implements LocalNotificationPort {
  FlutterLocalNotificationPort({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const channelId = 'family_budget_reminders';
  static const channelName = 'Reminders';
  static const channelDescription =
      'Due dates and overdue household payments';

  final FlutterLocalNotificationsPlugin _plugin;
  final StreamController<String> _taps = StreamController<String>.broadcast();
  var _initialized = false;
  var _zonesReady = false;
  String? _launchPayload;

  @override
  Stream<String> get taps => _taps.stream;

  @override
  Future<void> initialize() async {
    if (_initialized) return;
    if (!_supported) {
      _initialized = true;
      return;
    }
    _prepareZones();
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _plugin.initialize(
      settings: const InitializationSettings(android: android, iOS: ios),
      onDidReceiveNotificationResponse: _onResponse,
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      final payload = launch?.notificationResponse?.payload;
      if (payload != null && payload.isNotEmpty) _launchPayload = payload;
    }
    _initialized = true;
  }

  bool get _supported => Platform.isAndroid || Platform.isIOS;

  void _prepareZones() {
    if (_zonesReady) return;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(_matchingLocation(DateTime.now().timeZoneOffset));
    _zonesReady = true;
  }

  tz.Location _matchingLocation(Duration offset) {
    for (final location in tz.timeZoneDatabase.locations.values) {
      if (tz.TZDateTime.now(location).timeZoneOffset == offset) {
        return location;
      }
    }
    return tz.UTC;
  }

  void _onResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    if (!_taps.isClosed) _taps.add(payload);
  }

  @override
  Future<DeviceNotificationPermission> permissionStatus() async {
    if (Platform.isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final enabled = await android?.areNotificationsEnabled();
      if (enabled == null) return DeviceNotificationPermission.unknown;
      return enabled
          ? DeviceNotificationPermission.granted
          : DeviceNotificationPermission.denied;
    }
    if (Platform.isIOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final options = await ios?.checkPermissions();
      if (options == null) return DeviceNotificationPermission.unknown;
      return options.isEnabled
          ? DeviceNotificationPermission.granted
          : DeviceNotificationPermission.denied;
    }
    return DeviceNotificationPermission.denied;
  }

  @override
  Future<DeviceNotificationPermission> requestPermission() async {
    if (Platform.isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await android?.requestNotificationsPermission();
      return granted == true
          ? DeviceNotificationPermission.granted
          : DeviceNotificationPermission.denied;
    }
    if (Platform.isIOS) {
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final granted = await ios?.requestPermissions(
        alert: true,
        badge: false,
        sound: true,
      );
      return granted == true
          ? DeviceNotificationPermission.granted
          : DeviceNotificationPermission.denied;
    }
    return DeviceNotificationPermission.denied;
  }

  NotificationDetails get _details {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: DarwinNotificationDetails(),
    );
  }

  @override
  Future<void> show(AppNotification notification) async {
    if (!_supported) return;
    await initialize();
    await _plugin.show(
      id: stableNotificationId(notification.id),
      title: notification.subject,
      body: notification.detail.isEmpty
          ? notification.subject
          : notification.detail,
      notificationDetails: _details,
      payload: notification.sourceKey ?? notification.id,
    );
  }

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    required String payload,
  }) async {
    if (!_supported) return;
    await initialize();
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: tz.TZDateTime.from(when, tz.local),
      notificationDetails: _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    if (!_supported) return;
    await _plugin.cancel(id: id);
  }

  @override
  Future<Set<int>> pendingIds() async {
    if (!_supported) return const {};
    final pending = await _plugin.pendingNotificationRequests();
    return {for (final item in pending) item.id};
  }

  @override
  String? takeLaunchPayload() {
    final payload = _launchPayload;
    _launchPayload = null;
    return payload;
  }
}
