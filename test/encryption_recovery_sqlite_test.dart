import 'dart:io';

import 'package:day_one_budget/app/persistent_store.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/database_recovery.dart';
import 'package:day_one_budget/core/storage/db_key_store.dart';
import 'package:day_one_budget/core/storage/encryption_files.dart';
import 'package:day_one_budget/core/storage/encryption_migration.dart';
import 'package:day_one_budget/core/storage/household_backup.dart';
import 'package:day_one_budget/core/storage/household_database.dart';
import 'package:day_one_budget/core/storage/sqlcipher_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a missing device key after the plaintext copy is gone changes nothing',
      () async {
    final desk = await _desk();
    await _closeQuietly(desk.store);
    final original = await File(desk.path).readAsBytes();
    await File(desk.path).writeAsBytes([9, 9, 9, 9, 9, 9, 9, 9, 9]);
    final keys = _SpyKeys()..enabled = true;
    await expectLater(
      HouseholdDatabase.open(
        desk.path,
        keys: keys,
        encryptionCapable: true,
      ),
      throwsA(
        isA<BackupException>().having(
          (error) => error.message,
          'message',
          deviceKeyMissingMessage,
        ),
      ),
    );
    expect(keys.created, 0);
    expect(await keys.isEncryptionEnabled(), isTrue);
    expect(await keys.readDeviceKey(), isNull);
    expect(await File(desk.path).readAsBytes(), [9, 9, 9, 9, 9, 9, 9, 9, 9]);
    expect(File(desk.path).existsSync(), isTrue);
    expect(original, isNotEmpty);
  });

  test('a secure-storage failure does not replace the household file',
      () async {
    final desk = await _desk();
    await _closeQuietly(desk.store);
    final before = await File(desk.path).readAsBytes();
    await expectLater(
      HouseholdDatabase.open(
        desk.path,
        keys: _BrokenKeys(),
        encryptionCapable: true,
      ),
      throwsA(
        isA<BackupException>().having(
          (error) => error.message,
          'message',
          deviceKeyUnreadableMessage,
        ),
      ),
    );
    expect(await File(desk.path).readAsBytes(), before);
  });

  test('an inconsistent encryption flag does not rewrite the database',
      () async {
    final desk = await _desk();
    await _closeQuietly(desk.store);
    final before = await File(desk.path).readAsBytes();
    final keys = MemoryDbKeyStore()
      ..enabled = true
      ..key = 'device-key';
    await expectLater(
      HouseholdDatabase.open(
        desk.path,
        keys: keys,
        encryptionCapable: true,
      ),
      throwsA(
        isA<BackupException>().having(
          (error) => error.message,
          'message',
          encryptionMismatchMessage,
        ),
      ),
    );
    expect(await keys.isEncryptionEnabled(), isTrue);
    expect(await File(desk.path).readAsBytes(), before);
    final opened = await HouseholdDatabase.open(desk.path);
    addTearDown(opened.close);
    final names = await opened.rawQuery('SELECT salary_amount FROM households');
    expect(names.single['salary_amount'], 250000);
  });

  test('a missing encrypted file does not create an empty household', () async {
    final directory = await Directory.systemTemp.createTemp('salary_missing_');
    addTearDown(() async {
      if (directory.existsSync()) {
        try {
          directory.deleteSync(recursive: true);
        } catch (_) {}
      }
    });
    final path = '${directory.path}${Platform.pathSeparator}household.db';
    final keys = MemoryDbKeyStore()
      ..enabled = true
      ..key = 'device-key';
    await expectLater(
      HouseholdDatabase.open(path, keys: keys, encryptionCapable: true),
      throwsA(
        isA<BackupException>().having(
          (error) => error.message,
          'message',
          encryptedFileMissingMessage,
        ),
      ),
    );
    expect(File(path).existsSync(), isFalse);
    await expectLater(
      openHouseholdBooks(filePath: path, keys: keys, clock: _clock),
      throwsA(isA<BackupException>()),
    );
    expect(File(path).existsSync(), isFalse);
  });

  test('an interrupted restore puts the previous household file back',
      () async {
    final desk = await _desk();
    await _closeQuietly(desk.store);
    await File(desk.path).copy('${desk.path}.replaced');
    await File(desk.path).delete();
    await File('${desk.path}.incoming').writeAsBytes([1, 2, 3]);
    final opened = await HouseholdDatabase.open(desk.path);
    addTearDown(opened.close);
    final names = await opened.rawQuery('SELECT name FROM households');
    expect(names.map((row) => row['name']), contains('North House'));
    expect(File('${desk.path}.incoming').existsSync(), isFalse);
    expect(File('${desk.path}.replaced').existsSync(), isFalse);
  });

  test('an empty recovered file does not seed a new household', () async {
    final directory = await Directory.systemTemp.createTemp('salary_empty_');
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final path = '${directory.path}${Platform.pathSeparator}household.db';
    final empty = await HouseholdDatabase.open(path);
    await empty.close();
    deleteWalSidecars(path);
    await File(path).copy('$path.safety');
    await File(path).delete();
    await expectLater(
      openHouseholdBooks(filePath: path, clock: _clock),
      throwsA(
        isA<BackupException>().having(
          (error) => error.message,
          'message',
          emptyRecoveryMessage,
        ),
      ),
    );
    await expectLater(
      openHouseholdBooks(filePath: path, clock: _clock),
      throwsA(
        isA<BackupException>().having(
          (error) => error.message,
          'message',
          emptyRecoveryMessage,
        ),
      ),
    );
  });

  test('re-encrypting a backup without the device key leaves the live file',
      () async {
    final desk = await _desk();
    await _closeQuietly(desk.store);
    final before = await File(desk.path).readAsBytes();
    desk.store.databaseEncrypted = true;
    final plain = _sibling(desk, 'plain.db');
    await File(desk.path).copy(plain);
    await expectLater(
      installPlaintextBackup(
        store: desk.store,
        plaintextPath: plain,
        keys: MemoryDbKeyStore(),
      ),
      throwsA(isA<BackupException>()),
    );
    expect(await File(desk.path).readAsBytes(), before);
  });

  test('a mismatched encrypted copy does not replace the household', () async {
    final desk = await _desk();
    final keys = MemoryDbKeyStore();
    await expectLater(
      migrateToEncrypted(
        store: desk.store,
        keys: keys,
        hooks: EncryptionMigrationHooks(
          assumeSupported: true,
          inspect: (expected) async => EncryptedInspection(
            integrity: 'fail',
            schemaVersion: 7,
            identity: expected,
          ),
        ),
      ),
      throwsA(isA<BackupException>()),
    );
    expect(await keys.isEncryptionEnabled(), isFalse);
    await _closeQuietly(desk.store);
    expect(await fileStartsWithSqliteHeader(desk.path), isTrue);
    expect(await File(desk.path).length(), greaterThan(1000));
    expect(File('${desk.path}.encrypted-new').existsSync(), isFalse);
  });
}

