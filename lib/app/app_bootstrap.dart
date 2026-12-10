import 'package:day_one_budget/app/day_one_budget_app.dart';
import 'package:day_one_budget/app/persistent_store.dart';
import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/backup_exception.dart';
import 'package:day_one_budget/core/storage/db_key_store.dart';
import 'package:day_one_budget/features/notifications/data/flutter_local_notification_port.dart';
import 'package:day_one_budget/features/notifications/data/local_notification_port.dart';
import 'package:day_one_budget/features/notifications/presentation/reminder_host.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Restores the SQLite books before the router is shown.
class AppBootstrap extends StatefulWidget {
  const AppBootstrap({super.key, this.openStore, this.notificationPort});

  /// Test hook. Production opens the app database.
  final Future<MockHouseholdStore> Function()? openStore;

  /// Test hook. Production uses the device notification plugin.
  final LocalNotificationPort? notificationPort;

  @override
  State<AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<AppBootstrap> {
  MockHouseholdStore? _store;
  Object? _error;
  String? _notice;
  var _opening = false;
  LocalNotificationPort? _port;
  final DbKeyStore _keys = SecureDbKeyStore();

  LocalNotificationPort get _notifications =>
      widget.notificationPort ?? (_port ??= FlutterLocalNotificationPort());

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    if (_opening) return;
    _opening = true;
    try {
      final store =
          await (widget.openStore ?? () => openPersistentStore(keys: _keys))();
      if (!mounted) return;
      setState(() {
        _store = store;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _store = null;
        _error = error;
      });
    } finally {
      _opening = false;
    }
  }

  void _retry() {
    setState(() {
      _store = null;
      _error = null;
    });
    _restore();
  }

  Future<void> _reload(String? notice) async {
    final current = _store;
    try {
      await current?.closeBooks?.call();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _store = null;
      _error = null;
      _notice = notice;
      _opening = false;
    });
    await _restore();
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    if (store != null) {
      return ProviderScope(
        overrides: [
          mockStoreProvider.overrideWithValue(store),
          dbKeyStoreProvider.overrideWithValue(_keys),
          localNotificationPortProvider.overrideWithValue(_notifications),
          appReloadProvider.overrideWithValue(_reload),
          startupNoticeProvider.overrideWithValue(_notice),
        ],
        child: const ReminderHost(child: DayOneBudgetApp()),
      );
    }
    final failed = _error != null;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: failed
              ? Column(
                  key: const Key('household-load-error'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('The household could not be restored.'),
                    if (_error is BackupException) ...[
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Text(
                          (_error! as BackupException).message,
                          key: const Key('household-load-detail'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: _retry,
                      child: const Text('Try again'),
                    ),
                  ],
                )
              : const Column(
                  key: Key('household-loading'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Loading household'),
                  ],
                ),
        ),
      ),
    );
  }
}
