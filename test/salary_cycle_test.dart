import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const calculator = SalaryCycleCalculator();
  const service = SalaryPlannerService();
  const rent = RecurringExpenseTemplate(
    id: 'rent',
    name: 'Rent',
    defaultAmount: 80000,
    category: ExpenseCategory.rent,
  );
  const school = RecurringExpenseTemplate(
    id: 'school',
    name: 'School fees',
    defaultAmount: 25000,
    category: ExpenseCategory.education,
  );

  SalaryCycle cycleOn(DateTime date, {int salaryDay = 7}) {
    return calculator.cycleContaining(
        salaryDay: salaryDay, income: 250000, date: date);
  }

  test('salary cycle runs from salary date to the next salary date', () {
    final cycle = cycleOn(DateTime(2026, 12, 7));
    expect(cycle.start, DateTime(2026, 12, 7));
    expect(cycle.end, DateTime(2027, 1, 7));
    expect(cycle.contains(DateTime(2026, 12, 31)), isTrue);
    expect(cycle.contains(DateTime(2027, 1, 7)), isFalse);
  });

  test('salary day clamps to the last day of a short month', () {
    final february = cycleOn(DateTime(2026, 2, 15), salaryDay: 31);
    expect(february.start, DateTime(2026, 1, 31));
    expect(february.end, DateTime(2026, 2, 28));

    final onClampedDay = cycleOn(DateTime(2026, 2, 28), salaryDay: 31);
    expect(onClampedDay.start, DateTime(2026, 2, 28));
    expect(onClampedDay.end, DateTime(2026, 3, 31));

    final march = cycleOn(DateTime(2026, 3, 31), salaryDay: 31);
    expect(march.start, DateTime(2026, 3, 31));
    expect(march.end, DateTime(2026, 4, 30));

    final leap = cycleOn(DateTime(2024, 2, 15), salaryDay: 31);
    expect(leap.end, DateTime(2024, 2, 29));
  });

  test('recurring expenses populate a cycle once', () {
    final cycle = cycleOn(DateTime(2026, 12, 7));
    final first = service.materialize(
      cycle: cycle,
      templates: const [rent, school],
      existing: const [],
    );
    final second = service.materialize(
      cycle: cycle,
      templates: const [rent, school],
      existing: first,
    );
    expect(first, hasLength(2));
    expect(second, hasLength(2));
    expect(first.map((expense) => expense.templateId), ['rent', 'school']);
    expect(first.every((expense) => expense.isRecurringInstance), isTrue);
  });

  test('editing a cycle expense leaves the future default unchanged', () {
    final cycle = cycleOn(DateTime(2026, 12, 7));
    final next = cycleOn(DateTime(2027, 1, 7));
    final current = service.materialize(
      cycle: cycle,
      templates: const [rent, school],
      existing: const [],
    );
    final rentExpense =
        current.firstWhere((expense) => expense.templateId == 'rent');
    final edited = service.editAmount(
      expense: rentExpense,
      template: rent,
      newAmount: 81000,
      updateFutureAmount: false,
    );
    expect(edited.template, isNull);
    expect(edited.expense.amount, 81000);

    final replaced = [
      for (final expense in current)
        if (expense.id == rentExpense.id) edited.expense else expense,
    ];
    final following = service.materialize(
      cycle: next,
      templates: const [rent, school],
      existing: replaced,
    );
    expect(
        following.firstWhere((expense) => expense.templateId == 'rent').amount,
        80000);
    expect(
        replaced.firstWhere((expense) => expense.templateId == 'school').amount,
        25000);
  });

  test('update future amount changes only the recurring default', () {
    final december = cycleOn(DateTime(2026, 12, 7));
    final january = cycleOn(DateTime(2027, 1, 7));
    final february = cycleOn(DateTime(2027, 2, 7));
    final current = service.materialize(
      cycle: december,
      templates: const [rent],
      existing: const [],
    );
    final edited = service.editAmount(
      expense: current.single,
      template: rent,
      newAmount: 90000,
      updateFutureAmount: true,
    );
    expect(edited.template?.defaultAmount, 90000);
    expect(edited.expense.amount, 90000);

    final januaryExpenses = service.materialize(
      cycle: january,
      templates: [edited.template!],
      existing: [edited.expense],
    );
    final januaryRent = januaryExpenses.single;
    final februaryExpenses = service.materialize(
      cycle: february,
      templates: [edited.template!],
      existing: [edited.expense, januaryRent],
    );
    expect(januaryRent.amount, 90000);
    expect(februaryExpenses.single.amount, 90000);
    expect(edited.expense.cycleId, december.id);
    expect(edited.expense.amount, 90000);
  });
}
