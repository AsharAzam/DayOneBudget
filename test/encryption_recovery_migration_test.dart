import 'dart:io';

import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/database_identity.dart';
import 'package:day_one_budget/core/storage/db_key_store.dart';
import 'package:day_one_budget/core/storage/encryption_migration.dart';
import 'package:day_one_budget/core/storage/household_backup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('failed migration at every stage keeps the plaintext household',
      () async {
    for (final point in EncryptionMigrationPoint.values) {
      final directory =
          await Directory.systemTemp.createTemp('salary_migrate_');
      try {
        final path = '${directory.path}${Platform.pathSeparator}household.bin';
        await File(path)
            .writeAsString('PLAINTEXT-HOUSEHOLD-amina', flush: true);
        final store = MockHouseholdStore(clock: _clock);
        store.databasePath = path;
        store.checkpointFullBooks = () async {};
        store.closeBooks = () async {};
        store.readIdentityBooks = () async => const DatabaseIdentity(
              households: {'household-demo'},
              members: {'amina'},
              accounts: {},
            );
        final keys = _SpyKeys();
        try {
          await migrateToEncrypted(
            store: store,
            keys: keys,
            hooks: EncryptionMigrationHooks(
              failAt: point,
              assumeSupported: true,
            ),
          );
          fail('migration completed at $point');
        } catch (error) {
          expect(error, isA<BackupException>(), reason: '$point');
        }
        expect(await keys.isEncryptionEnabled(), isFalse, reason: '$point');
        expect(keys.deviceKeyNameWrites, isNot(contains('auth_token')));
        expect(
          await File(path).readAsString(),
          'PLAINTEXT-HOUSEHOLD-amina',
          reason: '$point',
        );
        expect(
          File('$path.encrypted-new').existsSync(),
          isFalse,
          reason: '$point',
        );
      } finally {
        if (directory.existsSync()) directory.deleteSync(recursive: true);
      }
    }
  });
}

DateTime _clock() => DateTime(2026, 12, 8);

class _SpyKeys extends MemoryDbKeyStore {
  final deviceKeyNameWrites = <String>[];

  @override
  Future<String> createDeviceKey() async {
    deviceKeyNameWrites.add(SecureDbKeyStore.deviceKeyName);
    return super.createDeviceKey();
  }
}
