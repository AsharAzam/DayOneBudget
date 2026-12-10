import 'dart:developer' as developer;
import 'dart:io';

import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/backup_exception.dart';
import 'package:day_one_budget/core/storage/database_recovery.dart';
import 'package:day_one_budget/core/storage/db_key_store.dart';
import 'package:day_one_budget/core/storage/encryption_files.dart';
import 'package:day_one_budget/core/storage/household_database.dart';
import 'package:day_one_budget/features/notifications/data/notifications_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/recurring_expense_repository.dart';

/// A household store whose writes are copied into one SQLite file.
class OpenedHouseholdBooks {
  OpenedHouseholdBooks(this.store, this.database);

  final MockHouseholdStore store;
  final HouseholdDatabase database;
}

/// Opens the SQLite file, restores saved books, and attaches later writes.
///
/// An empty file is seeded once and saved. A later launch only loads that
/// file, so the demo household is not created again.
Future<OpenedHouseholdBooks> openHouseholdBooks({
  String? filePath,
  DateTime Function()? clock,
  DbKeyStore? keys,
}) async {
  final path = filePath ?? await HouseholdDatabase.defaultFilePath();
  await deleteStagingFiles(File(path).parent.path);
  final database = await HouseholdDatabase.open(path, keys: keys);
  final store = MockHouseholdStore(clock: clock);
  final blocked = File('$path$recoveryBlockedSuffix');
  if (await database.hasHouseholds()) {
    if (await blocked.exists()) await blocked.delete();
    await database.loadInto(store);
  } else if (await blocked.exists()) {
    await database.close();
    throw BackupException(emptyRecoveryMessage);
  } else {
    await database.saveStore(store);
  }
  store.writeBooks = () => database.saveStore(store);
  store.closeBooks = database.close;
  store.snapshotBooks = database.snapshotTo;
  store.exportPlainBooks =
      database.encrypted ? database.exportPlainSnapshot : database.snapshotTo;
  store.checkpointBooks = database.checkpoint;
  store.checkpointFullBooks = database.checkpointFull;
  store.readIdentityBooks = database.readIdentity;
  store.databasePath = path;
  store.databaseEncrypted = database.encrypted;
  return OpenedHouseholdBooks(store, database);
}

/// Startup entry used by the app shell. The database stays attached to [store].
///
/// Reconciliation runs only after the file has been opened and the ledgers
/// restored. A failure is logged and the app still starts, so the next launch
/// can try again. There is no completion flag.
Future<MockHouseholdStore> openPersistentStore({
  String? filePath,
  DateTime Function()? clock,
  Future<OpenedHouseholdBooks> Function()? open,
  Future<void> Function(MockHouseholdStore store)? reconcile,
  DbKeyStore? keys,
}) async {
  final opened = await (open ??
      () => openHouseholdBooks(
            filePath: filePath,
            clock: clock,
            keys: keys,
          ))();
  try {
    await (reconcile ?? reconcileRestoredBooks)(opened.store);
  } catch (error, stackTrace) {
    developer.log(
      'Recurring history reconciliation failed after the books were restored',
      name: 'day_one_budget.reconcile',
      error: error,
      stackTrace: stackTrace,
    );
  }
  try {
    await refreshRestoredReminders(opened.store);
  } catch (error, stackTrace) {
    developer.log(
      'Recurring reminders failed after the books were restored',
      name: 'day_one_budget.notifications',
      error: error,
      stackTrace: stackTrace,
    );
  }
  return opened.store;
}

/// Creates missing recurring reminders for every restored household.
///
/// One household's failure is logged and does not stop the others. Nothing is
/// marked complete, so the next launch can try again.
Future<void> refreshRestoredReminders(MockHouseholdStore store) async {
  final repo = MockNotificationsRepository(store);
  final households = [store.household, ...store.extraHouseholds.values];
  for (final profile in households) {
    try {
      final created = await repo.refreshRecurringReminders(
        householdId: profile.id,
      );
      developer.log(
        'Recurring reminders for ${profile.id}: created $created',
        name: 'day_one_budget.notifications',
      );
    } catch (error, stackTrace) {
      developer.log(
        'Recurring reminders failed for ${profile.id}',
        name: 'day_one_budget.notifications',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }
}

/// Reconciles every restored household. Member permissions are not consulted.
Future<void> reconcileRestoredBooks(MockHouseholdStore store) async {
  final repo = RecurringExpenseRepository(store);
  final households = [store.household, ...store.extraHouseholds.values];
  for (final profile in households) {
    try {
      final result = await repo.reconcileHistory(householdId: profile.id);
      developer.log(
        'Reconciled recurring history for ${profile.id}: '
        'corrected ${result.corrected}, '
        'preserved ${result.preserved}, '
        'marked for review ${result.markedForReview}',
        name: 'day_one_budget.reconcile',
      );
    } catch (error, stackTrace) {
      developer.log(
        'Recurring history reconciliation failed for ${profile.id}',
        name: 'day_one_budget.reconcile',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }
}
