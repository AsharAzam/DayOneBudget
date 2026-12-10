import 'dart:io';

import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/backup_envelope.dart';
import 'package:day_one_budget/core/storage/database_identity.dart';
import 'package:day_one_budget/core/storage/db_key_store.dart';
import 'package:day_one_budget/core/storage/encryption_files.dart';
import 'package:day_one_budget/core/storage/household_backup.dart';
import 'package:day_one_budget/core/storage/household_database.dart';
import 'package:day_one_budget/core/storage/sqlcipher_io.dart';

enum EncryptionMigrationPoint {
  beforeCheckpoint,
  afterCheckpoint,
  duringExport,
  afterValidation,
  afterPlainKeptRename,
  afterEncryptedInstalled,
}

/// Test seam for an interrupted migration. Production passes nothing.
class EncryptionMigrationHooks {
  const EncryptionMigrationHooks({
    this.failAt,
    this.assumeSupported = false,
    this.inspect,
  });

  final EncryptionMigrationPoint? failAt;
  final bool assumeSupported;

  /// When set, used instead of SQLCipher inspection. [expected] is the live identity.
  final Future<EncryptedInspection> Function(DatabaseIdentity expected)?
      inspect;
}

/// User-triggered conversion of the plaintext household file.
///
/// The session token in secure storage is not changed. `tokenDigest` is copied
/// with the rest of the database. A failure before the encryption flag is saved
/// puts the plaintext file back at the live path.
Future<void> migrateToEncrypted({
  required MockHouseholdStore store,
  required DbKeyStore keys,
  EncryptionMigrationHooks? hooks,
}) async {
  final supported = sqlCipherSupported || hooks?.assumeSupported == true;
  if (!supported) {
    throw BackupException(
      'Database encryption is available on Android, iOS, and macOS.',
    );
  }
  if (store.databaseEncrypted) return;
  final path = store.databasePath;
  final close = store.closeBooks;
  final checkpoint = store.checkpointFullBooks;
  final readIdentity = store.readIdentityBooks;
  if (path == null ||
      close == null ||
      checkpoint == null ||
      readIdentity == null) {
    throw BackupException(
        'Database encryption is not available on this device.');
  }
  _stop(hooks, EncryptionMigrationPoint.beforeCheckpoint);
  await checkpoint();
  _stop(hooks, EncryptionMigrationPoint.afterCheckpoint);
  final before = await readIdentity();
  await close();
  store.writeBooks = null;
  store.closeBooks = null;
  store.snapshotBooks = null;
  store.exportPlainBooks = null;
  store.checkpointBooks = null;
  store.checkpointFullBooks = null;
  store.readIdentityBooks = null;
  deleteWalSidecars(path);

  final encryptedPath = '$path.encrypted-new';
  try {
    final deviceKey = await keys.createDeviceKey();
    _stop(hooks, EncryptionMigrationPoint.duringExport);
    if (sqlCipherSupported) {
      await exportPlaintextToEncrypted(
        plaintextPath: path,
        encryptedPath: encryptedPath,
        deviceKey: deviceKey,
        schemaVersion: HouseholdDatabase.schemaVersion,
      );
    } else {
      await _copyForTestExport(path, encryptedPath);
    }
    final inspection = hooks?.inspect != null
        ? await hooks!.inspect!(before)
        : sqlCipherSupported
            ? await inspectEncryptedDatabase(
                path: encryptedPath,
                deviceKey: deviceKey,
              )
            : EncryptedInspection(
                integrity: 'ok',
                schemaVersion: HouseholdDatabase.schemaVersion,
                identity: before,
              );
    if (inspection.integrity != 'ok' ||
        inspection.schemaVersion != HouseholdDatabase.schemaVersion ||
        !inspection.identity.sameAs(before)) {
      throw BackupException(
        'Encryption stopped because the encrypted copy did not match this household.',
      );
    }
    _stop(hooks, EncryptionMigrationPoint.afterValidation);
    final live = File(path);
    final kept = File('$path$plainKeptSuffix');
    if (await kept.exists()) await kept.delete();
    await live.rename(kept.path);
    _stop(hooks, EncryptionMigrationPoint.afterPlainKeptRename);
    try {
      await File(encryptedPath).rename(path);
    } catch (error) {
      if (!await File(path).exists() && await kept.exists()) {
        await kept.rename(path);
      }
      rethrow;
    }
    _stop(hooks, EncryptionMigrationPoint.afterEncryptedInstalled);
    await markPlainKeptForNextOpen(path);
    await keys.setEncryptionEnabled(true);
    store.databaseEncrypted = true;
  } catch (error) {
    await _rollbackUncommittedMigration(path, encryptedPath, keys);
    if (error is BackupException) rethrow;
    throw BackupException(
      'Database encryption did not finish. The plaintext household file was kept.',
    );
  }
}

