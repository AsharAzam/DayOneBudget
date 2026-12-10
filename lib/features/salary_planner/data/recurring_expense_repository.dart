import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/salary_planner/data/independent_salary_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/salary_planner/domain/template_history.dart';

/// Household recurring templates. Occurrence rows are created only by
/// [IndependentSalaryRepository.ensureOccurrences].
class RecurringExpenseRepository {
  RecurringExpenseRepository(this._store, {this.onCommitted});

  final MockHouseholdStore _store;

  /// Called after a recurring write is saved. Device reminders use this to
  /// reschedule without the repository knowing about the platform plugin.
  final Future<void> Function()? onCommitted;

  Future<void> _afterCommit() async {
    final hook = onCommitted;
    if (hook != null) await hook();
  }
  final EarnerCycleCalculator _calculator = const EarnerCycleCalculator();

  HouseholdLedger get _book => _store.activeLedger;

  Future<List<RecurringExpenseTemplate>> list({
    required AppSession actor,
  }) async {
    _guard(actor, write: false);
    return [
      for (final template in _book.templates)
        if (!template.archived) template,
    ];
  }

  Future<RecurringExpenseTemplate> get({
    required AppSession actor,
    required String templateId,
  }) async {
    _guard(actor, write: false);
    return _find(templateId);
  }

  Future<RecurringExpenseTemplate> create({
    required AppSession actor,
    required String name,
    required int amount,
    required ExpenseCategory category,
    required RecurrenceFrequency frequency,
    required DateTime startDate,
    int? dueDay,
    DateTime? anchorDate,
    DateTime? endDate,
    String note = '',
    String? preferredEarnerId,
  }) async {
    _guard(actor, write: true);
    final template = RecurringExpenseTemplate(
      id: _store.ids.next('template'),
      name: _title(name),
      defaultAmount: _amount(amount).toDouble(),
      category: category,
      frequency: frequency,
      dueDay: _dueDay(frequency, dueDay, startDate),
      anchorDate: _anchor(frequency, anchorDate, startDate),
      active: true,
      effectiveFrom: _window(startDate, endDate).$1,
      effectiveUntil: _window(startDate, endDate).$2,
      preferredEarnerId: preferredEarnerId,
      note: note.trim(),
    );
    LedgerTransaction.run(_book, () {
      _book.templates.add(template);
      _book.templateRevisions.add(templateRevision(
        id: _store.ids.next('revision'),
        householdId: actor.member.householdId,
        template: template,
        effectiveFrom: template.effectiveFrom ?? dateOnly(_store.today()),
      ));
    });
    await _store.persist();
    await _afterCommit();
    return template;
  }

  Future<RecurringExpenseTemplate> update({
    required AppSession actor,
    required String templateId,
    required String name,
    required int amount,
    required ExpenseCategory category,
    required RecurrenceFrequency frequency,
    required DateTime startDate,
    int? dueDay,
    DateTime? anchorDate,
    DateTime? endDate,
    String note = '',
    String? preferredEarnerId,
    bool updatePreferredEarner = false,
  }) async {
    _guard(actor, write: true);
    final current = _find(templateId);
    if (current.archived) {
      throw const ValidationException('That recurring expense was deleted.');
    }
    final window = _window(startDate, endDate);
    final updated = RecurringExpenseTemplate(
      id: current.id,
      name: _title(name),
      defaultAmount: _amount(amount).toDouble(),
      category: category,
      frequency: frequency,
      dueDay: _dueDay(frequency, dueDay, startDate),
      anchorDate: _anchor(frequency, anchorDate, startDate),
      active: current.active,
      effectiveFrom: window.$1,
      effectiveUntil: window.$2,
      preferredEarnerId:
          updatePreferredEarner ? preferredEarnerId : current.preferredEarnerId,
      note: note.trim(),
    );
    final scheduleChanged = _scheduleChanged(current, updated);
    final today = dateOnly(_store.today());
    LedgerTransaction.run(_book, () {
      if (templateContentChanged(current, updated)) {
        recordTemplateRevision(
          revisions: _book.templateRevisions,
          householdId: actor.member.householdId,
          previous: current,
          next: updated,
          today: today,
          revisionId: _store.ids.next('revision'),
        );
      }
      _replace(updated);
      _applyTemplateEdit(updated, today, scheduleChanged);
    });
    if (scheduleChanged && updated.active && !updated.archived) {
      await MockIndependentSalaryRepository(_store).ensureOccurrences(
        actor: actor,
        from: today,
        to: DateTime(today.year, today.month + 6, today.day),
      );
    } else {
      await _store.persist();
    }
    await _afterCommit();
    return _find(templateId);
  }

