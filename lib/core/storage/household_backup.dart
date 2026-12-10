import 'dart:convert';
import 'dart:io';

import 'package:day_one_budget/core/config/app_config.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/backup_envelope.dart';
import 'package:day_one_budget/core/storage/backup_exception.dart';
import 'package:day_one_budget/core/storage/encryption_files.dart';
import 'package:day_one_budget/core/storage/household_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

export 'package:day_one_budget/core/storage/backup_exception.dart';

/// What validation found in a backup file. The live database is not involved.
class BackupReport {
  const BackupReport({
    required this.schemaVersion,
    required this.households,
    required this.accounts,
    required this.members,
    required this.integrity,
    this.createdAt,
    this.appVersion,
  });

  final int schemaVersion;
  final int households;
  final int accounts;
  final int members;
  final String integrity;
  final String? createdAt;
  final String? appVersion;
}

/// Writes a consistent snapshot to [destination], then checks that copy.
///
/// The snapshot is taken with `VACUUM INTO` while ledger writes wait. Session
/// tokens and passwords are not added: the database already stores only
/// digests. Nothing is uploaded.
Future<BackupReport> exportHouseholdBackup({
  required MockHouseholdStore store,
  required String destination,
  String appVersion = AppConfig.version,
  DateTime? createdAt,
  String? passphrase,
}) async {
  final snapshot = passphrase == null
      ? store.snapshotBooks
      : (store.exportPlainBooks ?? store.snapshotBooks);
  final live = store.databasePath;
  if (snapshot == null || live == null) {
    throw BackupException('Backup is not available on this device.');
  }
  if (store.databaseEncrypted && (passphrase == null || passphrase.isEmpty)) {
    throw BackupException(
      'Enter a backup passphrase. It cannot be recovered later.',
    );
  }
  if (_sameFile(live, destination)) {
    throw BackupException(
      'Choose a different file from the current household.',
    );
  }
  final when = (createdAt ?? DateTime.now()).toUtc();
  if (passphrase == null) {
    await snapshot(destination);
    try {
      await _stamp(destination, when, appVersion);
      final report = await validateHouseholdBackup(destination);
      await _rememberBackup(store, destination, when);
      return report;
    } catch (error) {
      await _deleteIfExists(destination);
      if (error is BackupException) rethrow;
      throw BackupException('The backup could not be verified.');
    }
  }
  final staging =
      '${File(live).parent.path}${Platform.pathSeparator}backup$stagingSuffix';
  try {
    await snapshot(staging);
    await _stamp(staging, when, appVersion);
    final report = await validateHouseholdBackup(staging);
    await writeBackupEnvelope(
      sourcePath: staging,
      destinationPath: destination,
      passphrase: passphrase,
    );
    await _rememberBackup(store, destination, when);
    return report;
  } catch (error) {
    await _deleteIfExists(destination);
    if (error is BackupException) rethrow;
    throw BackupException('The backup could not be verified.');
  } finally {
    await _deleteIfExists(staging);
  }
}

Future<void> _rememberBackup(
  MockHouseholdStore store,
  String destination,
  DateTime when,
) async {
  store.lastBackupAt = when.toIso8601String();
  store.lastBackupLabel = File(destination).uri.pathSegments.last;
  try {
    await store.persist();
  } catch (_) {
    // The backup file is already valid. Remembering the time can wait.
  }
}

/// Checks [path] on a separate connection. Does not open or write the live file.
Future<BackupReport> validateHouseholdBackup(String path) async {
  final file = File(path);
  if (!await file.exists() || await file.length() == 0) {
    throw BackupException('This file is not a valid household backup.');
  }
  Database database;
  try {
    database = await HouseholdDatabase.openSecondary(path, readOnly: true);
  } catch (_) {
    throw BackupException('This file is not a valid household backup.');
  }
  try {
    try {
      final integrityRows = await database.rawQuery('PRAGMA integrity_check');
      final integrity = integrityRows
          .map((row) => '${row.values.first}')
          .where((value) => value.isNotEmpty)
          .join('\n');
      if (integrity != 'ok') {
        throw BackupException('This backup failed its integrity check.');
      }
      final versionRows = await database.rawQuery('PRAGMA user_version');
      final schemaVersion = versionRows.isEmpty
          ? 0
          : int.tryParse('${versionRows.first.values.first}') ?? 0;
      if (schemaVersion != HouseholdDatabase.schemaVersion) {
        throw BackupException(
          'This backup uses schema $schemaVersion. '
          'This version of Day One Budget restores schema ${HouseholdDatabase.schemaVersion}.',
        );
      }
      final present = await database.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final names = present.map((row) => row['name'] as String).toSet();
      for (final table in householdTableNames) {
        if (!names.contains(table)) {
          throw BackupException('This backup is missing household records.');
        }
      }
      final households = await database.query('households', columns: ['id']);
      final householdIds = households.map((row) => row['id'] as String).toSet();
      if (householdIds.isEmpty) {
        throw BackupException('This backup does not contain a household.');
      }
      final members = await database.query(
        'household_members',
        columns: ['household_id'],
      );
      for (final member in members) {
        final householdId = member['household_id'] as String?;
        if (householdId == null || !householdIds.contains(householdId)) {
          throw BackupException(
            'This backup has a member without a household.',
          );
        }
      }
      final accountRows = await database.query(
        'meta',
        where: 'key = ?',
        whereArgs: ['local_accounts'],
      );
      var accounts = 0;
      if (accountRows.isNotEmpty) {
        final decoded = jsonDecode(accountRows.first['value'] as String);
        if (decoded is! Map) {
          throw BackupException('This backup has unreadable account records.');
        }
        final list = decoded['accounts'];
        if (list is List) {
          accounts = list.length;
          for (final item in list) {
            if (item is! Map) {
              throw BackupException(
                  'This backup has unreadable account records.');
            }
            final family = item['family'];
            if (family is Map) {
              final householdId = family['householdId'];
              if (householdId is String &&
                  householdId.isNotEmpty &&
                  !householdIds.contains(householdId)) {
                throw BackupException(
                  'This backup links an account to a missing household.',
                );
              }
            }
          }
        }
      }
      final format = await _meta(database, HouseholdDatabase.backupFormatKey);
      if (format != null && format != HouseholdDatabase.backupFormat) {
        throw BackupException('This file is not a Day One Budget backup.');
      }
      return BackupReport(
        schemaVersion: schemaVersion,
        households: householdIds.length,
        accounts: accounts,
        members: members.length,
        integrity: integrity,
        createdAt: await _meta(database, HouseholdDatabase.backupCreatedKey),
        appVersion: await _meta(database, HouseholdDatabase.backupVersionKey),
      );
    } on BackupException {
      rethrow;
    } catch (_) {
      throw BackupException('This file is not a valid household backup.');
    }
  } finally {
    await database.close();
  }
}

