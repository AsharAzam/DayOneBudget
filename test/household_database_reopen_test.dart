import 'dart:io';

import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/household_database.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/salary_planner/data/independent_salary_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('saved salary books survive closing and reopening the database', () async {
    final directory = await Directory.systemTemp.createTemp('salary_day_db_');
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final path = '${directory.path}${Platform.pathSeparator}household.db';
    final source = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    source.currentMemberId = 'amina';
    final actor = AppSession(member: source.findMember('amina')!);
    final salary = MockIndependentSalaryRepository(source);
    final planner = MockSalaryPlannerRepository(source);

    final plan = await planner.currentPlan();
    expect(plan.cycle.id, '2026-12-07');
    expect(plan.cycle.id.contains(':'), isFalse);

    final opened = await salary.openCurrent(actor: actor, earnerId: 'amina');
    expect(opened.id, 'household-demo:amina:2026-12-07');
    await salary.recordPayment(
      actor: actor,
      earnerId: 'amina',
      amount: 4000,
      receivedDate: DateTime(2026, 12, 9),
    );
    await salary.scheduleSalaryChange(
      actor: actor,
      memberId: 'amina',
      amount: 50000,
      salaryDay: 7,
      frequency: SalaryFrequency.weekly,
      anchorDate: DateTime(2027, 1, 7),
      effectiveFrom: DateTime(2027, 1, 7),
    );
    await salary.recordPayment(
      actor: actor,
      earnerId: 'amina',
      amount: 5000,
      receivedDate: DateTime(2027, 1, 10),
    );
    source.activeLedger.templates.add(RecurringExpenseTemplate(
      id: 'weekly-market',
      name: 'Market',
      defaultAmount: 2000,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.weekly,
      anchorDate: DateTime(2026, 12, 1),
    ));
    source.activeLedger.templates.add(RecurringExpenseTemplate(
      id: 'biweekly-fuel',
      name: 'Fuel',
      defaultAmount: 3000,
      category: ExpenseCategory.transport,
      frequency: RecurrenceFrequency.biweekly,
      anchorDate: DateTime(2026, 12, 1),
    ));
    source.activeLedger.templates.add(RecurringExpenseTemplate(
      id: 'daily-milk',
      name: 'Milk',
      defaultAmount: 200,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.daily,
      anchorDate: DateTime(2026, 12, 1),
    ));
    final occurrences = await salary.ensureOccurrences(
      actor: actor,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    final occurrenceIds = occurrences.map((item) => item.id).toSet();
    final issued = source.ids.issued;
    final weeklyId = source.activeLedger.earnerCycles.keys
        .singleWhere((id) => id.contains(':weekly:'));

    final database = await HouseholdDatabase.open(path);
    await database.saveStore(source);
    await database.close();

    final reopened = await HouseholdDatabase.open(path);
    final restored = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    restored.currentMemberId = 'amina';
    await reopened.loadInto(restored);
    await reopened.close();

    final book = restored.activeLedger;
    final monthly = book.earnerCycles['household-demo:amina:2026-12-07']!;
    expect(monthly.id, opened.id);
    expect(monthly.frequency, SalaryFrequency.monthly);
    expect(monthly.start, DateTime(2026, 12, 7));
    expect(monthly.end, DateTime(2027, 1, 7));
    expect(monthly.expectedSalary, 250000);
    expect(monthly.frozenAt, DateTime(2026, 12, 8));
    expect(monthly.id.contains(':weekly:'), isFalse);

    final weekly = book.earnerCycles[weeklyId]!;
    expect(weekly.id, 'household-demo:amina:weekly:2027-01-07');
    expect(weekly.frequency, SalaryFrequency.weekly);
    expect(weekly.start, DateTime(2027, 1, 7));
    expect(weekly.end, DateTime(2027, 1, 14));
    expect(weekly.expectedSalary, 50000);

    final householdCycle = book.recordedCycles['2026-12-07']!;
    expect(householdCycle.id, '2026-12-07');
    expect(householdCycle.start, DateTime(2026, 12, 7));
    expect(householdCycle.end, DateTime(2027, 1, 7));
    expect(book.cycleExpenses.map((item) => item.id), contains('2026-12-07:rent'));

    final snapshot = book.recurringSnapshots['2026-12-07']!;
    expect(snapshot.map((item) => item.templateId), [
      'rent',
      'utilities',
      'groceries',
      'school',
      'transport',
    ]);
    expect(snapshot.map((item) => item.templateId), isNot(contains('weekly-market')));
    expect(snapshot.firstWhere((item) => item.templateId == 'rent').amount, 80000);

    final market = book.templates.firstWhere((item) => item.id == 'weekly-market');
    expect(market.frequency, RecurrenceFrequency.weekly);
    expect(market.anchorDate, DateTime(2026, 12, 1));
    final fuel = book.templates.firstWhere((item) => item.id == 'biweekly-fuel');
    expect(fuel.frequency, RecurrenceFrequency.biweekly);
    expect(fuel.anchorDate, DateTime(2026, 12, 1));
    final milk = book.templates.firstWhere((item) => item.id == 'daily-milk');
    expect(milk.frequency, RecurrenceFrequency.daily);
    expect(milk.anchorDate, DateTime(2026, 12, 1));

    final weeklyRevision = book.salaryRevisions.last;
    expect(weeklyRevision.frequency, SalaryFrequency.weekly);
    expect(weeklyRevision.anchorDate, DateTime(2027, 1, 7));
    expect(weeklyRevision.effectiveFrom, DateTime(2027, 1, 7));
    expect(weeklyRevision.amount, 50000);
    expect(
      book.salaryRevisions.first.frequency,
      SalaryFrequency.monthly,
    );
    final amina = restored.household.earners.single;
    expect(amina.frequency, SalaryFrequency.monthly);
    expect(amina.salaryDay, 7);
    expect(amina.expectedAmount, 250000);
    expect(restored.household.salaryDay, 7);

    expect(book.salaryPayments, hasLength(2));
    expect(
      book.salaryPayments.map((item) => item.earnerCycleId),
      containsAll([monthly.id, weekly.id]),
    );
    expect(book.recurringOccurrences.map((item) => item.id).toSet(), occurrenceIds);
    expect(restored.ids.issued, issued);

    final restoredSalary = MockIndependentSalaryRepository(restored);
    final restoredActor = AppSession(member: restored.findMember('amina')!);
    final current = await restoredSalary.cycleOn(
      actor: restoredActor,
      earnerId: 'amina',
      date: DateTime(2026, 12, 8),
    );
    final next = await restoredSalary.cycleOn(
      actor: restoredActor,
      earnerId: 'amina',
      date: DateTime(2027, 1, 10),
    );
    expect(current.id, monthly.id);
    expect(current.frequency, SalaryFrequency.monthly);
    expect(current.expectedSalary, 250000);
    expect(next.id, weekly.id);
    expect(next.start, DateTime(2027, 1, 7));
    expect(next.end, DateTime(2027, 1, 14));
    expect(next.expectedSalary, 50000);
    final again = await restoredSalary.ensureOccurrences(
      actor: restoredActor,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(again.map((item) => item.id).toSet(), occurrenceIds);
    expect(book.recurringOccurrences, hasLength(occurrenceIds.length));
    final nextId = restored.ids.next('salary-revision');
    expect(nextId, 'salary-revision-${issued + 1}');
  });
}
