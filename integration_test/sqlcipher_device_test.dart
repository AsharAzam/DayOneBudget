import 'dart:convert';
import 'dart:io';

import 'package:day_one_budget/app/persistent_store.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/backup_envelope.dart';
import 'package:day_one_budget/core/storage/db_key_store.dart';
import 'package:day_one_budget/core/storage/encryption_files.dart';
import 'package:day_one_budget/core/storage/encryption_migration.dart';
import 'package:day_one_budget/core/storage/household_backup.dart';
import 'package:day_one_budget/core/storage/household_database.dart';
import 'package:day_one_budget/core/storage/sqlcipher_io.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite/sqflite.dart';

/// Real SQLCipher checks. This file is not part of the Windows unit suite.
///
/// The file is `sqlcipher_probe.db`, not the household database the app uses.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'SQLCipher keeps schema 7, household records, and encrypted backups',
    (tester) async {
      await tester.runAsync(() async {
        if (!sqlCipherSupported) {
          fail('SQLCipher is not supported on this device.');
        }
        final directory = await getDatabasesPath();
        final path = '$directory${Platform.pathSeparator}sqlcipher_probe.db';
        await _deleteProbe(path);

        final books = await openHouseholdBooks(
          filePath: path,
          clock: () => DateTime(2026, 12, 8),
        );
        final store = books.store;
        final cycleId = store.currentCycle().id;
        final householdId = store.household.id;
        final ledger = store.activeLedger;
        ledger.salaryPayments.add(SalaryPayment(
          id: 'probe-salary',
          householdId: householdId,
          salaryCycleId: cycleId,
          amount: 88001,
          currencyCode: 'PKR',
          receivedDate: DateTime(2026, 12, 7),
          status: SalaryPaymentStatus.confirmed,
          earnerMemberId: 'amina',
          earnerName: 'Amina Qureshi',
        ));
        ledger.actualExpenses.add(ActualExpense(
          id: 'probe-expense',
          householdId: householdId,
          salaryCycleId: cycleId,
          title: 'Probe groceries',
          category: ExpenseCategory.groceries,
          amount: 88002,
          currencyCode: 'PKR',
          expenseDate: DateTime(2026, 12, 8),
          paymentMethod: ExpensePaymentMethod.cash,
          createdByMemberId: 'amina',
          createdAt: DateTime(2026, 12, 8),
          updatedAt: DateTime(2026, 12, 8),
        ));
        ledger.savingsContributions.add(SavingsContribution(
          id: 'probe-savings',
          householdId: householdId,
          amount: 88003,
          date: DateTime(2026, 12, 8),
          cycleId: cycleId,
          currencyCode: 'PKR',
        ));
        await store.writeBooks!();
        final occurrenceCount = await _expectRecords(books.database);

        final keys = MemoryDbKeyStore();
        await migrateToEncrypted(store: store, keys: keys);
        expect(await keys.isEncryptionEnabled(), isTrue);
        expect(await fileStartsWithSqliteHeader(path), isFalse);
        expect(
          await fileStartsWithSqliteHeader('$path$plainKeptSuffix'),
          isTrue,
        );

        final first = await openHouseholdBooks(
          filePath: path,
          clock: () => DateTime(2026, 12, 8),
          keys: keys,
        );
        expect(first.store.databaseEncrypted, isTrue);
        expect(first.database.encrypted, isTrue);
        expect(await _expectRecords(first.database), occurrenceCount);
        final integrity = await first.database.rawQuery('PRAGMA integrity_check');
        expect(integrity.single.values.single, 'ok');
        final version = await first.database.rawQuery('PRAGMA user_version');
        expect(version.single.values.single, 7);
        expect(File('$path$plainKeptSuffix').existsSync(), isTrue);
        expect(File('$path$deferPlainDeleteSuffix').existsSync(), isFalse);
        await first.store.closeBooks!();

        final second = await openHouseholdBooks(
          filePath: path,
          clock: () => DateTime(2026, 12, 8),
          keys: keys,
        );
        expect(second.database.encrypted, isTrue);
        expect(await _expectRecords(second.database), occurrenceCount);
        expect(File('$path$plainKeptSuffix').existsSync(), isFalse);
        second.store.activeLedger.savingsContributions.add(SavingsContribution(
          id: 'probe-write',
          householdId: second.store.household.id,
          amount: 77,
          date: DateTime(2026, 12, 8),
          currencyCode: 'PKR',
        ));
        await second.store.writeBooks!();
        await second.store.closeBooks!();

        final written = await openHouseholdBooks(
          filePath: path,
          clock: () => DateTime(2026, 12, 8),
          keys: keys,
        );
        expect(await _expectRecords(written.database), occurrenceCount);
        final extra = await written.database.rawQuery(
          'SELECT amount FROM savings_contributions WHERE id = ?',
          ['probe-write'],
        );
        expect(extra.single['amount'], 77);

        const passphrase = 'DeviceProbe-88004';
        final backup = '$directory${Platform.pathSeparator}sqlcipher_probe.fba1';
        final report = await exportHouseholdBackup(
          store: written.store,
          destination: backup,
          passphrase: passphrase,
          createdAt: DateTime.utc(2026, 12, 9, 12),
        );
        expect(report.schemaVersion, 7);
        expect(report.integrity, 'ok');
        expect(await identifyBackupFile(backup), BackupFileKind.envelope);
        await written.store.checkpointFullBooks!();
        final liveBefore = await File(path).readAsBytes();

        await _expectRestoreLeavesLive(
          store: written.store,
          keys: keys,
          path: path,
          backupPath: '$backup.missing',
          passphrase: passphrase,
          before: liveBefore,
        );
        await File('$backup.short').writeAsBytes([0x46, 0x42, 0x41, 0x31, 1]);
        await _expectRestoreLeavesLive(
          store: written.store,
          keys: keys,
          path: path,
          backupPath: '$backup.short',
          passphrase: passphrase,
          before: liveBefore,
        );
        await File('$backup.version').writeAsBytes([
          0x46, 0x42, 0x41, 0x31, // FBA1
          9,
          ...List<int>.filled(16 + 12 + 16 + 8, 3),
        ]);
        await _expectRestoreLeavesLive(
          store: written.store,
          keys: keys,
          path: path,
          backupPath: '$backup.version',
          passphrase: passphrase,
          before: liveBefore,
        );
        await _expectRestoreLeavesLive(
          store: written.store,
          keys: keys,
          path: path,
          backupPath: backup,
          passphrase: 'not-the-device-passphrase',
          before: liveBefore,
        );
        final damaged = List<int>.from(await File(backup).readAsBytes());
        damaged[damaged.length - 1] ^= 0x01;
        await File('$backup.damaged').writeAsBytes(damaged);
        await _expectRestoreLeavesLive(
          store: written.store,
          keys: keys,
          path: path,
          backupPath: '$backup.damaged',
          passphrase: passphrase,
          before: liveBefore,
        );
        expect(
          File('$directory${Platform.pathSeparator}restore$stagingSuffix')
              .existsSync(),
          isFalse,
        );
        expect(
          File('$directory${Platform.pathSeparator}backup$stagingSuffix')
              .existsSync(),
          isFalse,
        );

        await restoreEnvelopeBackup(
          store: written.store,
          keys: keys,
          backupPath: backup,
          passphrase: passphrase,
        );
        expect(
          File('$directory${Platform.pathSeparator}restore$stagingSuffix')
              .existsSync(),
          isFalse,
        );
        final restored = await openHouseholdBooks(
          filePath: path,
          clock: () => DateTime(2026, 12, 8),
          keys: keys,
        );
        expect(restored.database.encrypted, isTrue);
        expect(await _expectRecords(restored.database), occurrenceCount);
        final restoredWrite = await restored.database.rawQuery(
          'SELECT amount FROM savings_contributions WHERE id = ?',
          ['probe-write'],
        );
        expect(restoredWrite.single['amount'], 77);
        final restoredIntegrity =
            await restored.database.rawQuery('PRAGMA integrity_check');
        expect(restoredIntegrity.single.values.single, 'ok');
        await restored.store.checkpointFullBooks!();
        await restored.store.closeBooks!();

        final afterRestore = await File(path).readAsBytes();
        final wrong = MemoryDbKeyStore()
          ..enabled = true
          ..key = base64Encode(List<int>.filled(32, 7));
        await expectLater(
          HouseholdDatabase.open(path, keys: wrong),
          throwsA(isA<BackupException>()),
        );
        expect(await wrong.isEncryptionEnabled(), isTrue);
        expect(await File(path).readAsBytes(), afterRestore);
        await expectLater(
          HouseholdDatabase.open(path),
          throwsA(isA<BackupException>()),
        );
        expect(await File(path).readAsBytes(), afterRestore);

        Object? plaintextError;
        try {
          final plain =
              await openDatabase(path, readOnly: true, singleInstance: false);
          await plain.rawQuery('SELECT name FROM households');
          await plain.close();
        } catch (error) {
          plaintextError = error;
        }
        expect(plaintextError, isNotNull);
        expect(await File(path).readAsBytes(), afterRestore);
        expect(await keys.isEncryptionEnabled(), isTrue);
        expect(await keys.readDeviceKey(), isNotNull);

        await _deleteProbe(path);
        final backupFile = File(backup);
        if (await backupFile.exists()) await backupFile.delete();
        for (final suffix in ['.missing', '.short', '.version', '.damaged']) {
          final extra = File('$backup$suffix');
          if (await extra.exists()) await extra.delete();
        }
      });
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}

