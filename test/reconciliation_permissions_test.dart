import 'package:day_one_budget/app/persistent_store.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/salary_planner/data/recurring_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 12, 8);

  MockHouseholdStore books() {
    return MockHouseholdStore(clock: () => today);
  }

  Map<String, Map<String, dynamic>> permissionMaps(MockHouseholdStore store) {
    return {
      for (final member in store.members)
        member.id: member.permissions.toJson(),
    };
  }

  void denyEveryExpenseManager(MockHouseholdStore store) {
    for (var index = 0; index < store.members.length; index++) {
      final member = store.members[index];
      store.members[index] = member.copyWith(
        permissions: member.permissions.copyWith(canManageExpenses: false),
      );
    }
  }

  void addWrongRent(HouseholdLedger ledger) {
    ledger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-demo:rent:2026-12-07',
      householdId: 'household-demo',
      templateId: 'rent',
      name: 'Wrong',
      amount: 1111,
      categoryName: 'rent',
      dueDate: DateTime(2026, 12, 7),
    ));
  }

  RecurringOccurrence occurrence(HouseholdLedger ledger, String id) {
    return ledger.recurringOccurrences.singleWhere((item) => item.id == id);
  }

  String revisionStamp(HouseholdLedger ledger) {
    return [
      for (final revision in ledger.templateRevisions)
        '${revision.id}|${revision.householdId}|${revision.templateId}|'
        '${revision.name}|${revision.amount}|${revision.dueDay}',
    ].join('\n');
  }

  HouseholdLedger eastLedger(MockHouseholdStore store) {
    store.createHousehold(
      id: 'household-east',
      name: 'East House',
      country: 'Pakistan',
      currencyCode: 'PKR',
      founderId: 'east-noor',
      founderName: 'Noor',
    );
    store.members.add(const HouseholdMember(
      id: 'east-noor',
      name: 'Noor',
      role: AppRole.householdMember,
      permissions: FamilyPermissions.householdLimited,
      householdId: 'household-east',
    ));
    final ledger = store.ledgerFor('household-east');
    ledger.templateRevisions.add(RecurringTemplateRevision(
      id: 'east-milk-rev',
      householdId: 'household-east',
      templateId: 'milk',
      effectiveFrom: DateTime(2026, 12, 1),
      name: 'Milk',
      amount: 4000,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.monthly,
      dueDay: 7,
    ));
    ledger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-east:milk:2026-12-07',
      householdId: 'household-east',
      templateId: 'milk',
      name: 'Wrong',
      amount: 50,
      categoryName: 'groceries',
      dueDate: DateTime(2026, 12, 7),
    ));
    return ledger;
  }

  test('a household with no expense manager is still reconciled', () async {
    final store = books();
    denyEveryExpenseManager(store);
    store.currentMemberId = 'hira';
    addWrongRent(store.ledgerFor('household-demo'));
    final before = permissionMaps(store);

    await reconcileRestoredBooks(store);

    final rent = occurrence(
      store.ledgerFor('household-demo'),
      'household-demo:rent:2026-12-07',
    );
    expect(rent.name, 'Rent');
    expect(rent.amount, 80000);
    expect(rent.needsReview, isFalse);
    expect(store.currentMemberId, 'hira');
    expect(permissionMaps(store), before);
    expect(
      store.members.every((member) => !member.permissions.canManageExpenses),
      isTrue,
    );
  });

  test('a member without expense permission keeps those permissions', () async {
    final store = books();
    store.currentMemberId = 'hira';
    addWrongRent(store.ledgerFor('household-demo'));
    final before = permissionMaps(store);
    expect(store.findMember('hira')!.permissions.canManageExpenses, isFalse);
    expect(store.findMember('amina')!.permissions.canManageExpenses, isTrue);

    await reconcileRestoredBooks(store);

    expect(permissionMaps(store), before);
    expect(store.currentMemberId, 'hira');
    expect(
      occurrence(
        store.ledgerFor('household-demo'),
        'household-demo:rent:2026-12-07',
      ).amount,
      80000,
    );
  });

  test('restored households are reconciled independently', () async {
    final store = books();
    denyEveryExpenseManager(store);
    store.currentMemberId = 'zayn';
    addWrongRent(store.ledgerFor('household-demo'));
    final east = eastLedger(store);

    await reconcileRestoredBooks(store);

    expect(
      occurrence(
        store.ledgerFor('household-demo'),
        'household-demo:rent:2026-12-07',
      ).amount,
      80000,
    );
    expect(
      occurrence(east, 'household-east:milk:2026-12-07').amount,
      4000,
    );
    expect(
      occurrence(east, 'household-east:milk:2026-12-07').name,
      'Milk',
    );
    expect(
      store.ledgerFor('household-demo').recurringOccurrences.where(
            (item) => item.householdId == 'household-east',
          ),
      isEmpty,
    );
    expect(
      east.recurringOccurrences.where(
        (item) => item.householdId == 'household-demo',
      ),
      isEmpty,
    );
  });

  test('one household failure still reconciles the others', () async {
    final store = books();
    denyEveryExpenseManager(store);
    store.currentMemberId = 'hira';
    addWrongRent(store.ledgerFor('household-demo'));
    final east = eastLedger(store);
    var saves = 0;
    store.writeBooks = () async {
      saves++;
      if (saves == 1) throw StateError('demo disk');
    };

    await reconcileRestoredBooks(store);

    expect(
      occurrence(
        store.ledgerFor('household-demo'),
        'household-demo:rent:2026-12-07',
      ).amount,
      1111,
    );
    expect(occurrence(east, 'household-east:milk:2026-12-07').amount, 4000);
    expect(store.currentMemberId, 'hira');
    expect(saves, 2);
  });

  test('reconciling one household leaves the other household unchanged', () async {
    final store = books();
    store.currentMemberId = 'hira';
    final demo = store.ledgerFor('household-demo');
    addWrongRent(demo);
    demo.templateRevisions.insert(
      0,
      RecurringTemplateRevision(
        id: 'east-rent-in-demo-ledger',
        householdId: 'household-east',
        templateId: 'rent',
        effectiveFrom: DateTime(2026, 12, 1),
        name: 'East Rent',
        amount: 1,
        category: ExpenseCategory.rent,
        frequency: RecurrenceFrequency.monthly,
        dueDay: 7,
      ),
    );
    demo.recurringOccurrences.add(RecurringOccurrence(
      id: 'misfiled-east-rent',
      householdId: 'household-east',
      templateId: 'rent',
      name: 'Foreign rent',
      amount: 2222,
      categoryName: 'rent',
      dueDate: DateTime(2026, 12, 7),
    ));
    final east = eastLedger(store);
    east.templateRevisions.insert(
      0,
      RecurringTemplateRevision(
        id: 'demo-milk-in-east-ledger',
        householdId: 'household-demo',
        templateId: 'milk',
        effectiveFrom: DateTime(2026, 12, 1),
        name: 'Stolen',
        amount: 9,
        category: ExpenseCategory.groceries,
        frequency: RecurrenceFrequency.monthly,
        dueDay: 7,
      ),
    );
    east.recurringOccurrences.add(RecurringOccurrence(
      id: 'misfiled-demo-rent',
      householdId: 'household-demo',
      templateId: 'rent',
      name: 'Demo rent',
      amount: 3333,
      categoryName: 'rent',
      dueDate: DateTime(2026, 12, 7),
    ));
    final demoRevisions = revisionStamp(demo);
    final eastRevisions = revisionStamp(east);
    final eastOccurrences = [
      for (final item in east.recurringOccurrences) '${item.id}|${item.amount}|${item.name}|${item.needsReview}',
    ];

    await RecurringExpenseRepository(store).reconcileHistory(
      householdId: 'household-demo',
    );

    expect(occurrence(demo, 'household-demo:rent:2026-12-07').name, 'Rent');
    expect(occurrence(demo, 'household-demo:rent:2026-12-07').amount, 80000);
    final foreign = occurrence(demo, 'misfiled-east-rent');
    expect(foreign.amount, 2222);
    expect(foreign.name, 'Foreign rent');
    expect(foreign.needsReview, isFalse);
    expect(revisionStamp(demo), demoRevisions);
    expect(revisionStamp(east), eastRevisions);
    expect(
      [
        for (final item in east.recurringOccurrences)
          '${item.id}|${item.amount}|${item.name}|${item.needsReview}',
      ],
      eastOccurrences,
    );
    await expectLater(
      RecurringExpenseRepository(store).reconcileHistory(
        householdId: 'household-missing',
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(store.extraHouseholds.containsKey('household-missing'), isFalse);
    expect(occurrence(demo, 'household-demo:rent:2026-12-07').amount, 80000);
  });

  test('user-facing recurring operations still enforce permissions', () async {
    final store = books();
    store.currentMemberId = 'amina';
    final repo = RecurringExpenseRepository(store);
    final hira = AppSession(member: store.findMember('hira')!);
    final rent = store.templates.singleWhere((item) => item.id == 'rent');

    await expectLater(
      repo.create(
        actor: hira,
        name: 'Tea',
        amount: 10,
        category: ExpenseCategory.groceries,
        frequency: RecurrenceFrequency.daily,
        startDate: today,
      ),
      throwsA(isA<PermissionDeniedException>()),
    );
    await expectLater(
      repo.update(
        actor: hira,
        templateId: 'rent',
        name: 'Rent',
        amount: 1,
        category: ExpenseCategory.rent,
        frequency: RecurrenceFrequency.monthly,
        startDate: DateTime(2026, 12, 1),
        dueDay: 7,
      ),
      throwsA(isA<PermissionDeniedException>()),
    );
    await expectLater(
      repo.pause(actor: hira, templateId: 'rent'),
      throwsA(isA<PermissionDeniedException>()),
    );
    await expectLater(
      repo.resume(actor: hira, templateId: 'rent'),
      throwsA(isA<PermissionDeniedException>()),
    );
    await expectLater(
      repo.delete(actor: hira, templateId: 'rent'),
      throwsA(isA<PermissionDeniedException>()),
    );
    await expectLater(
      repo.list(actor: hira),
      throwsA(isA<PermissionDeniedException>()),
    );

    store.members.add(const HouseholdMember(
      id: 'east-admin',
      name: 'Noor',
      role: AppRole.earner,
      permissions: FamilyPermissions.earnerAdmin,
      householdId: 'household-east',
    ));
    await expectLater(
      repo.update(
        actor: AppSession(member: store.findMember('east-admin')!),
        templateId: 'rent',
        name: 'Rent',
        amount: 1,
        category: ExpenseCategory.rent,
        frequency: RecurrenceFrequency.monthly,
        startDate: DateTime(2026, 12, 1),
        dueDay: 7,
      ),
      throwsA(isA<PermissionDeniedException>()),
    );

    final stored = store.templates.singleWhere((item) => item.id == 'rent');
    expect(stored.defaultAmount, rent.defaultAmount);
    expect(stored.active, isTrue);
    expect(stored.archived, isFalse);
    expect(store.templates.any((item) => item.name == 'Tea'), isFalse);
    expect(store.currentMemberId, 'amina');
  });

  test('a failed reconciliation rolls back and the next startup retries', () async {
    final store = books();
    denyEveryExpenseManager(store);
    store.currentMemberId = 'hira';
    addWrongRent(store.ledgerFor('household-demo'));
    final before = permissionMaps(store);
    store.writeBooks = () async => throw StateError('disk');

    await expectLater(
      RecurringExpenseRepository(store).reconcileHistory(
        householdId: 'household-demo',
      ),
      throwsA(isA<StateError>()),
    );
    expect(
      occurrence(
        store.ledgerFor('household-demo'),
        'household-demo:rent:2026-12-07',
      ).amount,
      1111,
    );
    expect(permissionMaps(store), before);
    expect(store.currentMemberId, 'hira');

    store.writeBooks = null;
    await reconcileRestoredBooks(store);

    expect(
      occurrence(
        store.ledgerFor('household-demo'),
        'household-demo:rent:2026-12-07',
      ).amount,
      80000,
    );
    expect(permissionMaps(store), before);
    expect(store.currentMemberId, 'hira');
  });
}
