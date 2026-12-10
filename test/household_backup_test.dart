import 'dart:io';

import 'package:day_one_budget/app/persistent_store.dart';
import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/config/app_config.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/household_backup.dart';
import 'package:day_one_budget/core/storage/household_database.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/data/auth_repository.dart';
import 'package:day_one_budget/features/auth/domain/auth_models.dart';
import 'package:day_one_budget/features/backup/data/backup_file_port.dart';
import 'package:day_one_budget/features/backup/presentation/backup_screen.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('successful backup creation records schema, date, and app version',
      () async {
    final desk = await _desk();
    final destination = _backupPath(desk);
    final createdAt = DateTime.utc(2026, 12, 9, 11, 30);
    final report = await exportHouseholdBackup(
      store: desk.store,
      destination: destination,
      createdAt: createdAt,
    );
    expect(report.integrity, 'ok');
    expect(report.schemaVersion, HouseholdDatabase.schemaVersion);
    expect(report.createdAt, createdAt.toIso8601String());
    expect(report.appVersion, AppConfig.version);
    expect(report.households, greaterThan(0));
    expect(File(destination).existsSync(), isTrue);

    final copy = await HouseholdDatabase.openSecondary(
      destination,
      readOnly: true,
    );
    addTearDown(copy.close);
    final version = await copy.rawQuery('PRAGMA user_version');
    expect(version.first.values.first, HouseholdDatabase.schemaVersion);
    final stamped = await copy.query(
      'meta',
      where: 'key = ?',
      whereArgs: [HouseholdDatabase.backupVersionKey],
    );
    expect(stamped.single['value'], AppConfig.version);
  });

  test('backup contains all required household tables', () async {
    final desk = await _desk();
    final destination = _backupPath(desk);
    await exportHouseholdBackup(store: desk.store, destination: destination);
    final copy = await HouseholdDatabase.openSecondary(
      destination,
      readOnly: true,
    );
    addTearDown(copy.close);
    final rows = await copy.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final names = rows.map((row) => row['name']).toSet();
    expect(names, containsAll(householdTableNames));
  });

  test('backup integrity validation accepts a consistent snapshot', () async {
    final desk = await _desk();
    final destination = _backupPath(desk);
    await exportHouseholdBackup(store: desk.store, destination: destination);
    final report = await validateHouseholdBackup(destination);
    expect(report.integrity, 'ok');
    expect(report.schemaVersion, 7);
    expect(report.members, greaterThan(0));
  });

  test('invalid file is rejected and the live database stays unchanged',
      () async {
    final desk = await _desk();
    desk.store.household.name = 'Still North';
    await desk.store.persist();
    final before = await File(desk.path).readAsBytes();
    final junk =
        File('${desk.directory.path}${Platform.pathSeparator}notes.txt');
    await junk.writeAsString('this is not a database');
    await expectLater(
      validateHouseholdBackup(junk.path),
      throwsA(isA<BackupException>()),
    );
    expect(await File(desk.path).readAsBytes(), before);
    expect(desk.store.household.name, 'Still North');
    final live =
        await HouseholdDatabase.openSecondary(desk.path, readOnly: true);
    addTearDown(live.close);
    final names = await live.query('households', columns: ['name']);
    expect(names.map((row) => row['name']), contains('Still North'));
  });

  test('unsupported schema is rejected', () async {
    final desk = await _desk();
    final destination = _backupPath(desk);
    await exportHouseholdBackup(store: desk.store, destination: destination);
    final before = await File(desk.path).readAsBytes();
    final copy = await HouseholdDatabase.openSecondary(
      destination,
      readOnly: false,
    );
    await copy.execute('PRAGMA user_version = 99');
    await copy.close();
    await expectLater(
      validateHouseholdBackup(destination),
      throwsA(
        predicate<BackupException>(
          (error) => error.message.contains('schema 99'),
        ),
      ),
    );
    expect(await File(desk.path).readAsBytes(), before);
  });

  test('restore replaces the household and a failed validation does not',
      () async {
    final desk = await _desk();
    _addExpense(desk.store, 'household-demo', 'exp-market', 4500);
    await desk.store.persist();
    final destination = _backupPath(desk);
    await exportHouseholdBackup(store: desk.store, destination: destination);

    final junk = File('${desk.directory.path}${Platform.pathSeparator}bad.db');
    await junk.writeAsBytes([1, 2, 3, 4]);
    await expectLater(
      restoreHouseholdBackup(store: desk.store, backupPath: junk.path),
      throwsA(isA<BackupException>()),
    );
    expect(desk.store.closeBooks, isNotNull);
    expect(
      desk.store.ledgerFor('household-demo').actualExpenses.single.id,
      'exp-market',
    );

    desk.store.household.name = 'After backup';
    desk.store.ledgerFor('household-demo').actualExpenses.clear();
    await desk.store.persist();
    await restoreHouseholdBackup(store: desk.store, backupPath: destination);
    final reopened =
        await openHouseholdBooks(filePath: desk.path, clock: _clock);
    addTearDown(reopened.store.closeBooks!);
    expect(reopened.store.household.name, 'North House');
    expect(
      reopened.store.ledgerFor('household-demo').actualExpenses.single.id,
      'exp-market',
    );
    expect(
      reopened.store.ledgerFor('household-demo').actualExpenses.single.amount,
      4500,
    );
  });

  test('restore preserves ids and household relationships', () async {
    final desk = await _desk();
    desk.store.createHousehold(
      id: 'household-east',
      name: 'East House',
      country: 'Pakistan',
      currencyCode: 'PKR',
      founderId: 'east-founder',
      founderName: 'Sana',
    );
    desk.store.members.add(
      const HouseholdMember(
        id: 'east-founder',
        name: 'Sana',
        role: AppRole.earner,
        permissions: FamilyPermissions.earnerAdmin,
        householdId: 'household-east',
        pinDigest: 'pin-digest',
      ),
    );
    _addExpense(desk.store, 'household-demo', 'exp-west', 1200);
    _addExpense(desk.store, 'household-east', 'exp-east', 800);
    await desk.store.persist();
    final destination = _backupPath(desk);
    await exportHouseholdBackup(store: desk.store, destination: destination);

    desk.store.extraHouseholds.remove('household-east');
    desk.store.members.removeWhere((member) => member.id == 'east-founder');
    desk.store.ledgerFor('household-demo').actualExpenses.clear();
    await desk.store.persist();

    await restoreHouseholdBackup(store: desk.store, backupPath: destination);
    final reopened =
        await openHouseholdBooks(filePath: desk.path, clock: _clock);
    addTearDown(reopened.store.closeBooks!);
    expect(
        reopened.store.extraHouseholds['household-east']?.name, 'East House');
    expect(
      reopened.store.findMember('east-founder')?.householdId,
      'household-east',
    );
    expect(
      reopened.store.findMember('amina')?.householdId,
      'household-demo',
    );
    expect(
      reopened.store.ledgerFor('household-demo').actualExpenses.single.id,
      'exp-west',
    );
    expect(
      reopened.store.ledgerFor('household-east').actualExpenses.single.id,
      'exp-east',
    );
  });

  test('restore failure rolls back to the previous database', () async {
    final desk = await _desk();
    _addExpense(desk.store, 'household-demo', 'exp-keep', 3200);
    await desk.store.persist();
    final destination = _backupPath(desk);
    await exportHouseholdBackup(store: desk.store, destination: destination);
    desk.store.household.name = 'Should remain';
    _addExpense(desk.store, 'household-demo', 'exp-later', 50);
    await desk.store.persist();

    await expectLater(
      restoreHouseholdBackup(
        store: desk.store,
        backupPath: destination,
        beforeReopen: () async {
          throw StateError('reopen failed');
        },
      ),
      throwsA(
        predicate<BackupException>(
          (error) => error.message.contains('previous household'),
        ),
      ),
    );
    final reopened =
        await openHouseholdBooks(filePath: desk.path, clock: _clock);
    addTearDown(reopened.store.closeBooks!);
    expect(reopened.store.household.name, 'Should remain');
    final ids = reopened.store
        .ledgerFor('household-demo')
        .actualExpenses
        .map((expense) => expense.id)
        .toSet();
    expect(ids, containsAll(['exp-keep', 'exp-later']));
    expect(File(destination).existsSync(), isTrue);
  });

  test('multiple households survive backup and restore', () async {
    final desk = await _desk();
    desk.store.createHousehold(
      id: 'household-south',
      name: 'South House',
      country: 'Pakistan',
      currencyCode: 'PKR',
      founderId: 'south-founder',
      founderName: 'Hira',
    );
    _addExpense(desk.store, 'household-demo', 'exp-north', 100);
    _addExpense(desk.store, 'household-south', 'exp-south', 200);
    await desk.store.persist();
    final destination = _backupPath(desk);
    final report = await exportHouseholdBackup(
      store: desk.store,
      destination: destination,
    );
    expect(report.households, 2);

    desk.store.household.name = 'North changed';
    desk.store.extraHouseholds['household-south']!.name = 'South changed';
    await desk.store.persist();
    await restoreHouseholdBackup(store: desk.store, backupPath: destination);
    final reopened =
        await openHouseholdBooks(filePath: desk.path, clock: _clock);
    addTearDown(reopened.store.closeBooks!);
    expect(reopened.store.household.name, 'North House');
    expect(
        reopened.store.extraHouseholds['household-south']?.name, 'South House');
    expect(
      reopened.store.ledgerFor('household-south').actualExpenses.single.amount,
      200,
    );
    expect(
      reopened.store.ledgerFor('household-demo').actualExpenses.single.id,
      'exp-north',
    );
  });

  test('secure token and password are not exported', () async {
    final desk = await _desk();
    final tokens = MemoryTokenStore();
    final auth = MockAuthRepository(desk.store, tokens);
    const password = 'House1234';
    final registered = await auth.register(const RegisterRequest(
      fullName: 'Sana Khan',
      email: 'sana@example.com',
      password: password,
      acceptedTerms: true,
    ));
    await auth.verifyEmail(
      email: 'sana@example.com',
      code: registered.mockCode!,
    );
    await auth.createFamily(familyName: 'Khan House', founderPin: '2468');
    final token = await tokens.readToken();
    expect(token, isNotNull);
    final destination = _backupPath(desk);
    await exportHouseholdBackup(store: desk.store, destination: destination);
    final bytes = await File(destination).readAsBytes();
    final text = String.fromCharCodes(bytes);
    expect(text.contains(token!), isFalse);
    expect(text.contains(password), isFalse);
    expect(text.contains('fbai.'), isFalse);
    expect(await tokens.readToken(), token);
  });

  test('app session is restored from the backup on the same device', () async {
    final desk = await _desk();
    final tokens = MemoryTokenStore();
    final auth = MockAuthRepository(desk.store, tokens);
    final registered = await auth.register(const RegisterRequest(
      fullName: 'Sana Khan',
      email: 'sana@example.com',
      password: 'House1234',
      acceptedTerms: true,
    ));
    await auth.verifyEmail(
      email: 'sana@example.com',
      code: registered.mockCode!,
    );
    final created = await auth.createFamily(
      familyName: 'Khan House',
      founderPin: '2468',
    );
    desk.store.currentMemberId = 'amina';
    await desk.store.persist();
    final token = (await tokens.readToken())!;
    final destination = _backupPath(desk);
    await exportHouseholdBackup(store: desk.store, destination: destination);

    desk.store.currentMemberId = 'omar';
    desk.store.household.name = 'Temporary';
    await desk.store.persist();
    await restoreHouseholdBackup(store: desk.store, backupPath: destination);
    expect(await tokens.readToken(), token);

    final reopened =
        await openHouseholdBooks(filePath: desk.path, clock: _clock);
    addTearDown(reopened.store.closeBooks!);
    expect(reopened.store.currentMemberId, 'amina');
    expect(reopened.store.household.name, 'North House');
    final revived = MockAuthRepository(reopened.store, tokens);
    final session = await revived.restore(token);
    expect(session?.user.id, registered.user.id);
    expect(session?.family?.householdId, created.family!.householdId);
    expect(session?.family?.name, 'Khan House');

    final container = ProviderContainer(overrides: [
      mockStoreProvider.overrideWithValue(reopened.store),
    ]);
    addTearDown(container.dispose);
    container.read(sessionControllerProvider);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(sessionControllerProvider)?.member.id, 'amina');
  });

  testWidgets('backup screen explains that the file contains financial data',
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
    expect(find.byKey(const Key('backup-sensitive')), findsOneWidget);
    expect(find.textContaining('sensitive financial data'), findsOneWidget);
    expect(find.byKey(const Key('backup-create')), findsOneWidget);
    expect(find.byKey(const Key('backup-restore')), findsOneWidget);
    expect(find.text('No backup saved yet.'), findsOneWidget);
  });
}

DateTime _clock() => DateTime(2026, 12, 8);

class _Desk {
  _Desk(this.store, this.path, this.directory);

  final MockHouseholdStore store;
  final String path;
  final Directory directory;
}

Future<_Desk> _desk() async {
  final directory = await Directory.systemTemp.createTemp('salary_backup_');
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

String _backupPath(_Desk desk) =>
    '${desk.directory.path}${Platform.pathSeparator}family-backup.db';

void _addExpense(
  MockHouseholdStore store,
  String householdId,
  String id,
  int amount,
) {
  store.ledgerFor(householdId).actualExpenses.add(
        ActualExpense(
          id: id,
          householdId: householdId,
          salaryCycleId: '2026-12-07',
          title: 'Market',
          category: ExpenseCategory.groceries,
          amount: amount,
          currencyCode: 'PKR',
          expenseDate: DateTime(2026, 12, 8),
          paymentMethod: ExpensePaymentMethod.cash,
          createdByMemberId: 'amina',
          createdAt: DateTime(2026, 12, 8),
          updatedAt: DateTime(2026, 12, 8),
        ),
      );
}

class _IdlePort implements BackupFilePort {
  @override
  Future<String?> chooseDestination() async => null;

  @override
  Future<String?> chooseSource() async => null;
}