void _stop(EncryptionMigrationHooks? hooks, EncryptionMigrationPoint point) {
  if (hooks?.failAt == point) {
    throw BackupException(
      'Database encryption stopped. The plaintext household file was kept.',
    );
  }
}

Future<void> _copyForTestExport(String sourcePath, String encryptedPath) async {
  if (!await File(sourcePath).exists()) {
    throw BackupException('The household file was missing during encryption.');
  }
  await File(encryptedPath).writeAsBytes(
    const [0x45, 0x4e, 0x43, 0x31, 0, 1, 2, 3],
    flush: true,
  );
}

Future<void> _rollbackUncommittedMigration(
  String path,
  String encryptedPath,
  DbKeyStore keys,
) async {
  final leftover = File(encryptedPath);
  if (await leftover.exists()) await leftover.delete();
  var committed = false;
  try {
    committed = await keys.isEncryptionEnabled();
  } catch (_) {}
  if (committed) return;
  final kept = File('$path$plainKeptSuffix');
  if (!await kept.exists()) return;
  final live = File(path);
  if (await live.exists()) {
    final failed = File('$path.failed-encrypted');
    if (await failed.exists()) await failed.delete();
    await live.rename(failed.path);
  }
  if (!await File(path).exists()) await kept.rename(path);
}

/// Decrypts an envelope into a private staging file, validates it, then installs it.
///
/// The staging file is removed even when the passphrase or the validator fails.
Future<void> restoreEnvelopeBackup({
  required MockHouseholdStore store,
  required DbKeyStore keys,
  required String backupPath,
  required String passphrase,
}) async {
  final live = store.databasePath;
  if (live == null) {
    throw BackupException('Backup is not available on this device.');
  }
  final staging =
      '${File(live).parent.path}${Platform.pathSeparator}restore$stagingSuffix';
  try {
    await readBackupEnvelope(
      sourcePath: backupPath,
      destinationPath: staging,
      passphrase: passphrase,
    );
    await validateHouseholdBackup(staging);
    await installPlaintextBackup(
      store: store,
      plaintextPath: staging,
      keys: keys,
    );
  } finally {
    final file = File(staging);
    if (await file.exists()) await file.delete();
  }
}

/// Installs a validated plaintext schema 7 file.
///
/// When the live database is encrypted, the plaintext file is exported into a
/// SQLCipher file before the atomic swap, so the device key still opens it.
Future<void> installPlaintextBackup({
  required MockHouseholdStore store,
  required String plaintextPath,
  required DbKeyStore keys,
}) async {
  if (!store.databaseEncrypted) {
    await restoreHouseholdBackup(store: store, backupPath: plaintextPath);
    return;
  }
  final deviceKey = await keys.readDeviceKey();
  if (deviceKey == null || deviceKey.isEmpty) {
    throw BackupException('The device encryption key is missing.');
  }
  final encryptedPath = '$plaintextPath.encrypted-new';
  try {
    await exportPlaintextToEncrypted(
      plaintextPath: plaintextPath,
      encryptedPath: encryptedPath,
      deviceKey: deviceKey,
      schemaVersion: HouseholdDatabase.schemaVersion,
    );
    final inspection = await inspectEncryptedDatabase(
      path: encryptedPath,
      deviceKey: deviceKey,
    );
    if (inspection.integrity != 'ok' ||
        inspection.schemaVersion != HouseholdDatabase.schemaVersion) {
      throw BackupException('The restored backup failed its integrity check.');
    }
    await restoreHouseholdBackup(
      store: store,
      backupPath: encryptedPath,
      alreadyValidated: true,
      reopen: (path) async {
        final database = await openEncryptedDatabase(
          path: path,
          deviceKey: deviceKey,
          singleInstance: false,
        );
        await database.close();
      },
    );
  } finally {
    final file = File(encryptedPath);
    if (await file.exists()) await file.delete();
  }
}