  Future<RecurringExpenseTemplate> pause({
    required AppSession actor,
    required String templateId,
    bool cancelFutureUnpaid = false,
  }) async {
    _guard(actor, write: true);
    final current = _find(templateId);
    final today = dateOnly(_store.today());
    LedgerTransaction.run(_book, () {
      _replace(current.copyWith(active: false));
      if (!cancelFutureUnpaid) return;
      final rows = _book.recurringOccurrences;
      for (var index = 0; index < rows.length; index++) {
        final item = rows[index];
        if (item.templateId != templateId || item.isPaid || item.isCancelled) {
          continue;
        }
        if (dateOnly(item.dueDate).isBefore(today)) continue;
        rows[index] =
            item.copyWith(status: RecurringOccurrenceStatus.cancelled);
      }
    });
    await _store.persist();
    await _afterCommit();
    return _find(templateId);
  }

  Future<RecurringExpenseTemplate> resume({
    required AppSession actor,
    required String templateId,
    bool restoreCancelled = false,
  }) async {
    _guard(actor, write: true);
    final current = _find(templateId);
    if (current.archived) {
      throw const ValidationException('That recurring expense was deleted.');
    }
    final updated = current.copyWith(active: true);
    final today = dateOnly(_store.today());
    LedgerTransaction.run(_book, () {
      _replace(updated);
      if (!restoreCancelled) return;
      final rows = _book.recurringOccurrences;
      for (var index = 0; index < rows.length; index++) {
        final item = rows[index];
        if (item.templateId != templateId || !item.isCancelled || item.isPaid) {
          continue;
        }
        if (dateOnly(item.dueDate).isBefore(today)) continue;
        if (!_matchesSchedule(updated, item.dueDate)) continue;
        rows[index] =
            item.copyWith(status: RecurringOccurrenceStatus.scheduled);
      }
    });
    await MockIndependentSalaryRepository(_store).ensureOccurrences(
      actor: actor,
      from: today,
      to: DateTime(today.year, today.month + 6, today.day),
    );
    await _afterCommit();
    return _find(templateId);
  }

  /// Internal history repair for one restored household.
  ///
  /// Startup calls this directly. It does not read the signed-in member and
  /// does not apply member permission checks. User-facing writes still go
  /// through [_guard].
  Future<HistoricalReconciliation> reconcileHistory({
    required String householdId,
  }) async {
    final profile = _restoredHousehold(householdId);
    final ledger = _store.ledgerFor(profile.id);
    final before = [...ledger.recurringOccurrences];
    late HistoricalReconciliation result;
    LedgerTransaction.run(ledger, () {
      result = reconcileOccurrences(
        occurrences: ledger.recurringOccurrences,
        revisions: ledger.templateRevisions,
        salaryDay: profile.salaryDay,
        today: dateOnly(_store.today()),
        householdId: profile.id,
      );
    });
    if (result.corrected == 0 && result.markedForReview == 0) return result;
    try {
      await _store.persist();
    } catch (_) {
      ledger.recurringOccurrences
        ..clear()
        ..addAll(before);
      rethrow;
    }
    return result;
  }

  /// A household that was opened with the books. Unknown ids are rejected
  /// before any ledger is created or read.
  HouseholdProfile _restoredHousehold(String householdId) {
    if (householdId == _store.household.id) return _store.household;
    final extra = _store.extraHouseholds[householdId];
    if (extra != null) return extra;
    throw const ValidationException('That household was not found.');
  }

  /// Keeps occurrences, snapshots, and actual expenses. The template is left
  /// out of totals and is not used to create new occurrences.
  Future<void> delete({
    required AppSession actor,
    required String templateId,
  }) async {
    _guard(actor, write: true);
    final current = _find(templateId);
    _replace(current.copyWith(active: false, archived: true));
    await _store.persist();
    await _afterCommit();
  }

  Future<List<RecurringOccurrence>> occurrences({
    required AppSession actor,
    required String templateId,
    DateTime? from,
    DateTime? to,
  }) async {
    _guard(actor, write: false);
    _find(templateId);
    final today = dateOnly(_store.today());
    final start = dateOnly(from ?? today.subtract(const Duration(days: 90)));
    final end = dateOnly(to ?? DateTime(today.year, today.month + 6, today.day));
    return _loadRange(
      actor: actor,
      templateId: templateId,
      from: start,
      to: end,
    );
  }

  /// One calendar month. Past months return stored rows. The open month and
  /// later months fill missing dues through the existing generator.
  Future<List<RecurringOccurrence>> occurrencesForMonth({
    required AppSession actor,
    required String templateId,
    required DateTime month,
  }) async {
    _guard(actor, write: false);
    _find(templateId);
    final start = DateTime(month.year, month.month);
    final end = DateTime(month.year, month.month + 1, 0);
    return _loadRange(
      actor: actor,
      templateId: templateId,
      from: start,
      to: end,
    );
  }

