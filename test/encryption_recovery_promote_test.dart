import 'dart:io';

import 'package:day_one_budget/app/persistent_store.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/database_recovery.dart';
import 'package:day_one_budget/core/storage/db_key_store.dart';
import 'package:day_one_budget/core/storage/encryption_files.dart';
import 'package:day_one_budget/core/storage/household_backup.dart';
import 'package:day_one_budget/core/storage/household_database.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the first failed cold open restores the retained plaintext copy',
      () async {
    final desk = await _desk();
    final keys = MemoryDbKeyStore()
      ..enabled = true
      ..key = 'device-key';
    await _closeQuietly(desk.store);
    await File(desk.path).copy('${desk.path}$plainKeptSuffix');
    await File(desk.path).writeAsBytes(
      const [0x45, 0x4e, 0x43, 0x31, 0, 1, 2, 3],
      flush: true,
    );
    await markPlainKeptForNextOpen(desk.path);
    expect(await fileStartsWithSqliteHeader(desk.path), isFalse);
    expect(
      await fileStartsWithSqliteHeader('${desk.path}$plainKeptSuffix'),
      isTrue,
    );

    HouseholdDatabase.debugEncryptedOpener = (path, key) async {
      throw BackupException(encryptedOpenFailedMessage);
    };
    addTearDown(() => HouseholdDatabase.debugEncryptedOpener = null);
    final opened = await HouseholdDatabase.open(
      desk.path,
      keys: keys,
      encryptionCapable: true,
    );
    addTearDown(opened.close);
    expect(opened.encrypted, isFalse);
    expect(await keys.isEncryptionEnabled(), isFalse);
    expect(await opened.hasHouseholds(), isTrue);
    final names = await opened.rawQuery('SELECT name FROM households');
    expect(names.map((row) => row['name']), contains('North House'));
  });

  test('a missing device key restores plaintext only while the copy remains',
      () async {
    final desk = await _desk();
    await _closeQuietly(desk.store);
    await File(desk.path).copy('${desk.path}$plainKeptSuffix');
    await File(desk.path).writeAsBytes([1, 2, 3, 4, 5, 6, 7, 8]);
    final keys = _SpyKeys()..enabled = true;
    final opened = await HouseholdDatabase.open(
      desk.path,
      keys: keys,
      encryptionCapable: true,
    );
    addTearDown(opened.close);
    expect(keys.created, 0);
    expect(await keys.isEncryptionEnabled(), isFalse);
    expect(await fileStartsWithSqliteHeader(desk.path), isTrue);
    final names = await opened.rawQuery('SELECT name FROM households');
    expect(names.map((row) => row['name']), contains('North House'));
  });
}

DateTime _clock() => DateTime(2026, 12, 8);

Future<_Desk> _desk() async {
  final directory = await Directory.systemTemp.createTemp('salary_promote_');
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

class _SpyKeys extends MemoryDbKeyStore {
  var created = 0;

  @override
  Future<String> createDeviceKey() async {
    created += 1;
    return super.createDeviceKey();
  }
}
