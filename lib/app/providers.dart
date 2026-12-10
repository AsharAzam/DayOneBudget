import 'package:day_one_budget/core/config/app_config.dart';
import 'package:day_one_budget/core/storage/db_key_store.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/network/api_client.dart';
import 'package:day_one_budget/core/storage/secure_token_store.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/ai_assistant/data/ai_repository.dart';
import 'package:day_one_budget/features/auth/data/auth_repository.dart';
import 'package:day_one_budget/features/approvals/data/approvals_repository.dart';
import 'package:day_one_budget/features/family_permissions/data/permissions_repository.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/household_inventory/data/inventory_repository.dart';
import 'package:day_one_budget/features/household_requests/data/requests_repository.dart';
import 'package:day_one_budget/features/notifications/data/device_reminder_scheduler.dart';
import 'package:day_one_budget/features/notifications/data/local_notification_port.dart';
import 'package:day_one_budget/features/notifications/data/notifications_repository.dart';
import 'package:day_one_budget/features/purchase_scheduler/data/purchase_scheduler_repository.dart';
import 'package:day_one_budget/features/reports/data/reports_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/actual_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/independent_salary_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/recurring_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_settings_repository.dart';
import 'package:day_one_budget/features/session/data/session_repository.dart';
import 'package:day_one_budget/features/smart_scan/data/smart_scan_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class HouseholdEpoch extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final householdEpochProvider =
    NotifierProvider<HouseholdEpoch, int>(HouseholdEpoch.new);

final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.development);

/// Reopens the household file and rebuilds repository state.
///
/// The argument is a short notice shown after the books load.
final appReloadProvider =
    Provider<Future<void> Function(String? notice)>((ref) => (_) async {});

/// Shown once after a restore reloads the household.
final startupNoticeProvider = Provider<String?>((ref) => null);

final mockStoreProvider =
    Provider<MockHouseholdStore>((ref) => MockHouseholdStore());

/// Production replaces this with the keystore-backed store.
final dbKeyStoreProvider = Provider<DbKeyStore>((ref) => MemoryDbKeyStore());

final tokenStoreProvider = Provider<TokenStore>(
  (ref) => SecureTokenStore(const FlutterSecureStorage()),
);

final apiClientProvider = Provider<ApiClient>((ref) {
  final config = ref.watch(appConfigProvider);
  return ApiClient.create(
    baseUrl: config.apiBaseUrl,
    tokens: ref.watch(tokenStoreProvider),
  );
});

final directoryProvider = Provider<List<HouseholdMember>>((ref) {
  ref.watch(householdEpochProvider);
  return [...ref.watch(mockStoreProvider).members];
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  final store = ref.watch(mockStoreProvider);
  final tokens = ref.watch(tokenStoreProvider);
  final client = ref.watch(apiClientProvider);
  if (config.useMockData) return MockAuthRepository(store, tokens);
  return RemoteAuthRepository(client, tokens);
});

final sessionRepositoryProvider = Provider<SessionRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  final tokens = ref.watch(tokenStoreProvider);
  final store = ref.watch(mockStoreProvider);
  final client = ref.watch(apiClientProvider);
  if (config.useMockData) return MockSessionRepository(store, tokens);
  return RemoteSessionRepository(client, tokens);
});

final actualExpenseRepositoryProvider =
    Provider<ActualExpenseRepository>((ref) {
  return MockActualExpenseRepository(ref.watch(mockStoreProvider));
});

final localNotificationPortProvider = Provider<LocalNotificationPort>(
  (ref) => const NoopLocalNotificationPort(),
);

final deviceReminderSchedulerProvider = Provider<DeviceReminderScheduler>(
  (ref) {
    return DeviceReminderScheduler(
      store: ref.watch(mockStoreProvider),
      port: ref.watch(localNotificationPortProvider),
    );
  },
  dependencies: [mockStoreProvider, localNotificationPortProvider],
);