  Future<List<RecurringOccurrence>> upcoming({
    required AppSession actor,
    int limit = 3,
    bool generate = false,
  }) async {
    _guard(actor, write: false);
    final today = dateOnly(_store.today());
    if (generate) {
      await MockIndependentSalaryRepository(_store).ensureOccurrences(
        actor: actor,
        from: today,
        to: today.add(const Duration(days: 90)),
      );
    }
    final activeIds = {
      for (final template in _book.templates)
        if (template.active && !template.archived) template.id,
    };
    final items = [
      for (final item in _book.recurringOccurrences)
        if (item.countsAsCommitment &&
            !item.dueDate.isBefore(today) &&
            activeIds.contains(item.templateId))
          item,
    ]..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    if (items.length <= limit) return items;
    return items.take(limit).toList();
  }

  Future<void> markPaid({
    required AppSession actor,
    required String occurrenceId,
    required String expenseId,
  }) async {
    _guard(actor, write: true);
    final occurrence = _occurrence(occurrenceId);
    if (occurrence.householdId != actor.member.householdId) {
      throw const PermissionDeniedException(
        'That occurrence is not in this household.',
      );
    }
    if (occurrence.isPaid) {
      throw const ValidationException('That occurrence is already paid.');
    }
    if (occurrence.isCancelled) {
      throw const ValidationException('That occurrence is cancelled.');
    }
    if (occurrence.needsReview) {
      throw const ValidationException('That occurrence has no recorded amount.');
    }
    await MockIndependentSalaryRepository(_store).markOccurrencePaid(
      actor: actor,
      occurrenceId: occurrenceId,
      expenseId: expenseId,
    );
    await _afterCommit();
  }

  DateTime? nextDue(RecurringExpenseTemplate template) {
    if (!template.active || template.archived) return null;
    final today = dateOnly(_store.today());
    if (template.frequency == RecurrenceFrequency.monthly) {
      final dueDay = template.dueDay ?? _store.activeProfile.salaryDay;
      var cursor = DateTime(today.year, today.month);
      for (var guard = 0; guard < 36; guard++) {
        final last = DateTime(cursor.year, cursor.month + 1, 0).day;
        final day = dueDay > last ? last : (dueDay < 1 ? 1 : dueDay);
        final due = DateTime(cursor.year, cursor.month, day);
        if (!due.isBefore(today) && _openOn(template, due)) return due;
        cursor = DateTime(cursor.year, cursor.month + 1);
      }
      return null;
    }
    final length = switch (template.frequency) {
      RecurrenceFrequency.daily => 1,
      RecurrenceFrequency.weekly => 7,
      RecurrenceFrequency.biweekly => 14,
      RecurrenceFrequency.monthly => 0,
    };
    final anchor = template.anchorDate ?? template.effectiveFrom;
    if (anchor == null || length == 0) return null;
    var due = _calculator.alignedStart(anchor, length, today);
    if (due.isBefore(today)) due = due.add(Duration(days: length));
    for (var guard = 0; guard < 400; guard++) {
      if (_openOn(template, due)) return due;
      if (template.effectiveUntil != null &&
          !due.isBefore(dateOnly(template.effectiveUntil!))) {
        return null;
      }
      due = due.add(Duration(days: length));
    }
    return null;
  }

  int upcomingCount(AppSession actor) {
    final today = dateOnly(_store.today());
    final horizon = today.add(const Duration(days: 30));
    final activeIds = {
      for (final template in _book.templates)
        if (template.active && !template.archived) template.id,
    };
    var count = 0;
    for (final item in _book.recurringOccurrences) {
      if (!item.countsAsCommitment || !activeIds.contains(item.templateId)) {
        continue;
      }
      if (item.dueDate.isBefore(today) || item.dueDate.isAfter(horizon)) {
        continue;
      }
      count++;
    }
    return count;
  }

  void _guard(AppSession actor, {required bool write}) {
    if (write) {
      PermissionPolicy.assertCanManageExpenses(actor);
    } else if (!actor.permissions.canViewSalaryPlan &&
        !actor.permissions.canManageExpenses) {
      throw const PermissionDeniedException(
        'You do not have permission to view household expenses.',
      );
    }
    if (actor.member.householdId != _store.activeProfile.id) {
      throw const PermissionDeniedException(
        'That recurring expense is not in this household.',
      );
    }
  }

  RecurringExpenseTemplate _find(String templateId) {
    for (final template in _book.templates) {
      if (template.id == templateId) return template;
    }
    throw const ValidationException('That recurring expense was not found.');
  }

  RecurringOccurrence _occurrence(String occurrenceId) {
    for (final item in _book.recurringOccurrences) {
      if (item.id == occurrenceId) return item;
    }
    throw const ValidationException('That recurring occurrence was not found.');
  }

