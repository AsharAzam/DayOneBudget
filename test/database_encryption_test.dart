import 'dart:io';

import 'package:day_one_budget/core/storage/db_key_store.dart';
import 'package:day_one_budget/core/storage/encryption_files.dart';
import 'package:day_one_budget/features/legal/presentation/licenses_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a missing live database is restored from the plaintext copy', () async {
    final directory = await Directory.systemTemp.createTemp('salary_recover_');
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final live = File('${directory.path}${Platform.pathSeparator}household.db');
    final kept = File('${live.path}$plainKeptSuffix');
    await kept.writeAsString('plain-household');
    expect(await restorePlainKeptIfNeeded(live.path), isTrue);
    expect(await live.readAsString(), 'plain-household');
    expect(kept.existsSync(), isFalse);
    expect(await restorePlainKeptIfNeeded(live.path), isFalse);
  });

  test('startup removes staging files and keeps the plaintext copy once',
      () async {
    final directory = await Directory.systemTemp.createTemp('salary_stage_');
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final sep = Platform.pathSeparator;
    final staging = File('${directory.path}${sep}restore$stagingSuffix');
    final incoming = File('${directory.path}${sep}restore.encrypted-new');
    await staging.writeAsString('secret');
    await incoming.writeAsString('secret');
    await deleteStagingFiles(directory.path);
    expect(staging.existsSync(), isFalse);
    expect(incoming.existsSync(), isFalse);

    final database = '${directory.path}${sep}household.db';
    await File('$database$plainKeptSuffix').writeAsString('keep');
    await markPlainKeptForNextOpen(database);
    await retirePlainKeptAfterSuccessfulOpen(database);
    expect(File('$database$plainKeptSuffix').existsSync(), isTrue);
    await retirePlainKeptAfterSuccessfulOpen(database);
    expect(File('$database$plainKeptSuffix').existsSync(), isFalse);
  });

  test('encryption stays off until a key store is switched on', () async {
    final keys = MemoryDbKeyStore();
    expect(await keys.isEncryptionEnabled(), isFalse);
    expect(await keys.readDeviceKey(), isNull);
    final key = await keys.createDeviceKey();
    expect(key, isNotEmpty);
    expect(await keys.createDeviceKey(), key);
    await keys.setEncryptionEnabled(true);
    expect(await keys.isEncryptionEnabled(), isTrue);
  });

  testWidgets('licenses screen shows the SQLCipher and Apache notices',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: LicensesScreen()),
      ),
    );
    expect(find.byKey(const Key('sqlcipher-notice')), findsOneWidget);
    expect(find.textContaining('ZETETIC, LLC'), findsOneWidget);
    expect(find.byKey(const Key('apache-notice')), findsOneWidget);
    expect(find.textContaining('Apache License, Version 2.0'), findsOneWidget);
    expect(find.textContaining('cryptography_flutter'), findsOneWidget);
  });
}