Future<void> _expectRestoreLeavesLive({
  required MockHouseholdStore store,
  required MemoryDbKeyStore keys,
  required String path,
  required String backupPath,
  required String passphrase,
  required List<int> before,
}) async {
  await expectLater(
    restoreEnvelopeBackup(
      store: store,
      keys: keys,
      backupPath: backupPath,
      passphrase: passphrase,
    ),
    throwsA(isA<BackupException>()),
  );
  expect(await File(path).readAsBytes(), before);
}

Future<int> _expectRecords(HouseholdDatabase database) async {
  final household = await database.rawQuery(
    'SELECT name, salary_amount FROM households WHERE name = ?',
    ['North House'],
  );
  expect(_whole(household.single['salary_amount']), 250000);
  final earner = await database.rawQuery(
    'SELECT expected_amount FROM earner_salary_configs WHERE member_id = ?',
    ['amina'],
  );
  expect(_whole(earner.single['expected_amount']), 250000);
  final members = await database.rawQuery(
    'SELECT COUNT(*) AS count FROM household_members',
  );
  expect(members.single['count'], 4);
  final rent = await database.rawQuery(
    'SELECT name, default_amount FROM recurring_templates WHERE id = ?',
    ['rent'],
  );
  expect(rent.single['name'], 'Rent');
  expect(_whole(rent.single['default_amount']), 80000);
  final templates = await database.rawQuery(
    'SELECT COUNT(*) AS count FROM recurring_templates',
  );
  expect(_whole(templates.single['count']), greaterThan(0));
  final occurrences = await database.rawQuery(
    'SELECT COUNT(*) AS count FROM recurring_occurrences',
  );
  final notifications = await database.rawQuery(
    "SELECT COUNT(*) AS count FROM ledger_records WHERE kind = 'notification'",
  );
  expect(_whole(notifications.single['count']), greaterThanOrEqualTo(2));
  final salary = await database.rawQuery(
    'SELECT amount, currency_code FROM salary_payments WHERE id = ?',
    ['probe-salary'],
  );
  expect(_whole(salary.single['amount']), 88001);
  expect(salary.single['currency_code'], 'PKR');
  final expense = await database.rawQuery(
    'SELECT amount, title FROM actual_expenses WHERE id = ?',
    ['probe-expense'],
  );
  expect(_whole(expense.single['amount']), 88002);
  expect(expense.single['title'], 'Probe groceries');
  final savings = await database.rawQuery(
    'SELECT amount FROM savings_contributions WHERE id = ?',
    ['probe-savings'],
  );
  expect(_whole(savings.single['amount']), 88003);
  return _whole(occurrences.single['count']);
}

int _whole(Object? value) => (value as num).toInt();

Future<void> _deleteProbe(String path) async {
  for (final suffix in [
    '',
    '-wal',
    '-shm',
    plainKeptSuffix,
    deferPlainDeleteSuffix,
    recoveredPlainSuffix,
    openAttemptSuffix,
    recoveryBlockedSuffix,
    '.failed-encrypted',
    '.encrypted-new',
    '.safety',
    '.incoming',
    '.replaced',
    stagingSuffix,
  ]) {
    final file = File('$path$suffix');
    if (await file.exists()) {
      try {
        await file.delete();
      } catch (_) {}
    }
  }
}