DateTime _clock() => DateTime(2026, 12, 8);

Future<_Desk> _desk() async {
  final directory = await Directory.systemTemp.createTemp('salary_recovery_');
  final path = '${directory.path}${Platform.pathSeparator}household.db';
  final books = await openHouseholdBooks(filePath: path, clock: _clock);
  final desk = _Desk(books.store, path, directory);
  addTearDown(() async {
    await _closeQuietly(desk.store);
    if (directory.existsSync()) {
      try {
        directory.deleteSync(recursive: true);
      } catch (_) {}
    }
  });
  return desk;
}

Future<void> _closeQuietly(MockHouseholdStore store) async {
  final close = store.closeBooks;
  store.closeBooks = null;
  try {
    await close?.call();
  } catch (_) {}
}

class _Desk {
  _Desk(this.store, this.path, this.directory);

  final MockHouseholdStore store;
  final String path;
  final Directory directory;
}

String _sibling(_Desk desk, String name) =>
    '${desk.directory.path}${Platform.pathSeparator}$name';

class _SpyKeys extends MemoryDbKeyStore {
  var created = 0;

  @override
  Future<String> createDeviceKey() async {
    created += 1;
    return super.createDeviceKey();
  }
}

class _BrokenKeys extends MemoryDbKeyStore {
  @override
  Future<bool> isEncryptionEnabled() async => throw StateError('storage down');
}
