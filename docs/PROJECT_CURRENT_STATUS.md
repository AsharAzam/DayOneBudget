# Project current status

Last documentation update: 10 December 2026.

Application version: `1.0.0+1`.
Database schema: 7.
Last recorded `flutter analyze`: no issues. Last recorded `flutter test`: 296 passed on 10 December 2026, after the rename to Day One Budget. That run does not include `integration_test/`. The password and PIN hash tests are in this count. The Android SQLCipher probe passed separately on 9 December 2026, before the rename: 1 integration test on SM A366B under the old application ID.

This file describes the repository as it is. Planned work is labeled **planned**. A screen that exists but depends on local mock data is **implemented locally**.

## Architecture that is actually in the tree

- App name: Day One Budget. Dart package: `day_one_budget`. Android application ID and iOS bundle ID: `com.dayonebudget.app`. The app was called FamilyBudget AI (`family_budget_ai`, `com.familybudget.family_budget_ai`) until 10 December 2026.
- Flutter and Dart. Entry: `lib/main.dart` → `AppBootstrap` → `DayOneBudgetApp`.
- Riverpod providers in `lib/app/providers.dart`.
- GoRouter in `lib/app/router/app_router.dart`. Paths in `lib/app/router/route_paths.dart`. Redirects in `lib/app/router/route_guard.dart`.
- Feature folders under `lib/features/`.
- Household books live in `MockHouseholdStore` (`lib/core/mock/mock_household_store.dart`) and are persisted by `HouseholdDatabase` (`lib/core/storage/household_database.dart`) through `openPersistentStore` (`lib/app/persistent_store.dart`).
- Development config does not call the network: `AppConfig.useMockData` is true (`lib/core/config/app_config.dart`). `RemoteAuthRepository`, `RemoteAiRepository`, and `ApiClient` exist for a future API.
- SQLCipher is compiled in for Android, iOS, and macOS only (`sqlCipherSupported` in `lib/core/storage/sqlcipher_io.dart`). Windows and Linux open plaintext SQLite through `sqflite_common_ffi`.
- The running app overrides `dbKeyStoreProvider` with `SecureDbKeyStore` in `AppBootstrap`. The provider default is `MemoryDbKeyStore`, which tests use.

Bottom navigation is permission-based and capped at four feature tabs plus More (`AppShell`). Home is always present. Salary, approvals, requests, scan, and inventory are added only when the session allows them and only until four feature tabs exist. Everything else is on More.

## Module status

### 1. Authentication and account management

**Status:** implemented locally.

`MockAuthRepository` registers, signs in, verifies email, and resets passwords against digests in the local store. New passwords are Argon2id (`PasswordHasher`): 19 MiB, 2 iterations, parallelism 1, a unique 16-byte salt, and the parameters stored in `passwordDigest`. An older `SecretHash` password still signs in and is rewritten to Argon2id on that success. A failed save keeps the old digest. Password reset writes Argon2id. The session token stays in `SecureTokenStore` under `auth_token`, and its digest stays `SecretHash`. Remembered email uses `remembered_email`. SQLite does not store the raw token or the raw password.

Household PINs stay a separate 4-digit unlock. New PINs are `pin1` (HMAC-SHA256 and a unique salt) in `pin_digest`. A correct legacy PIN is rewritten to `pin1`. Schema version stays 7.

Screens: splash, welcome, sign-in, sign-up, forgot password, verify email (`lib/features/auth/presentation/auth_screens.dart`).

Tests: `test/auth_flow_test.dart`, `test/password_hash_test.dart`, `test/route_guard_test.dart`.

### 2. Household creation and joining

**Status:** implemented locally.

`MockAuthRepository.createFamily` and `joinFamily` create or attach a household. Invite preview exists. Onboarding routes: `/family`, `/family/create`, `/family/join`, `/family/salary`, `/family/invite`.

Tests: `test/household_onboarding_test.dart`, `test/household_isolation_test.dart`.

