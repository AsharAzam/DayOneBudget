import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/language_settings/domain/app_language.dart';
import 'package:day_one_budget/features/salary_planner/data/independent_salary_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_schedule_preview.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_settings_screen.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final strings = AppStrings(AppLanguage.english);

  test('salary settings reject an invalid draft before it is saved', () {
    final today = DateTime(2026, 12, 8);
    expect(
      salaryDraftIssue(
        amount: null,
        frequency: SalaryFrequency.monthly,
        salaryDay: 7,
        anchor: null,
        effective: today,
        currency: 'PKR',
        householdCurrency: 'PKR',
        today: today,
      ),
      SalaryDraftIssue.amount,
    );
    expect(
      salaryDraftIssue(
        amount: -5000,
        frequency: SalaryFrequency.monthly,
        salaryDay: 7,
        anchor: null,
        effective: today,
        currency: 'PKR',
        householdCurrency: 'PKR',
        today: today,
      ),
      SalaryDraftIssue.amount,
    );
    expect(
      salaryDraftIssue(
        amount: 250000,
        frequency: SalaryFrequency.monthly,
        salaryDay: null,
        anchor: null,
        effective: today,
        currency: 'PKR',
        householdCurrency: 'PKR',
        today: today,
      ),
      SalaryDraftIssue.salaryDay,
    );
    expect(
      salaryDraftIssue(
        amount: 250000,
        frequency: SalaryFrequency.monthly,
        salaryDay: 32,
        anchor: null,
        effective: today,
        currency: 'PKR',
        householdCurrency: 'PKR',
        today: today,
      ),
      SalaryDraftIssue.salaryDay,
    );
    expect(
      salaryDraftIssue(
        amount: 10000,
        frequency: SalaryFrequency.weekly,
        salaryDay: null,
        anchor: null,
        effective: today,
        currency: 'PKR',
        householdCurrency: 'PKR',
        today: today,
      ),
      SalaryDraftIssue.anchor,
    );
    expect(
      salaryDraftIssue(
        amount: 10000,
        frequency: SalaryFrequency.biweekly,
        salaryDay: null,
        anchor: null,
        effective: today,
        currency: 'PKR',
        householdCurrency: 'PKR',
        today: today,
      ),
      SalaryDraftIssue.anchor,
    );
    expect(
      salaryDraftIssue(
        amount: 10000,
        frequency: SalaryFrequency.weekly,
        salaryDay: null,
        anchor: DateTime(2026, 12, 1),
        effective: null,
        currency: 'PKR',
        householdCurrency: 'PKR',
        today: today,
      ),
      SalaryDraftIssue.effective,
    );
    expect(
      salaryDraftIssue(
        amount: 10000,
        frequency: SalaryFrequency.monthly,
        salaryDay: 7,
        anchor: null,
        effective: DateTime(1999, 12, 31),
        currency: 'PKR',
        householdCurrency: 'PKR',
        today: today,
      ),
      SalaryDraftIssue.effective,
    );
    expect(
      salaryDraftIssue(
        amount: 10000,
        frequency: SalaryFrequency.monthly,
        salaryDay: 7,
        anchor: null,
        effective: today,
        currency: 'USD',
        householdCurrency: 'PKR',
        today: today,
      ),
      SalaryDraftIssue.currency,
    );
    expect(
      salaryDraftIssue(
        amount: 10000,
        frequency: SalaryFrequency.weekly,
        salaryDay: null,
        anchor: DateTime(2026, 12, 1),
        effective: today,
        currency: 'pkr',
        householdCurrency: 'PKR',
        today: today,
      ),
      isNull,
    );
  });

  test('preview keeps a frozen cycle and continues the next one without a gap', () async {
    final kit = await _kit();
    final open = await kit.salary.openCurrent(actor: kit.session, earnerId: 'amina');
    final preview = await kit.salary.previewSalaryChange(
      actor: kit.session,
      memberId: 'amina',
      amount: 50000,
      salaryDay: 8,
      frequency: SalaryFrequency.weekly,
      anchorDate: DateTime(2027, 1, 8),
      effectiveFrom: DateTime(2027, 1, 7),
    );
    final stored = kit.store.activeLedger.earnerCycles[open.id]!;
    expect(stored.start, DateTime(2026, 12, 7));
    expect(stored.end, DateTime(2027, 1, 7));
    expect(stored.frequency, SalaryFrequency.monthly);
    expect(stored.expectedSalary, 250000);
    expect(stored.frozenAt, isNotNull);
    expect(kit.store.activeLedger.salaryRevisions, isEmpty);
    expect(kit.store.activeLedger.earnerCycles, hasLength(1));
    expect(preview.currentFrequency, SalaryFrequency.monthly);
    expect(preview.currentStart, DateTime(2026, 12, 7));
    expect(preview.currentEnd, DateTime(2027, 1, 7));
    expect(preview.currentExpected, 250000);
    expect(preview.newFrequency, SalaryFrequency.weekly);
    expect(preview.anchorDate, DateTime(2027, 1, 8));
    expect(preview.newAmount, 50000);
    expect(preview.effectiveFrom, DateTime(2027, 1, 7));
    expect(preview.nextStart, DateTime(2027, 1, 7));
    expect(preview.nextEnd, DateTime(2027, 1, 14));
    expect(preview.recordedFixesBoundary, isTrue);
    expect(preview.anchorCanApplyNow, isFalse);
    expect(preview.nextStart, stored.end);
    expect(stored.contains(preview.nextStart), isFalse);
    expect(
      describeSalarySchedule(strings, preview),
      contains('would leave a gap or an overlap'),
    );
    expect(
      describeSalarySchedule(strings, preview),
      contains('The anchor 8 Jan 2027 is saved'),
    );

    await kit.salary.scheduleSalaryChange(
      actor: kit.session,
      memberId: 'amina',
      amount: 50000,
      salaryDay: 8,
      frequency: SalaryFrequency.weekly,
      anchorDate: DateTime(2027, 1, 8),
      effectiveFrom: DateTime(2027, 1, 7),
    );
    final again = await kit.salary.cycleOn(
      actor: kit.session,
      earnerId: 'amina',
      date: DateTime(2026, 12, 8),
    );
    final next = await kit.salary.cycleOn(
      actor: kit.session,
      earnerId: 'amina',
      date: DateTime(2027, 1, 10),
    );
    expect(again.id, open.id);
    expect(again.frequency, SalaryFrequency.monthly);
    expect(again.expectedSalary, 250000);
    expect(again.start, preview.currentStart);
    expect(again.end, preview.currentEnd);
    expect(next.start, preview.nextStart);
    expect(next.end, preview.nextEnd);
    expect(next.frequency, SalaryFrequency.weekly);
    expect(next.expectedSalary, 50000);
    expect(kit.store.household.salaryDay, 7);
    expect(kit.store.activeLedger.earnerCycles, hasLength(1));
    _expectContinuous(again.start, again.end, next.start, next.end);
  });

  test('an anchor sets the next cycle when nothing is recorded', () async {
    final kit = await _kit();
    final weekly = await kit.salary.previewSalaryChange(
      actor: kit.session,
      memberId: 'amina',
      amount: 10000,
      salaryDay: 1,
      frequency: SalaryFrequency.weekly,
      anchorDate: DateTime(2026, 12, 1),
      effectiveFrom: DateTime(2026, 12, 1),
    );
    expect(weekly.anchorCanApplyNow, isTrue);
    expect(weekly.recordedFixesBoundary, isFalse);
    expect(weekly.nextStart, DateTime(2026, 12, 8));
    expect(weekly.nextEnd, DateTime(2026, 12, 15));
    expect(kit.store.activeLedger.earnerCycles, isEmpty);

    await kit.salary.scheduleSalaryChange(
      actor: kit.session,
      memberId: 'amina',
      amount: 10000,
      salaryDay: 1,
      frequency: SalaryFrequency.weekly,
      anchorDate: DateTime(2026, 12, 1),
      effectiveFrom: DateTime(2026, 12, 1),
    );
    final current = await kit.salary.cycleOn(
      actor: kit.session,
      earnerId: 'amina',
      date: DateTime(2026, 12, 8),
    );
    final following = await kit.salary.cycleOn(
      actor: kit.session,
      earnerId: 'amina',
      date: DateTime(2026, 12, 15),
    );
    expect(current.start, weekly.nextStart);
    expect(current.end, weekly.nextEnd);
    expect(following.start, current.end);
    expect(following.end, DateTime(2026, 12, 22));
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
    _expectContinuous(current.start, current.end, following.start, following.end);

    final fresh = await _kit();
    final biweekly = await fresh.salary.previewSalaryChange(
      actor: fresh.session,
      memberId: 'amina',
      amount: 20000,
      salaryDay: 1,
      frequency: SalaryFrequency.biweekly,
      anchorDate: DateTime(2026, 12, 1),
      effectiveFrom: DateTime(2026, 12, 8),
    );
    expect(biweekly.focusStart, DateTime(2026, 12, 1));
    expect(biweekly.focusEnd, DateTime(2026, 12, 15));
    expect(biweekly.nextStart, DateTime(2026, 12, 15));
    expect(biweekly.nextEnd, DateTime(2026, 12, 29));
    expect(biweekly.anchorCanApplyNow, isTrue);
    expect(biweekly.nextStart, biweekly.focusEnd);
  });

  test('a person who cannot edit salary cannot preview or save a change', () async {
    final kit = await _kit(memberId: 'hira');
    expect(
      () => kit.salary.previewSalaryChange(
        actor: kit.session,
        memberId: 'amina',
        amount: 10000,
        salaryDay: 7,
        effectiveFrom: DateTime(2026, 12, 8),
      ),
      throwsA(isA<PermissionDeniedException>()),
    );
    expect(
      () => kit.salary.scheduleSalaryChange(
        actor: kit.session,
        memberId: 'amina',
        amount: 10000,
        salaryDay: 7,
        effectiveFrom: DateTime(2026, 12, 8),
      ),
      throwsA(isA<PermissionDeniedException>()),
    );
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
    expect(kit.store.activeLedger.salaryRevisions, isEmpty);
  });

  test('preview rejects a missing anchor and an invalid salary day', () async {
    final kit = await _kit();
    expect(
      () => kit.salary.previewSalaryChange(
        actor: kit.session,
        memberId: 'amina',
        amount: 10000,
        salaryDay: 7,
        frequency: SalaryFrequency.weekly,
        effectiveFrom: DateTime(2026, 12, 8),
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(
      () => kit.salary.previewSalaryChange(
        actor: kit.session,
        memberId: 'amina',
        amount: 10000,
        salaryDay: 0,
        effectiveFrom: DateTime(2026, 12, 8),
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
  });

  testWidgets('opening salary settings does not create a cycle', (tester) async {
    final kit = await _pumpSettings(tester);
    expect(find.byKey(SalarySettingsScreen.frequencyKey(SalaryFrequency.monthly)), findsOneWidget);
    expect(find.byKey(SalarySettingsScreen.dayKey), findsOneWidget);
    expect(find.byKey(SalarySettingsScreen.anchorKey), findsNothing);
    expect(find.text('8 Dec 2026'), findsOneWidget);
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
    expect(kit.store.activeLedger.salaryRevisions, isEmpty);
    await tester.pump(const Duration(milliseconds: 300));
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
  });

  testWidgets('monthly, weekly, and biweekly fields follow the frequency', (tester) async {
    await _pumpSettings(tester);
    expect(find.byKey(SalarySettingsScreen.dayKey), findsOneWidget);
    expect(find.byKey(SalarySettingsScreen.currencyKey), findsOneWidget);
    expect(find.byKey(SalarySettingsScreen.effectiveKey), findsOneWidget);
    expect(find.text('Expected salary'), findsOneWidget);

    await tester.tap(find.byKey(SalarySettingsScreen.frequencyKey(SalaryFrequency.weekly)));
    await tester.pump();
    expect(find.byKey(SalarySettingsScreen.anchorKey), findsOneWidget);
    expect(find.byKey(SalarySettingsScreen.dayKey), findsNothing);
    expect(find.text('Choose the date this salary cycle starts.'), findsOneWidget);

    await tester.tap(find.byKey(SalarySettingsScreen.frequencyKey(SalaryFrequency.biweekly)));
    await tester.pump();
    expect(find.byKey(SalarySettingsScreen.anchorKey), findsOneWidget);
    expect(find.text('Every 2 weeks'), findsOneWidget);
    expect(find.byKey(SalarySettingsScreen.dayKey), findsNothing);

    await tester.tap(find.byKey(SalarySettingsScreen.frequencyKey(SalaryFrequency.monthly)));
    await tester.pump();
    expect(find.byKey(SalarySettingsScreen.dayKey), findsOneWidget);
    expect(find.byKey(SalarySettingsScreen.anchorKey), findsNothing);
  });

  testWidgets('the anchor and effective dates use the calendar', (tester) async {
    await _pumpSettings(tester);
    await tester.tap(find.byKey(SalarySettingsScreen.frequencyKey(SalaryFrequency.weekly)));
    await tester.pump();
    await _pickDay(tester, SalarySettingsScreen.anchorKey, '15');
    expect(find.text('15 Dec 2026'), findsOneWidget);
    await _pickDay(tester, SalarySettingsScreen.effectiveKey, '7', monthsAhead: 1);
    expect(find.text('7 Jan 2027'), findsOneWidget);
  });

  testWidgets('salary amount, salary day, and currency are validated', (tester) async {
    final kit = await _pumpSettings(tester);
    await tester.enterText(find.byKey(SalarySettingsScreen.amountKey), '0');
    await _tapSave(tester);
    expect(find.text('Enter an amount greater than zero.'), findsOneWidget);
    expect(find.byKey(SalarySchedulePreviewDialog.previewKey), findsNothing);

    await tester.enterText(find.byKey(SalarySettingsScreen.amountKey), '');
    await _tapSave(tester);
    expect(find.text('Enter an amount greater than zero.'), findsOneWidget);

    await tester.enterText(find.byKey(SalarySettingsScreen.amountKey), '250000');
    await tester.enterText(find.byKey(SalarySettingsScreen.currencyKey), 'USD');
    await _tapSave(tester);
    expect(
      find.text(
        'This salary uses a different currency and cannot be added to the household currency.',
      ),
      findsOneWidget,
    );
    expect(kit.store.activeLedger.salaryRevisions, isEmpty);

    await tester.enterText(find.byKey(SalarySettingsScreen.currencyKey), 'PKR');
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Omar Qureshi').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(SalarySettingsScreen.amountKey), '40000');
    await _tapSave(tester);
    expect(find.text('Choose a salary day from 1 to 31.'), findsOneWidget);
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
    expect(kit.store.activeProfile.earners.map((item) => item.memberId), isNot(contains('omar')));
  });

  testWidgets('a salary change shows a preview and waits for confirmation', (tester) async {
    final kit = await _pumpSettings(tester);
    await tester.enterText(find.byKey(SalarySettingsScreen.amountKey), '260000');
    await _tapSave(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(SalarySchedulePreviewDialog.previewKey), findsOneWidget);
    expect(find.byKey(SalarySchedulePreviewDialog.currentKey), findsOneWidget);
    expect(find.textContaining('7 Dec 2026 to 7 Jan 2027'), findsWidgets);
    expect(find.textContaining('Rs 250,000'), findsWidgets);
    expect(find.textContaining('Rs 260,000'), findsWidgets);
    expect(find.textContaining('8 Dec 2026'), findsWidgets);
    expect(find.textContaining('7 Jan 2027 to 7 Feb 2027'), findsWidgets);
    expect(
      find.textContaining('Recorded salary cycles stay as they were.'),
      findsOneWidget,
    );
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
    expect(kit.store.activeLedger.salaryRevisions, isEmpty);

    await tester.tap(find.byKey(SalarySchedulePreviewDialog.cancelKey));
    await tester.pumpAndSettle();
    expect(kit.store.activeLedger.salaryRevisions, isEmpty);
    expect(kit.store.household.salaryAmount, 250000);

    await _tapSave(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(SalarySchedulePreviewDialog.confirmKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final next = await kit.salary.cycleOn(
      actor: kit.session,
      earnerId: 'amina',
      date: DateTime(2027, 1, 10),
    );
    final current = await kit.salary.cycleOn(
      actor: kit.session,
      earnerId: 'amina',
      date: DateTime(2026, 12, 8),
    );
    expect(current.expectedSalary, 250000);
    expect(next.start, DateTime(2027, 1, 7));
    expect(next.end, DateTime(2027, 2, 7));
    expect(next.expectedSalary, 260000);
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
    expect(kit.store.household.salaryAmount, 260000);
    expect(kit.store.household.salaryDay, 7);
  });

  testWidgets('confirming a weekly anchor saves the schedule and no cycle', (tester) async {
    final kit = await _pumpSettings(tester);
    await tester.tap(find.byKey(SalarySettingsScreen.frequencyKey(SalaryFrequency.weekly)));
    await tester.pump();
    await tester.enterText(find.byKey(SalarySettingsScreen.amountKey), '10000');
    await _pickDay(tester, SalarySettingsScreen.anchorKey, '15');
    await _tapSave(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('Weekly'), findsWidgets);
    expect(find.textContaining('15 Dec 2026'), findsWidgets);
    expect(find.textContaining('8 Dec 2026 to 15 Dec 2026'), findsWidgets);
    expect(
      find.textContaining('No recorded cycle fixes this boundary'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(SalarySchedulePreviewDialog.confirmKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final amina = kit.store.household.earners.firstWhere((item) => item.memberId == 'amina');
    expect(amina.frequency, SalaryFrequency.weekly);
    expect(amina.anchorDate, DateTime(2026, 12, 15));
    expect(amina.salaryDay, 7);
    expect(amina.expectedAmount, 10000);
    expect(kit.store.household.salaryDay, 7);
    final cycle = await kit.salary.cycleOn(
      actor: kit.session,
      earnerId: 'amina',
      date: DateTime(2026, 12, 8),
    );
    expect(cycle.start, DateTime(2026, 12, 8));
    expect(cycle.end, DateTime(2026, 12, 15));
    expect(cycle.frequency, SalaryFrequency.weekly);
    expect(cycle.id, contains(':weekly:2026-12-08'));
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
  });

  testWidgets('the settings screen explains when a recorded cycle holds the boundary', (tester) async {
    final kit = await _pumpSettings(tester);
    await kit.salary.openCurrent(actor: kit.session, earnerId: 'amina');
    await tester.tap(find.byKey(SalarySettingsScreen.frequencyKey(SalaryFrequency.weekly)));
    await tester.pump();
    await tester.enterText(find.byKey(SalarySettingsScreen.amountKey), '50000');
    await _pickDay(tester, SalarySettingsScreen.anchorKey, '8', monthsAhead: 1);
    await _pickDay(tester, SalarySettingsScreen.effectiveKey, '7', monthsAhead: 1);
    await _tapSave(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('7 Jan 2027 to 14 Jan 2027'), findsOneWidget);
    expect(find.textContaining('would leave a gap or an overlap'), findsOneWidget);
    expect(find.textContaining('The anchor 8 Jan 2027 is saved'), findsOneWidget);
    expect(kit.store.activeLedger.earnerCycles, hasLength(1));
    expect(
      kit.store.activeLedger.earnerCycles.values.single.frequency,
      SalaryFrequency.monthly,
    );

    await tester.tap(find.byKey(SalarySchedulePreviewDialog.confirmKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final frozen = await kit.salary.cycleOn(
      actor: kit.session,
      earnerId: 'amina',
      date: DateTime(2026, 12, 8),
    );
    final next = await kit.salary.cycleOn(
      actor: kit.session,
      earnerId: 'amina',
      date: DateTime(2027, 1, 10),
    );
    expect(frozen.frequency, SalaryFrequency.monthly);
    expect(frozen.expectedSalary, 250000);
    expect(frozen.start, DateTime(2026, 12, 7));
    expect(frozen.end, DateTime(2027, 1, 7));
    expect(next.start, DateTime(2027, 1, 7));
    expect(next.end, DateTime(2027, 1, 14));
    expect(next.frequency, SalaryFrequency.weekly);
    expect(kit.store.household.salaryDay, 7);
    expect(kit.store.activeLedger.earnerCycles, hasLength(1));
    _expectContinuous(frozen.start, frozen.end, next.start, next.end);
  });

  testWidgets('someone without salary permission does not get the form', (tester) async {
    final kit = await _pumpSettings(tester, memberId: 'hira');
    expect(find.byKey(SalarySettingsScreen.saveKey), findsNothing);
    expect(find.byKey(SalarySettingsScreen.frequencyKey(SalaryFrequency.weekly)), findsNothing);
    expect(find.byKey(SalarySettingsScreen.amountKey), findsNothing);
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
  });

  testWidgets('salary settings stay readable in light and dark themes', (tester) async {
    final kit = await _kit();
    for (final theme in [ThemeData.light(), ThemeData.dark()]) {
      await tester.pumpWidget(_app(kit, theme: theme));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(SalarySettingsScreen.frequencyKey(SalaryFrequency.monthly)),
        findsOneWidget,
      );
      expect(
        find.byKey(SalarySettingsScreen.frequencyKey(SalaryFrequency.biweekly)),
        findsOneWidget,
      );
    }
  });

  testWidgets('salary settings fit a narrow and a wide layout', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kit = await _kit();
    for (final size in [const Size(430, 1800), const Size(900, 900)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(_app(kit));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byKey(SalarySettingsScreen.saveKey), findsOneWidget);
    }
  });
}

void _expectContinuous(
  DateTime firstStart,
  DateTime firstEnd,
  DateTime nextStart,
  DateTime nextEnd,
) {
  expect(nextStart, firstEnd);
  expect(nextStart.isBefore(firstEnd), isFalse);
  var day = firstStart;
  while (day.isBefore(nextEnd)) {
    final inFirst = !day.isBefore(firstStart) && day.isBefore(firstEnd);
    final inNext = !day.isBefore(nextStart) && day.isBefore(nextEnd);
    expect(inFirst || inNext, isTrue, reason: '${day.toIso8601String()} is missing');
    expect(inFirst && inNext, isFalse, reason: '${day.toIso8601String()} overlaps');
    day = day.add(const Duration(days: 1));
  }
}

Future<void> _pickDay(
  WidgetTester tester,
  Key field,
  String day, {
  int monthsAhead = 0,
}) async {
  await tester.ensureVisible(find.byKey(field));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(field));
  await tester.pumpAndSettle();
  for (var index = 0; index < monthsAhead; index++) {
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
  }
  await tester.tap(
    find.descendant(
      of: find.byType(CalendarDatePicker),
      matching: find.text(day),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

Future<void> _tapSave(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(SalarySettingsScreen.saveKey));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(SalarySettingsScreen.saveKey));
  await tester.pump();
}

Widget _app(_Kit kit, {ThemeData? theme}) {
  return UncontrolledProviderScope(
    container: kit.container,
    child: MaterialApp(
      theme: theme ?? ThemeData.light(),
      home: const SalarySettingsScreen(),
    ),
  );
}

Future<_Kit> _pumpSettings(
  WidgetTester tester, {
  String memberId = 'amina',
}) async {
  await tester.binding.setSurfaceSize(const Size(430, 1800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final kit = await _kit(memberId: memberId);
  await tester.pumpWidget(_app(kit));
  await tester.pump();
  return kit;
}

typedef _Kit = ({
  MockHouseholdStore store,
  ProviderContainer container,
  IndependentSalaryRepository salary,
  AppSession session,
});

Future<_Kit> _kit({String memberId = 'amina'}) async {
  final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
  store.currentMemberId = memberId;
  final container = ProviderContainer(
    overrides: [
      tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
      mockStoreProvider.overrideWithValue(store),
    ],
  );
  addTearDown(container.dispose);
  await container.read(sessionControllerProvider.notifier).signIn(
        memberId,
        pin: MockAccess.pinFor(memberId),
      );
  return (
    store: store,
    container: container,
    salary: container.read(independentSalaryRepositoryProvider),
    session: AppSession(member: store.findMember(memberId)!),
  );
}
