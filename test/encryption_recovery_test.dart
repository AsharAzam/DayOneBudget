import 'dart:io';

import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/backup_envelope.dart';
import 'package:day_one_budget/core/storage/database_recovery.dart';
import 'package:day_one_budget/core/storage/db_key_store.dart';
import 'package:day_one_budget/core/storage/encryption_migration.dart';
import 'package:day_one_budget/core/storage/household_backup.dart';
import 'package:day_one_budget/features/backup/data/backup_file_port.dart';
import 'package:day_one_budget/features/backup/presentation/backup_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('open plan refuses a missing key and does not invent a database', () {
    final missing = planDatabaseOpen(
      storageReadFailed: false,
      encryptionEnabled: true,
      deviceKeyPresent: false,
      liveFileExists: true,
      liveFileIsSqlite: false,
      plainKeptExists: false,
    );
    expect(missing.error, deviceKeyMissingMessage);

    final unreadable = planDatabaseOpen(
      storageReadFailed: true,
      encryptionEnabled: true,
      deviceKeyPresent: false,
      liveFileExists: true,
      liveFileIsSqlite: false,
      plainKeptExists: true,
    );
    expect(unreadable.error, deviceKeyUnreadableMessage);

    final mismatch = planDatabaseOpen(
      storageReadFailed: false,
      encryptionEnabled: true,
      deviceKeyPresent: true,
      liveFileExists: true,
      liveFileIsSqlite: true,
      plainKeptExists: false,
    );
    expect(mismatch.error, encryptionMismatchMessage);

    final absent = planDatabaseOpen(
      storageReadFailed: false,
      encryptionEnabled: true,
      deviceKeyPresent: true,
      liveFileExists: false,
      liveFileIsSqlite: false,
      plainKeptExists: false,
    );
    expect(absent.error, encryptedFileMissingMessage);

    final restore = planDatabaseOpen(
      storageReadFailed: false,
      encryptionEnabled: true,
      deviceKeyPresent: false,
      liveFileExists: true,
      liveFileIsSqlite: false,
      plainKeptExists: true,
    );
    expect(restore.action, DatabaseOpenAction.restorePlaintextCopy);
  });

  test('envelope header, version, iterations, and length are rejected',
      () async {
    final directory = await Directory.systemTemp.createTemp('salary_header_');
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final path = '${directory.path}${Platform.pathSeparator}bad.fba1';
    final staging = '$path.out';

    await File(path).writeAsBytes([0, 1, 2, 3, 4, 5, 6, 7, 8, 9]);
    await _expectEnvelopeRejected(path, staging);

    await File(path).writeAsBytes(_envelope(version: 9, iterations: 600000));
    await _expectEnvelopeRejected(path, staging);

    await File(path).writeAsBytes(_envelope(version: 1, iterations: 1000));
    await _expectEnvelopeRejected(path, staging);

    await File(path).writeAsBytes(
      _envelope(version: 1, iterations: 600000).sublist(0, 20),
    );
    await _expectEnvelopeRejected(path, staging);

    await expectLater(
      writeBackupEnvelope(
        sourcePath: path,
        destinationPath: '$path.out2',
        passphrase: 'long-enough',
        iterations: 1000,
      ),
      throwsA(isA<BackupException>()),
    );
    expect(File(staging).existsSync(), isFalse);
  });

  test('a missing backup file does not replace the household file', () async {
    final directory = await Directory.systemTemp.createTemp('salary_missing_');
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final live = File('${directory.path}${Platform.pathSeparator}household.db');
    await live.writeAsBytes([9, 8, 7, 6], flush: true);
    final store = MockHouseholdStore(clock: _clock);
    store.databasePath = live.path;
    await expectLater(
      restoreEnvelopeBackup(
        store: store,
        keys: MemoryDbKeyStore(),
        backupPath: '${directory.path}${Platform.pathSeparator}absent.fba1',
        passphrase: 'long-enough',
      ),
      throwsA(
        isA<BackupException>().having(
          (error) => error.message,
          'message',
          'The backup file is missing.',
        ),
      ),
    );
    expect(await live.readAsBytes(), [9, 8, 7, 6]);
    expect(
      File('${directory.path}${Platform.pathSeparator}restore.fbai-staging')
          .existsSync(),
      isFalse,
    );
  });

  test('the device key store is separate from the session token', () {
    expect(SecureDbKeyStore.deviceKeyName, isNot('auth_token'));
    expect(SecureDbKeyStore.deviceKeyName, isNot('remembered_email'));
    expect(SecureDbKeyStore.encryptionFlagName, isNot('auth_token'));
  });

  testWidgets('backup screen states platform, encryption, and key loss',
      (tester) async {
    final store = MockHouseholdStore(clock: _clock);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mockStoreProvider.overrideWithValue(store),
          backupFilePortProvider.overrideWithValue(_IdlePort()),
        ],
        child: const MaterialApp(home: BackupScreen()),
      ),
    );
    expect(find.textContaining('cannot encrypt the household database'),
        findsOneWidget);
    expect(find.byKey(const Key('backup-enable-encryption')), findsNothing);

    store.databaseEncrypted = true;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mockStoreProvider.overrideWithValue(store),
          backupFilePortProvider.overrideWithValue(_IdlePort()),
        ],
        child: const MaterialApp(
          home: BackupScreen(encryptionAvailable: true),
        ),
      ),
    );
    expect(find.byKey(const Key('encryption-on')), findsOneWidget);
    expect(
        find.textContaining('New backups need a passphrase'), findsOneWidget);
    expect(
      find.textContaining('forgotten passphrase cannot be recovered'),
      findsOneWidget,
    );
    expect(find.textContaining('device key is lost'), findsOneWidget);
    expect(find.byKey(const Key('backup-enable-encryption')), findsNothing);

    store.databaseEncrypted = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mockStoreProvider.overrideWithValue(store),
          backupFilePortProvider.overrideWithValue(_IdlePort()),
        ],
        child: const MaterialApp(
          home: BackupScreen(encryptionAvailable: true),
        ),
      ),
    );
    expect(find.textContaining('is not encrypted'), findsOneWidget);
    expect(find.byKey(const Key('backup-enable-encryption')), findsOneWidget);
  });
}

Future<void> _expectEnvelopeRejected(String path, String staging) {
  return expectLater(
    readBackupEnvelope(
      sourcePath: path,
      destinationPath: staging,
      passphrase: 'long-enough',
    ),
    throwsA(isA<BackupException>()),
  );
}

List<int> _envelope({required int version, required int iterations}) {
  return [
    0x46, 0x42, 0x41, 0x31, // FBA1
    version,
    (iterations >> 24) & 0xff,
    (iterations >> 16) & 0xff,
    (iterations >> 8) & 0xff,
    iterations & 0xff,
    ...List<int>.filled(16 + 12 + 16 + 4, 7),
  ];
}

DateTime _clock() => DateTime(2026, 12, 8);

class _IdlePort implements BackupFilePort {
  @override
  Future<String?> chooseDestination() async => null;

  @override
  Future<String?> chooseSource() async => null;
}