**Limitation:** invite and join are local. There is no server household directory.

### 3. Members and permissions

**Status:** implemented.

`FamilyPermissions` holds the flags. `PermissionPolicy` enforces them. Approval is only for an earner who also has `canApproveRequests`. A household member cannot keep that flag (`sanitizedFor`).

Presets: `earnerAdmin`, `earnerPlanner`, `householdStandard`, `householdLimited`, `none`.

Screen: `PermissionsScreen` at `/permissions`, visible from More when `canManageMemberPermissions` is true.

Member switch uses `/continue` and `/continue/:memberId` with a PIN (`RoleSelectScreen`, `MemberPinScreen`).

Tests: `test/reconciliation_permissions_test.dart`, `test/route_guard_test.dart`.

### 4. Salary setup and independent cycles

**Status:** implemented.

Each earner has `EarnerSalaryConfig` with currency, expected amount, salary day or anchor, and `SalaryFrequency` (`monthly`, `weekly`, `biweekly`). Cycle ids are `household:earner:yyyy-MM-dd` for monthly cycles and include the frequency name otherwise (`EarnerCycleCalculator`).

Screens: `SalarySetupScreen`, `SalarySettingsScreen` (`/settings/salary`), `EarnerCyclesScreen` (`/salary/earners`), `SalaryPlannerScreen` (`/salary`).

Repositories: `SalarySettingsRepository`, `IndependentSalaryRepository`, `SalaryPlannerRepository`.

Tests: `test/independent_cycles_test.dart`, `test/salary_cycle_test.dart`, `test/salary_cycle_earners_test.dart`, `test/salary_frequency_test.dart`, `test/salary_settings_frequency_test.dart`, `test/salary_cycle_workflow_test.dart`, `test/dashboard_earner_cycles_test.dart`.

### 5. Salary payments and snapshots

**Status:** implemented.

`SalaryPayment` records a confirmed amount on a date. Confirming salary requires an earner with `canEditSalaryPlan`. A payment in another currency than the household currency is rejected. Duplicate payment detection exists.

`earner_salary_cycles.frozen_at` and `cycle_recurring_snapshots` store a frozen cycle. `HouseholdDatabase` does not recalculate stored cycle ids. If `frozenAt` is already set, confirming salary does not replace that cycle row.

Screens: `SalaryConfirmationCard`, `SalaryConfirmationSheet`, `SalaryPaymentHistoryScreen` (`/salary/history`).

Tests: `test/salary_confirmation_test.dart`, `test/salary_cycle_workflow_test.dart`.

### 6. Household financial ledger

**Status:** implemented.

`HouseholdCashFlow` in `lib/features/salary_planner/domain/earner_cycle.dart` is the household view for a date range. `IndependentSalaryRepository` builds it. The class comment states it is not a sum of earner flexible balances.

The home dashboard (`HouseholdDashboard`) shows confirmed income, cash out, outstanding reservations plus unpaid commitments, closing balance, and available money. A null opening balance is shown as unknown, not as zero.

Rules: [FINANCIAL_BUSINESS_RULES.md](FINANCIAL_BUSINESS_RULES.md).

Tests: `test/household_rules_test.dart`, `test/expense_reconciliation_test.dart`, `test/dashboard_earner_cycles_test.dart`.

### 7. Expenses and categories

**Status:** implemented.

Actual expenses are `ActualExpense` records at household level, with category, date, currency, and optional links to an allocation or scheduled purchase. Recording requires `canManageExpenses`.

Screens: `ExpenseHistoryScreen` (`/salary/expenses`), `AddExpenseScreen` (`/salary/expenses/new` and `/salary/expenses/:expenseId`). Categories live in `lib/core/domain/expense_category.dart`.

Tests: `test/actual_expense_test.dart`, `test/expense_reconciliation_test.dart`.

### 8. Recurring templates and occurrences

**Status:** implemented.