/// Replaces the open household file with a validated backup.
///
/// Validation and a safety snapshot both finish before the live file is
/// renamed. [beforeReopen] runs after the swap and before the new file is
/// accepted; a throw there, or a failure to reopen, copies the safety
/// snapshot back.
Future<void> restoreHouseholdBackup({
  required MockHouseholdStore store,
  required String backupPath,
  Future<void> Function()? beforeReopen,
  bool alreadyValidated = false,
  Future<void> Function(String path)? reopen,
}) async {
  if (!alreadyValidated) {
    await validateHouseholdBackup(backupPath);
  }
  final path = store.databasePath;
  final snapshot = store.snapshotBooks;
  final close = store.closeBooks;
  if (path == null || snapshot == null || close == null) {
    throw BackupException('Backup is not available on this device.');
  }
  if (_sameFile(path, backupPath)) {
    throw BackupException(
      'Choose a backup file that is not the current household.',
    );
  }
  final safety = '$path.safety';
  await snapshot(safety);
  await store.checkpointBooks?.call();
  await close();
  _detachStore(store);
  try {
    await _replaceDatabase(path, backupPath);
    if (beforeReopen != null) await beforeReopen();
    if (reopen != null) {
      await reopen(path);
    } else {
      final check = await HouseholdDatabase.open(
        path,
        cleanupLeftovers: false,
      );
      await check.close();
    }
    await _deleteIfExists('$path.replaced');
    await _deleteIfExists(safety);
    await _deleteIfExists('$path.incoming');
  } catch (error) {
    await _rollback(path, safety);
    if (error is BackupException) rethrow;
    throw BackupException(
      'Restore failed. The previous household is still in place.',
    );
  }
}

void _detachStore(MockHouseholdStore store) {
  store.writeBooks = null;
  store.closeBooks = null;
  store.snapshotBooks = null;
  store.exportPlainBooks = null;
  store.checkpointBooks = null;
  store.checkpointFullBooks = null;
  store.readIdentityBooks = null;
}

Future<void> _stamp(String path, DateTime createdAt, String appVersion) async {
  final database = await HouseholdDatabase.openSecondary(path, readOnly: false);
  try {
    Future<void> put(String key, String value) {
      return database.insert(
        'meta',
        {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }

    await put(
        HouseholdDatabase.backupFormatKey, HouseholdDatabase.backupFormat);
    await put(
      HouseholdDatabase.backupCreatedKey,
      createdAt.toIso8601String(),
    );
    await put(HouseholdDatabase.backupVersionKey, appVersion);
  } finally {
    await database.close();
  }
}

Future<String?> _meta(Database database, String key) async {
  final rows = await database.query(
    'meta',
    columns: ['value'],
    where: 'key = ?',
    whereArgs: [key],
  );
  if (rows.isEmpty) return null;
  return rows.first['value'] as String?;
}

Future<void> _replaceDatabase(String livePath, String backupPath) async {
  _deleteSidecars(livePath);
  final incoming = File('$livePath.incoming');
  if (await incoming.exists()) await incoming.delete();
  await File(backupPath).copy(incoming.path);
  final live = File(livePath);
  final replaced = File('$livePath.replaced');
  if (await replaced.exists()) await replaced.delete();
  if (await live.exists()) {
    await live.rename(replaced.path);
  }
  try {
    await incoming.rename(livePath);
  } catch (error) {
    if (await replaced.exists() && !await File(livePath).exists()) {
      await replaced.rename(livePath);
    }
    rethrow;
  }
  _deleteSidecars(livePath);
}

Future<void> _rollback(String livePath, String safety) async {
  _deleteSidecars(livePath);
  final safetyFile = File(safety);
  if (await safetyFile.exists()) {
    final live = File(livePath);
    if (await live.exists()) await live.delete();
    await safetyFile.copy(livePath);
    _deleteSidecars(livePath);
    return;
  }
  final replaced = File('$livePath.replaced');
  if (await replaced.exists()) {
    final live = File(livePath);
    if (await live.exists()) await live.delete();
    await replaced.rename(livePath);
  }
}

void _deleteSidecars(String path) {
  for (final suffix in ['-wal', '-shm']) {
    final extra = File('$path$suffix');
    if (extra.existsSync()) extra.deleteSync();
  }
}

Future<void> _deleteIfExists(String path) async {
  final file = File(path);
  if (await file.exists()) await file.delete();
}

bool _sameFile(String left, String right) {
  final a = File(left).absolute.path.replaceAll('\\', '/');
  final b = File(right).absolute.path.replaceAll('\\', '/');
  if (Platform.isWindows) return a.toLowerCase() == b.toLowerCase();
  return a == b;
}
