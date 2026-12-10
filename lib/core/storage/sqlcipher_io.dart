import 'dart:io';

import 'package:day_one_budget/core/storage/backup_exception.dart';
import 'package:day_one_budget/core/storage/database_identity.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as sqlcipher;

bool get sqlCipherSupported {
  if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) return true;
  return false;
}

class EncryptedInspection {
  const EncryptedInspection({
    required this.integrity,
    required this.schemaVersion,
    required this.identity,
  });

  final String integrity;
  final int schemaVersion;
  final DatabaseIdentity identity;
}

Future<Database> openEncryptedDatabase({
  required String path,
  required String deviceKey,
  int? version,
  Future<void> Function(Database database, int version)? onCreate,
  Future<void> Function(Database database, int oldVersion, int newVersion)?
      onUpgrade,
  bool singleInstance = true,
}) {
  return sqlcipher.openDatabase(
    path,
    password: deviceKey,
    version: version,
    onCreate: onCreate,
    onUpgrade: onUpgrade,
    singleInstance: singleInstance,
  );
}

/// Copies a plaintext SQLite file into a new SQLCipher file.
Future<void> exportPlaintextToEncrypted({
  required String plaintextPath,
  required String encryptedPath,
  required String deviceKey,
  required int schemaVersion,
}) async {
  if (!sqlCipherSupported) {
    throw BackupException(
      'Database encryption is available on Android, iOS, and macOS.',
    );
  }
  final destination = File(encryptedPath);
  if (await destination.exists()) await destination.delete();
  final plain = await sqlcipher.openDatabase(
    plaintextPath,
    singleInstance: false,
  );
  try {
    final path = encryptedPath.replaceAll("'", "''");
    final key = deviceKey.replaceAll("'", "''");
    await plain.execute(
      "ATTACH DATABASE '$path' AS encrypted KEY '$key'",
    );
    await plain.rawQuery("SELECT sqlcipher_export('encrypted')");
    await plain.execute('DETACH DATABASE encrypted');
  } finally {
    await plain.close();
  }
  final encrypted = await sqlcipher.openDatabase(
    encryptedPath,
    password: deviceKey,
    singleInstance: false,
  );
  try {
    await encrypted.execute('PRAGMA user_version = $schemaVersion');
  } finally {
    await encrypted.close();
  }
}

Future<EncryptedInspection> inspectEncryptedDatabase({
  required String path,
  required String deviceKey,
}) async {
  final database = await sqlcipher.openDatabase(
    path,
    password: deviceKey,
    readOnly: true,
    singleInstance: false,
  );
  try {
    final integrityRows = await database.rawQuery('PRAGMA integrity_check');
    final integrity = integrityRows
        .map((row) => '${row.values.first}')
        .where((value) => value.isNotEmpty)
        .join('\n');
    final versionRows = await database.rawQuery('PRAGMA user_version');
    final schemaVersion = versionRows.isEmpty
        ? 0
        : int.tryParse('${versionRows.first.values.first}') ?? 0;
    final identity = await readDatabaseIdentity(database);
    return EncryptedInspection(
      integrity: integrity,
      schemaVersion: schemaVersion,
      identity: identity,
    );
  } finally {
    await database.close();
  }
}