`RecurringExpenseRepository` owns templates and occurrences. An occurrence counts as a commitment only when it is unpaid, not cancelled, and not flagged `needsReview` (`RecurringOccurrence.countsAsCommitment`). Paying links the occurrence to an expense id and then it is no longer a commitment.

Screens: `RecurringExpensesScreen` (`/expenses/recurring`), `RecurringExpenseFormScreen`, `RecurringOccurrencesScreen`.

Tests: `test/recurring_expenses_test.dart`, `test/recurring_expense_hardening_test.dart`, `test/recurring_integrity_test.dart`.

### 9. History revisions and reconciliation

**Status:** implemented.

Schema versions 5 and 6 added `recurring_template_revisions` and occurrence review windows. Startup reconciliation runs after the database opens (`openPersistentStore` calls `reconcileRestoredBooks`). A reconciliation failure is logged and does not block startup.

Tests: `test/recurring_history_test.dart`, `test/startup_reconciliation_test.dart`, `test/reconciliation_permissions_test.dart`.

### 10. Savings and other income

**Status:** implemented, with a narrow savings model.

`OtherIncome` has a received status and a received date. Only received income inside the selected range and currency enters confirmed cash. Expected income stays out.

`recordSavings` writes one `SavingsContribution` per legacy household cycle id and mirrors `savingsByCycle`. The new row stores the household currency. `cashFlow` adds a contribution only when that code is missing or matches the household currency. A different code stays on the record and is not converted. Rows loaded from `savings_contributions` have no currency column, so they still count as household currency. Savings goals, target dates, and progress tracking are **planned**. The savings control requires `canEditSalaryPlan`. Other income requires `canManageOtherIncome`.

Screen: `OtherIncomeScreen` (`/salary/income`).

### 11. Purchase plans and installments

**Status:** implemented as scheduled purchases and allocations, not as a general loan ledger.

`PurchaseSchedulerRepository` and `ScheduledPurchase` cover planned purchases (`/schedule`, `/salary/purchases`, `/salary/purchases/:purchaseId`). Unused estimated amounts inside the cash-flow range stay in `outstandingReservations`. Linked actual expenses reduce that remainder. Allocations work the same way.

There is no separate installment-loan product. Installment language in the planner maps to these remaining estimates.

Tests: `test/reports_purchases_test.dart`, `test/salary_planner_allocation_test.dart`.

### 12. Requests and approvals

**Status:** implemented locally.

Requests: `RequestsRepository`, `MyRequestsScreen`, `RequestFormScreen`, `RequestDetailScreen` (`/requests`, `/requests/new`).
Approvals: `ApprovalsRepository`, `HouseholdRequestsInboxScreen`, `ApprovalDetailScreen`, `ApprovalHistoryScreen` (`/approvals`, `/approvals/history`).

Submit requires `canSubmitRequests`. Decide requires earner plus `canApproveRequests`.

Tests: `test/approval_actions_test.dart`.

### 13. Notifications and local reminders

**Status:** implemented on device for local notifications.

`NotificationsRepository`, `NotificationsScreen` (`/notifications`), `DeviceReminderScheduler`, and `FlutterLocalNotificationPort`. Preferences are in `notification_preferences` (schema 7): due soon, overdue, request updates.

Tests: `test/notifications_foundation_test.dart`, `test/device_reminder_test.dart`.

Remote push is **planned**.

### 14. Offline persistence

**Status:** implemented.

`openHouseholdBooks` opens SQLite, loads the household, and attaches later writes. A first empty file is seeded once. A `.recovery-blocked` marker stops a later launch from seeding over a failed recovery.

Tests: `test/sqlite_persistence_test.dart`, `test/offline_persistence_test.dart`, `test/household_database_reopen_test.dart`.

### 15. Local backup and restore

**Status:** implemented.

`lib/core/storage/household_backup.dart` and `lib/features/backup/presentation/backup_screen.dart` (`/settings/backup`). Plaintext schema 7 backups remain restorable. When the live database is encrypted, export wraps the snapshot in FBA1 and asks for a passphrase.