final recurringExpenseRepositoryProvider = Provider<RecurringExpenseRepository>(
  (ref) {
    final scheduler = ref.watch(deviceReminderSchedulerProvider);
    return RecurringExpenseRepository(
      ref.watch(mockStoreProvider),
      onCommitted: scheduler.syncAll,
    );
  },
  dependencies: [mockStoreProvider, deviceReminderSchedulerProvider],
);

final independentSalaryRepositoryProvider =
    Provider<IndependentSalaryRepository>((ref) {
  return MockIndependentSalaryRepository(ref.watch(mockStoreProvider));
});

final reportsRepositoryProvider = Provider<ReportsRepository>((ref) {
  final store = ref.watch(mockStoreProvider);
  return MockReportsRepository(store, MockSalaryPlannerRepository(store));
});

final salaryPlannerRepositoryProvider =
    Provider<SalaryPlannerRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  final store = ref.watch(mockStoreProvider);
  final client = ref.watch(apiClientProvider);
  if (config.useMockData) return MockSalaryPlannerRepository(store);
  return RemoteSalaryPlannerRepository(client, config.householdId);
});

final salarySettingsRepositoryProvider =
    Provider<SalarySettingsRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  final store = ref.watch(mockStoreProvider);
  final client = ref.watch(apiClientProvider);
  if (config.useMockData) return MockSalarySettingsRepository(store);
  return RemoteSalarySettingsRepository(client, config.householdId);
});

final requestsRepositoryProvider = Provider<RequestsRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  final store = ref.watch(mockStoreProvider);
  final client = ref.watch(apiClientProvider);
  if (config.useMockData) return MockRequestsRepository(store);
  return RemoteRequestsRepository(client, config.householdId);
});

final approvalsRepositoryProvider = Provider<ApprovalsRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  final store = ref.watch(mockStoreProvider);
  final client = ref.watch(apiClientProvider);
  if (config.useMockData) return MockApprovalsRepository(store);
  return RemoteApprovalsRepository(client, config.householdId);
});

final inventoryRepositoryProvider = Provider<InventoryRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  final store = ref.watch(mockStoreProvider);
  final client = ref.watch(apiClientProvider);
  if (config.useMockData) return MockInventoryRepository(store);
  return RemoteInventoryRepository(client, config.householdId);
});

final purchaseSchedulerRepositoryProvider =
    Provider<PurchaseSchedulerRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  final store = ref.watch(mockStoreProvider);
  final client = ref.watch(apiClientProvider);
  if (config.useMockData) return MockPurchaseSchedulerRepository(store);
  return RemotePurchaseSchedulerRepository(client, config.householdId);
});

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) {
    final config = ref.watch(appConfigProvider);
    final store = ref.watch(mockStoreProvider);
    final client = ref.watch(apiClientProvider);
    if (config.useMockData) {
      final scheduler = ref.watch(deviceReminderSchedulerProvider);
      return MockNotificationsRepository(
        store,
        localNotifications: ref.watch(localNotificationPortProvider),
        onPreferenceSaved: scheduler.syncAll,
      );
    }
    return RemoteNotificationsRepository(client, config.householdId);
  },
  dependencies: [
    mockStoreProvider,
    localNotificationPortProvider,
    deviceReminderSchedulerProvider,
    appConfigProvider,
    apiClientProvider,
  ],
);

final permissionsRepositoryProvider = Provider<PermissionsRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  final store = ref.watch(mockStoreProvider);
  final client = ref.watch(apiClientProvider);
  if (config.useMockData) return MockPermissionsRepository(store);
  return RemotePermissionsRepository(client, config.householdId);
});

final smartScanRepositoryProvider = Provider<SmartScanRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  final store = ref.watch(mockStoreProvider);
  final client = ref.watch(apiClientProvider);
  final requests = ref.watch(requestsRepositoryProvider);
  if (config.useMockData) return MockSmartScanRepository(store);
  return RemoteSmartScanRepository(client, requests);
});

final aiRepositoryProvider = Provider<AiRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  final client = ref.watch(apiClientProvider);
  if (config.useMockData) return MockAiRepository();
  return RemoteAiRepository(client);
});