  void _replace(RecurringExpenseTemplate template) {
    final index = _book.templates.indexWhere((item) => item.id == template.id);
    if (index < 0) {
      throw const ValidationException('That recurring expense was not found.');
    }
    _book.templates[index] = template;
  }

  String _title(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Enter an expense title.');
    }
    return trimmed;
  }

  int _amount(int amount) {
    if (amount <= 0) {
      throw const ValidationException('Enter an amount greater than zero.');
    }
    return amount;
  }

  int? _dueDay(RecurrenceFrequency frequency, int? dueDay, DateTime start) {
    if (frequency != RecurrenceFrequency.monthly) return null;
    final day = dueDay ?? start.day;
    if (day < 1 || day > 31) {
      throw const ValidationException('Choose a due day from 1 to 31.');
    }
    return day;
  }

  DateTime? _anchor(
    RecurrenceFrequency frequency,
    DateTime? anchorDate,
    DateTime start,
  ) {
    if (frequency == RecurrenceFrequency.monthly) return null;
    return dateOnly(anchorDate ?? start);
  }

  (DateTime, DateTime?) _window(DateTime startDate, DateTime? endDate) {
    final start = dateOnly(startDate);
    final end = endDate == null ? null : dateOnly(endDate);
    if (end != null && end.isBefore(start)) {
      throw const ValidationException(
        'The end date cannot be earlier than the start date.',
      );
    }
    return (start, end);
  }

  Future<List<RecurringOccurrence>> _loadRange({
    required AppSession actor,
    required String templateId,
    required DateTime from,
    required DateTime to,
  }) async {
    final start = dateOnly(from);
    final end = dateOnly(to);
    final generated = await MockIndependentSalaryRepository(_store)
        .ensureOccurrences(actor: actor, from: start, to: end);
    return [
      for (final item in generated)
        if (item.templateId == templateId) item,
    ]..sort((a, b) => a.dueDate.compareTo(b.dueDate));
  }

  void _applyTemplateEdit(
    RecurringExpenseTemplate template,
    DateTime today,
    bool scheduleChanged,
  ) {
    final rows = _book.recurringOccurrences;
    for (var index = 0; index < rows.length; index++) {
      final item = rows[index];
      if (item.templateId != template.id ||
          item.isPaid ||
          item.isCancelled ||
          item.needsReview) {
        continue;
      }
      if (dateOnly(item.dueDate).isBefore(today)) continue;
      if (scheduleChanged && !_matchesSchedule(template, item.dueDate)) {
        rows[index] = item.copyWith(status: RecurringOccurrenceStatus.cancelled);
        continue;
      }
      rows[index] = item.copyWith(
        name: template.name,
        amount: template.defaultAmount.round(),
        categoryName: template.category.name,
      );
    }
  }

  bool _scheduleChanged(
    RecurringExpenseTemplate before,
    RecurringExpenseTemplate after,
  ) {
    return before.frequency != after.frequency ||
        before.dueDay != after.dueDay ||
        !_sameDay(before.anchorDate, after.anchorDate) ||
        !_sameDay(before.effectiveFrom, after.effectiveFrom) ||
        !_sameDay(before.effectiveUntil, after.effectiveUntil);
  }

  bool _matchesSchedule(RecurringExpenseTemplate template, DateTime due) {
    final day = dateOnly(due);
    if (!_openOn(template, day)) return false;
    if (template.frequency == RecurrenceFrequency.monthly) {
      final dueDay = template.dueDay ?? _store.activeProfile.salaryDay;
      final last = DateTime(day.year, day.month + 1, 0).day;
      final expected = dueDay > last ? last : (dueDay < 1 ? 1 : dueDay);
      return day.day == expected;
    }
    final length = switch (template.frequency) {
      RecurrenceFrequency.daily => 1,
      RecurrenceFrequency.weekly => 7,
      RecurrenceFrequency.biweekly => 14,
      RecurrenceFrequency.monthly => 0,
    };
    final anchor = template.anchorDate ?? template.effectiveFrom;
    if (anchor == null || length == 0) return false;
    return dateOnly(_calculator.alignedStart(anchor, length, day)) == day;
  }

  bool _sameDay(DateTime? left, DateTime? right) {
    if (left == null || right == null) return left == null && right == null;
    return dateOnly(left) == dateOnly(right);
  }

  bool _openOn(RecurringExpenseTemplate template, DateTime due) {
    final day = dateOnly(due);
    if (template.effectiveFrom != null &&
        day.isBefore(dateOnly(template.effectiveFrom!))) {
      return false;
    }
    if (template.effectiveUntil != null &&
        !day.isBefore(dateOnly(template.effectiveUntil!))) {
      return false;
    }
    return true;
  }
}