Restore validates before swapping the live file. A safety copy supports rollback. The verification reopen does not delete safety files early.

Tests: `test/household_backup_test.dart`, `test/backup_envelope_roundtrip_test.dart`.

### 16. Database encryption

**Status:** implemented. Android SQLCipher was verified on a physical phone on 9 December 2026. iOS and macOS were not available on this host.

See [SECURITY_AND_DATA_ARCHITECTURE.md](SECURITY_AND_DATA_ARCHITECTURE.md).

### 17. Settings and navigation

**Status:** implemented.

More screen links, filtered by permission, to scan, inventory, schedule, notifications, assistant, language, backup, licenses, purchase history, expenses, recurring expenses, earner cycles, other income, reports, salary settings, and permissions. Theme toggle and sign-out live here.

Language: `LanguageSettingsScreen` (`/language`).
Licenses: `LicensesScreen` (`/settings/licenses`), including the SQLCipher notice.
Reports: `ReportsScreen` (`/salary/reports`) via `ReportsRepository`.

Tests: `test/back_navigation_test.dart`, `test/components_test.dart`.

## Other modules present in code

| Module | Status |
|---|---|
| Smart Scan (`lib/features/smart_scan/`) | Implemented as a local capture and request flow. Routes under `/scan`. It does not call a vision model while mock data is on. Tests: `test/smart_scan_flow_test.dart` |
| AI assistant (`lib/features/ai_assistant/`) | Partial. `AiAssistantScreen` at `/assistant` uses `MockAiRepository` and `AiReplyComposer`, a keyword reply. `RemoteAiRepository` posts to `ApiEndpoints.aiAssist` only when mock data is off |
| Inventory (`lib/features/household_inventory/`) | Implemented locally at `/inventory` |
| Activity | `ActivityScreen` at `/salary/activity` |

## Schema history

`upgradeHouseholdSchema` in `household_database.dart`:

| Version | Change |
|---|---|
| 1 | Base household, salary, expense, ledger tables |
| 2 | `household_members`, `ledger_records` |
| 3 | Recurring template `archived` and `note` |
| 4 | Occurrence `status` |
| 5 | `needs_review` and `recurring_template_revisions` |
| 6 | Revision note and preferred earner; occurrence review window |
| 7 | `notification_preferences`. Encryption is not a schema change |

## Known limitations

- Windows and Linux tests do not prove SQLCipher. Those platforms stay plaintext.
- Android SQLCipher was verified on SM A366B (`RFCYA096ESK`, Android 17) by `integration_test/sqlcipher_device_test.dart` on 9 December 2026. The probe file is `sqlcipher_probe.db`. It is not `family_budget.db`, and the probe does not write `db_device_key` or `db_encryption_enabled`.
- That probe closes and reopens the encrypted file in the same process. An operating-system process restart of the same file, and the Backup screen toggle, were not part of the run.
- iOS and macOS encryption are not verified. This Windows host has no iOS or macOS target.
- A 4-digit PIN stored as `pin1` can still be searched from a copied database. There is no PIN attempt limit.
- Session token digests still use `SecretHash`. The token itself is random and stays in secure storage.
- Cloud sync, remote notifications, and model-backed AI are not the running path.
- Savings goals and financial runway are not implemented.
- Savings currency is filtered in memory. The schema is still 7, so a reload does not keep a foreign currency code on a savings row. `recordSavings` only writes the household currency.
- `file_picker` 8.3.7 pins compileSdk 34. `android/build.gradle.kts` raises library modules to 36 so the Android build can satisfy `flutter_plugin_android_lifecycle`.

## Device verification still open

iOS and macOS still need the same probe when a host exists:

```text
flutter test integration_test/sqlcipher_device_test.dart -d <device-id>
```

Android completed that command on SM A366B on 9 December 2026. The probe passed after `sqlcipher_export` was taught to copy `user_version`. Before that fix, an encrypted backup was rejected as schema 0.
