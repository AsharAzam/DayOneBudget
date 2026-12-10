import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/home/presentation/home_screen.dart';
import 'package:day_one_budget/features/salary_planner/data/independent_salary_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_settings_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/presentation/earner_cycles_screen.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the salary cycles screen previews cycles without freezing them', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kit = await _kit();
    await kit.settings.addEarnerSalary(
      actor: kit.amina,
      memberId: 'omar',
      amount: 40000,
      salaryDay: 20,
    );
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: kit.container,
      child: const MaterialApp(home: EarnerCyclesScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('earner-option-amina')), findsOneWidget);
    expect(find.textContaining('7 Nov 2026 to 7 Dec 2026'), findsOneWidget);
    expect(kit.store.activeLedger.earnerCycles, isEmpty);

    await tester.tap(find.byKey(const Key('salary-cycles-refresh')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(kit.store.activeLedger.earnerCycles, isEmpty);

    await tester.tap(find.byKey(const Key('cycle-next')));
    await tester.pump();
    expect(find.textContaining('7 Dec 2026 to 7 Jan 2027'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cycle-next')));
    await tester.pump();
    expect(find.textContaining('7 Jan 2027 to 7 Feb 2027'), findsOneWidget);
    expect(kit.store.activeLedger.earnerCycles, isEmpty);

    await tester.tap(find.byKey(const Key('earner-option-omar')));
    await tester.pump();
    expect(find.textContaining('20 Dec 2026 to 20 Jan 2027'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cycle-previous')));
    await tester.pump();
    expect(find.textContaining('20 Nov 2026 to 20 Dec 2026'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cycle-previous')));
    await tester.pump();
    expect(find.textContaining('20 Oct 2026 to 20 Nov 2026'), findsOneWidget);
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
  });

  test('other income keeps the selected dates and does not duplicate the record', () async {
    final kit = await _kit();
    final expected = await kit.salary.recordOtherIncome(
      actor: kit.amina,
      kind: OtherIncomeKind.freelance,
      amount: 7000,
      receivedDate: DateTime(2026, 12, 20),
      expectedDate: DateTime(2026, 12, 18),
      status: OtherIncomeStatus.expected,
      title: 'Design work',
      description: 'December invoice',
      currencyCode: 'pkr',
    );
    expect(expected.receivedDate, isNull);
    expect(expected.expectedDate, DateTime(2026, 12, 18));
    expect(expected.currencyCode, 'PKR');
    expect(kit.store.activeLedger.otherIncomes, hasLength(1));

    await _expectError<ValidationException>(kit.salary.editOtherIncome(
      actor: kit.amina,
      incomeId: expected.id,
      amount: 7000,
      status: OtherIncomeStatus.received,
    ));
    expect(kit.store.activeLedger.otherIncomes.single.receivedDate, isNull);
    expect(kit.store.activeLedger.otherIncomes.single.status, OtherIncomeStatus.expected);

    final dated = await kit.salary.editOtherIncome(
      actor: kit.amina,
      incomeId: expected.id,
      amount: 7000,
      status: OtherIncomeStatus.expected,
      expectedDate: DateTime(2026, 12, 22),
    );
    expect(dated.id, expected.id);
    expect(dated.expectedDate, DateTime(2026, 12, 22));
    expect(dated.receivedDate, isNull);
    expect(kit.store.activeLedger.otherIncomes, hasLength(1));

    final received = await kit.salary.editOtherIncome(
      actor: kit.amina,
      incomeId: expected.id,
      amount: 6500,
      status: OtherIncomeStatus.received,
      receivedDate: DateTime(2027, 1, 4),
    );
    expect(received.id, expected.id);
    expect(received.receivedDate, DateTime(2027, 1, 4));
    expect(received.expectedDate, DateTime(2026, 12, 22));
    expect(kit.store.activeLedger.otherIncomes, hasLength(1));

    final editedDate = await kit.salary.editOtherIncome(
      actor: kit.amina,
      incomeId: expected.id,
      amount: 6500,
      status: OtherIncomeStatus.received,
      receivedDate: DateTime(2026, 12, 28),
    );
    expect(editedDate.receivedDate, DateTime(2026, 12, 28));
    expect(kit.store.activeLedger.otherIncomes, hasLength(1));

    final kept = await kit.salary.editOtherIncome(
      actor: kit.amina,
      incomeId: expected.id,
      amount: 6400,
      status: OtherIncomeStatus.received,
    );
    expect(kept.receivedDate, DateTime(2026, 12, 28));
    expect(kit.store.activeLedger.otherIncomes, hasLength(1));

    final december = await kit.salary.cashFlow(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(december.otherIncomeIn, 6400);

    await kit.salary.recordOtherIncome(
      actor: kit.amina,
      kind: OtherIncomeKind.gift,
      amount: 900,
      receivedDate: DateTime(2026, 12, 15),
      status: OtherIncomeStatus.expected,
    );
    final stillDecember = await kit.salary.cashFlow(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(stillDecember.otherIncomeIn, 6400);

    await kit.salary.recordOtherIncome(
      actor: kit.amina,
      kind: OtherIncomeKind.bonus,
      amount: 1500,
      receivedDate: DateTime(2027, 1, 4),
      status: OtherIncomeStatus.received,
    );
    final january = await kit.salary.cashFlow(
      actor: kit.amina,
      from: DateTime(2027, 1, 1),
      to: DateTime(2027, 1, 31),
    );
    expect(january.otherIncomeIn, 1500);
    final decemberAgain = await kit.salary.cashFlow(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(decemberAgain.otherIncomeIn, 6400);

    await _expectError<ValidationException>(kit.salary.recordOtherIncome(
      actor: kit.amina,
      kind: OtherIncomeKind.other,
      amount: 100,
      receivedDate: DateTime(2026, 12, 8),
      status: OtherIncomeStatus.received,
      currencyCode: 'USD',
    ));
    final hira = AppSession(member: kit.store.findMember('hira')!);
    await _expectError<PermissionDeniedException>(kit.salary.editOtherIncome(
      actor: hira,
      incomeId: expected.id,
      amount: 6400,
      status: OtherIncomeStatus.received,
      receivedDate: DateTime(2026, 12, 1),
    ));
    expect(kit.store.activeLedger.otherIncomes, hasLength(3));
    expect(
      kit.store.activeLedger.otherIncomes
          .singleWhere((item) => item.id == expected.id)
          .receivedDate,
      DateTime(2026, 12, 28),
    );
  });

  testWidgets('household period totals stay separate from earner cycle totals', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 3200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kit = await _kit();
    await kit.settings.addEarnerSalary(
      actor: kit.amina,
      memberId: 'omar',
      amount: 40000,
      salaryDay: 20,
    );
    await tester.pumpWidget(UncontrolledProviderScope(
      container: kit.container,
      child: const MaterialApp(home: HomeScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('household-salary-heading')), findsOneWidget);
    expect(find.byKey(const Key('household-period-label')), findsOneWidget);
    expect(find.text('Household expected'), findsOneWidget);
    expect(find.textContaining('Earner salary cycle'), findsWidgets);
    expect(find.textContaining('Earner expected Rs 250,000'), findsOneWidget);
    expect(find.textContaining('Earner expected Rs 40,000'), findsOneWidget);
    expect(find.text('7 Dec 2026 to 7 Jan 2027'), findsOneWidget);
    expect(find.textContaining('20 Nov 2026 – 20 Dec 2026'), findsOneWidget);
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
  });
}

typedef _Kit = ({
  MockHouseholdStore store,
  ProviderContainer container,
  MockIndependentSalaryRepository salary,
  MockSalarySettingsRepository settings,
  AppSession amina,
});

Future<_Kit> _kit() async {
  final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
  store.currentMemberId = 'amina';
  final container = ProviderContainer(overrides: [
    tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
    mockStoreProvider.overrideWithValue(store),
  ]);
  addTearDown(container.dispose);
  await container.read(sessionControllerProvider.notifier).signIn(
        'amina',
        pin: MockAccess.aminaPin,
      );
  return (
    store: store,
    container: container,
    salary: MockIndependentSalaryRepository(store),
    settings: MockSalarySettingsRepository(store),
    amina: AppSession(member: store.findMember('amina')!),
  );
}

Future<void> _expectError<T extends Object>(Future<Object?> future) async {
  try {
    await future;
    fail('expected $T');
  } on T {
    return;
  }
}
