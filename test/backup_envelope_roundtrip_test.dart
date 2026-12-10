import 'dart:io';

import 'package:day_one_budget/app/persistent_store.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/backup_envelope.dart';
import 'package:day_one_budget/core/storage/db_key_store.dart';
import 'package:day_one_budget/core/storage/encryption_files.dart';
import 'package:day_one_budget/core/storage/encryption_migration.dart';
import 'package:day_one_budget/core/storage/household_backup.dart';
import 'package:day_one_budget/core/storage/household_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'encrypted backup round trip keeps the schema 7 snapshot',
    () async {
      final desk = await _desk();
      const passphrase = 'UniquePassphrase-9f3a';
      final destination = _path(desk, 'family-backup.fba1');
      final report = await exportHouseholdBackup(
        store: desk.store,
        destination: destination,
        passphrase: passphrase,
        createdAt: DateTime.utc(2026, 12, 9, 12),
      );
      expect(report.schemaVersion, 7);
      expect(report.integrity, 'ok');
      final bytes = await File(destination).readAsBytes();
      expect(identifyBackupHeader(bytes), BackupFileKind.envelope);
      expect(String.fromCharCodes(bytes).contains(passphrase), isFalse);
      expect(String.fromCharCodes(bytes).contains('SQLite format 3'), isFalse);

      final staging = _path(desk, 'restored.fbai-staging');
      await readBackupEnvelope(
        sourcePath: destination,
        destinationPath: staging,
        passphrase: passphrase,
      );
      final copy =
          await HouseholdDatabase.openSecondary(staging, readOnly: true);
      addTearDown(copy.close);
      final version = await copy.rawQuery('PRAGMA user_version');
      expect(version.first.values.first, 7);
      final names = await copy.query('households', columns: ['name']);
      expect(names.map((row) => row['name']), contains('North House'));

      await expectLater(
        readBackupEnvelope(
          sourcePath: destination,
          destinationPath: _path(desk, 'wrong.fbai-staging'),
          passphrase: 'not-the-passphrase',
        ),
        throwsA(isA<BackupException>()),
      );
      expect(File(_path(desk, 'wrong.fbai-staging')).existsSync(), isFalse);
      expect(File(_path(desk, 'backup$stagingSuffix')).existsSync(), isFalse);

      await _expectRejectedEnvelope(destination, passphrase, flipLastByte: true);
      await _expectRejectedEnvelope(destination, passphrase, flipMac: true);

      final liveBefore = await File(desk.path).readAsBytes();
      await expectLater(
        restoreEnvelopeBackup(
          store: desk.store,
          keys: MemoryDbKeyStore(),
          backupPath: destination,
          passphrase: 'not-the-passphrase',
        ),
        throwsA(isA<BackupException>()),
      );
      expect(await File(desk.path).readAsBytes(), liveBefore);
      expect(File(_path(desk, 'restore$stagingSuffix')).existsSync(), isFalse);

      final fresh = await _desk();
      await restoreEnvelopeBackup(
        store: fresh.store,
        keys: MemoryDbKeyStore(),
        backupPath: destination,
        passphrase: passphrase,
      );
      final reopened =
          await openHouseholdBooks(filePath: fresh.path, clock: _clock);
      addTearDown(reopened.store.closeBooks!);
      expect(reopened.store.household.name, 'North House');
      expect(reopened.store.household.salaryAmount, 250000);
      expect(
        File('${fresh.directory.path}${Platform.pathSeparator}restore$stagingSuffix')
            .existsSync(),
        isFalse,
      );
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

Future<void> _expectRejectedEnvelope(
  String source,
  String passphrase, {
  bool flipLastByte = false,
  bool flipMac = false,
}) async {
  final edited = List<int>.from(await File(source).readAsBytes());
  if (flipLastByte) edited[edited.length - 1] ^= 0x01;
  if (flipMac) edited[37] ^= 0x01;
  final damaged = '$source.damaged-${flipLastByte ? 'cipher' : 'mac'}';
  await File(damaged).writeAsBytes(edited);
  final staging = '$damaged.out';
  await expectLater(
    readBackupEnvelope(
      sourcePath: damaged,
      destinationPath: staging,
      passphrase: passphrase,
    ),
    throwsA(isA<BackupException>()),
  );
  expect(File(staging).existsSync(), isFalse);
}

DateTime _clock() => DateTime(2026, 12, 8);

Future<_Desk> _desk() async {
  final directory = await Directory.systemTemp.createTemp('salary_envelope_');
  final path = '${directory.path}${Platform.pathSeparator}household.db';
  final books = await openHouseholdBooks(filePath: path, clock: _clock);
  final desk = _Desk(books.store, path, directory);
  addTearDown(() async {
    try {
      await desk.store.closeBooks?.call();
    } catch (_) {}
    if (directory.existsSync()) {
      try {
        directory.deleteSync(recursive: true);
      } catch (_) {}
    }
  });
  return desk;
}

class _Desk {
  _Desk(this.store, this.path, this.directory);

  final MockHouseholdStore store;
  final String path;
  final Directory directory;
}

String _path(_Desk desk, String name) =>
    '${desk.directory.path}${Platform.pathSeparator}$name';
