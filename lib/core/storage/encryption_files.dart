import 'dart:io';

const stagingSuffix = '.fbai-staging';
const plainKeptSuffix = '.plain-kept';
const deferPlainDeleteSuffix = '.defer-plain-delete';
const recoveredPlainSuffix = '.recovered-plain';
const openAttemptSuffix = '.open-attempt';
const recoveryBlockedSuffix = '.recovery-blocked';

/// Puts an interrupted migration or restore file back when the live file is gone.
///
/// Preference is the previous live file (`.replaced`), then the retained
/// plaintext copy, then the safety snapshot. This does not create a database.
Future<String?> recoverMissingLiveFile(String databasePath) async {
  final live = File(databasePath);
  if (await live.exists()) return null;
  final replaced = File('$databasePath.replaced');
  if (await replaced.exists()) {
    await replaced.rename(live.path);
    return 'replaced';
  }
  final kept = File('$databasePath$plainKeptSuffix');
  if (await kept.exists()) {
    await kept.rename(live.path);
    return 'plain-kept';
  }
  final safety = File('$databasePath.safety');
  if (await safety.exists()) {
    await safety.copy(live.path);
    return 'safety';
  }
  return null;
}

/// If the live file is missing after a crash, put the plaintext copy back.
Future<bool> restorePlainKeptIfNeeded(String databasePath) async {
  final live = File(databasePath);
  if (await live.exists()) return false;
  final kept = File('$databasePath$plainKeptSuffix');
  if (!await kept.exists()) return false;
  await kept.rename(live.path);
  return true;
}

/// Deletes decrypted staging files left in the database directory.
Future<void> deleteStagingFiles(String directoryPath) async {
  final directory = Directory(directoryPath);
  if (!await directory.exists()) return;
  await for (final entity in directory.list()) {
    if (entity is! File) continue;
    if (entity.path.endsWith(stagingSuffix) ||
        entity.path.endsWith('.encrypted-new') ||
        entity.path.endsWith('.failed-encrypted') ||
        entity.path.endsWith(openAttemptSuffix)) {
      try {
        await entity.delete();
      } catch (_) {}
    }
  }
}

/// The open immediately after migration keeps the plaintext copy.
/// The next successful open removes it.
Future<void> retirePlainKeptAfterSuccessfulOpen(String databasePath) async {
  final defer = File('$databasePath$deferPlainDeleteSuffix');
  if (await defer.exists()) {
    await defer.delete();
    return;
  }
  final kept = File('$databasePath$plainKeptSuffix');
  if (await kept.exists()) await kept.delete();
}

void deleteWalSidecars(String path) {
  for (final suffix in ['-wal', '-shm']) {
    final extra = File('$path$suffix');
    if (extra.existsSync()) extra.deleteSync();
  }
}

Future<void> markPlainKeptForNextOpen(String databasePath) async {
  final defer = File('$databasePath$deferPlainDeleteSuffix');
  await defer.writeAsString('1', flush: true);
}

/// Moves a failed encrypted file aside and puts the retained plaintext copy back.
///
/// The plaintext copy must already be a SQLite file. Nothing is moved when it is not.
Future<void> promotePlainKept(String databasePath) async {
  final kept = File('$databasePath$plainKeptSuffix');
  if (!await fileStartsWithSqliteHeader(kept.path)) {
    throw FileSystemException(
      'plaintext copy is missing',
      kept.path,
    );
  }
  final live = File(databasePath);
  if (await live.exists()) {
    final failed = File('$databasePath.failed-encrypted');
    if (await failed.exists()) await failed.delete();
    await live.rename(failed.path);
  }
  await kept.rename(databasePath);
  await File('$databasePath$recoveredPlainSuffix')
      .writeAsString('1', flush: true);
}

Future<void> deleteRestoreLeftovers(String databasePath) async {
  for (final suffix in ['.safety', '.incoming', '.replaced']) {
    final extra = File('$databasePath$suffix');
    if (await extra.exists()) {
      try {
        await extra.delete();
      } catch (_) {}
    }
  }
}

Future<bool> fileStartsWithSqliteHeader(String path) async {
  final file = File(path);
  if (!await file.exists()) return false;
  final opened = await file.open();
  try {
    final header = await opened.read(16);
    return _isSqliteHeader(header);
  } finally {
    await opened.close();
  }
}

bool _isSqliteHeader(List<int> header) {
  const magic = [
    0x53, 0x51, 0x4c, 0x69, 0x74, 0x65, 0x20, // SQLite
    0x66, 0x6f, 0x72, 0x6d, 0x61, 0x74, 0x20, 0x33, 0x00, // format 3\0
  ];
  if (header.length < magic.length) return false;
  for (var index = 0; index < magic.length; index++) {
    if (header[index] != magic[index]) return false;
  }
  return true;
}
