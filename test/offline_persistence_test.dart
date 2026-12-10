import 'dart:io';

import 'package:day_one_budget/app/persistent_store.dart';
import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/household_database.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/data/auth_repository.dart';
import 'package:day_one_budget/features/auth/domain/auth_models.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/notifications/data/notifications_repository.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';
import 'package:day_one_budget/features/reports/data/reports_repository.dart';
import 'package:day_one_budget/features/reports/domain/household_report.dart';
import 'package:day_one_budget/features/salary_planner/data/actual_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/recurring_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/session/data/session_repository.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('registration, login, and logout survive a restart without the password',
      () async {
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
    final token = await tokens.readToken();
    expect(token, isNotNull);
    await desk.store.closeBooks!.call();

    final reopened = await openHouseholdBooks(filePath: desk.path, clock: _clock);
    addTearDown(reopened.store.closeBooks!);
    final savedAccounts = reopened.store.localAccounts['accounts'] as List;
    for (final item in savedAccounts) {
      final record = Map<String, dynamic>.from(item as Map);
      expect(record.containsKey('password'), isFalse);
      expect(record.containsKey('token'), isFalse);
      expect(record['passwordDigest'], isNot('House1234'));
      expect(record['tokenDigest'], isNot(token));
    }

    final revived = MockAuthRepository(reopened.store, tokens);
    final session = await revived.restore(token!);
    expect(session, isNotNull);
    expect(session!.user.id, registered.user.id);
    expect(session.user.email, 'sana@example.com');
    expect(session.user.emailVerified, isTrue);
    expect(session.family!.householdId, created.family!.householdId);
    expect(session.family!.name, 'Khan House');

    await revived.signOut();
    expect(await tokens.readToken(), isNull);
    expect(reopened.store.currentMemberId, isNull);
    final signedOut = MockAuthRepository(reopened.store, tokens);
    expect(await signedOut.restore(token), isNull);
    final again = await signedOut.signIn(
      const LoginRequest(email: 'sana@example.com', password: 'House1234'),
    );
    expect(again.user.id, registered.user.id);
    expect(again.family!.householdId, created.family!.householdId);
  });

  test('the selected member is restored and switching households sticks',
      () async {
    final desk = await _desk();
    final session = MockSessionRepository(desk.store, MemoryTokenStore());
    await session.signIn('amina', pin: '2580');
    await session.signIn('omar', pin: '1470');
    await desk.store.closeBooks!.call();

    final reopened = await openHouseholdBooks(filePath: desk.path, clock: _clock);
    addTearDown(reopened.store.closeBooks!);
    expect(reopened.store.currentMemberId, 'omar');
    final container = ProviderContainer(overrides: [
      mockStoreProvider.overrideWithValue(reopened.store),
    ]);
    addTearDown(container.dispose);
    expect(container.read(sessionControllerProvider), isNull);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(sessionControllerProvider)?.member.id, 'omar');
    expect(
      container.read(sessionControllerProvider)?.member.householdId,
      'household-demo',
    );

    await MockSessionRepository(reopened.store, MemoryTokenStore()).signOut();
    await reopened.store.closeBooks!.call();
    final signedOut = await openHouseholdBooks(filePath: desk.path, clock: _clock);
    addTearDown(signedOut.store.closeBooks!);
    expect(signedOut.store.currentMemberId, isNull);
  });

  test('expenses, recurring templates, reports, and notifications reopen once',
      () async {
    final desk = await _desk();
    final store = desk.store;
    store.currentMemberId = 'amina';
    final amina = AppSession(member: store.findMember('amina')!);
    final expense = await MockActualExpenseRepository(store).create(
      actor: amina,
      title: 'Market fruit',
      amount: 900,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    final template = await RecurringExpenseRepository(store).create(
      actor: amina,
      name: 'Milk',
      amount: 2000,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.monthly,
      startDate: DateTime(2026, 12, 1),
      dueDay: 7,
    );
    await MockNotificationsRepository(store).savePreference(
      const NotificationPreference(
        householdId: 'household-demo',
        memberId: 'amina',
        dueSoon: false,
      ),
    );
    await store.closeBooks!.call();

    final reopened = await openHouseholdBooks(filePath: desk.path, clock: _clock);
    addTearDown(reopened.store.closeBooks!);
    final book = reopened.store.ledgerFor('household-demo');
    expect(book.actualExpenses.map((item) => item.id), [expense.id]);
    expect(
      book.templates.where((item) => item.id == template.id),
      hasLength(1),
    );
    expect(
      book.notificationPreferences.singleWhere((item) => item.memberId == 'amina').dueSoon,
      isFalse,
    );
    reopened.store.currentMemberId = 'amina';
    final report = await MockReportsRepository(
      reopened.store,
      MockSalaryPlannerRepository(reopened.store),
    ).load(actor: amina, range: ReportRange.current);
    expect(report.range, ReportRange.current);
    expect(report.cycles, isNotEmpty);

    final hira = AppSession(member: reopened.store.findMember('hira')!);
    final before = book.actualExpenses.length;
    await expectLater(
      MockActualExpenseRepository(reopened.store).create(
        actor: hira,
        title: 'Not allowed',
        amount: 100,
        category: ExpenseCategory.groceries,
        expenseDate: DateTime(2026, 12, 8),
        paymentMethod: ExpensePaymentMethod.cash,
        currencyCode: 'PKR',
      ),
      throwsA(isA<PermissionDeniedException>()),
    );
    expect(book.actualExpenses, hasLength(before));
  });

  test('a failed save keeps the previous accounts and ledger', () async {
    final desk = await _desk();
    final tokens = MemoryTokenStore();
    final auth = MockAuthRepository(desk.store, tokens);
    await auth.register(const RegisterRequest(
      fullName: 'Sana Khan',
      email: 'sana@example.com',
      password: 'House1234',
      acceptedTerms: true,
    ));
    desk.database.failNextSave = true;
    await expectLater(
      auth.register(const RegisterRequest(
        fullName: 'Ali Raza',
        email: 'ali@example.com',
        password: 'House5678',
        acceptedTerms: true,
      )),
      throwsA(isA<StateError>()),
    );
    await desk.store.closeBooks!.call();

    final reopened = await openHouseholdBooks(filePath: desk.path, clock: _clock);
    addTearDown(reopened.store.closeBooks!);
    final revived = MockAuthRepository(reopened.store, MemoryTokenStore());
    final sana = await revived.signIn(
      const LoginRequest(email: 'sana@example.com', password: 'House1234'),
    );
    expect(sana.user.email, 'sana@example.com');
    await expectLater(
      revived.signIn(
        const LoginRequest(email: 'ali@example.com', password: 'House5678'),
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test('a damaged database file is left in place', () async {
    final directory = await Directory.systemTemp.createTemp('salary_corrupt_');
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final path = '${directory.path}${Platform.pathSeparator}household.db';
    await File(path).writeAsBytes(List<int>.filled(64, 7));
    await expectLater(
      openHouseholdBooks(filePath: path, clock: _clock),
      throwsA(anything),
    );
    expect(File(path).existsSync(), isTrue);
    expect(await File(path).length(), 64);
  });
}

DateTime _clock() => DateTime(2026, 12, 8);

class _Desk {
  _Desk(this.store, this.database, this.path, this.directory);

  final MockHouseholdStore store;
  final HouseholdDatabase database;
  final String path;
  final Directory directory;
}

Future<_Desk> _desk() async {
  final directory = await Directory.systemTemp.createTemp('salary_offline_');
  final path = '${directory.path}${Platform.pathSeparator}household.db';
  final books = await openHouseholdBooks(filePath: path, clock: _clock);
  final desk = _Desk(books.store, books.database, path, directory);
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
