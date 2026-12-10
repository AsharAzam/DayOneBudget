import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_schedule_preview.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';

abstract class IndependentSalaryRepository {
  Future<EarnerSalaryCycle> openCurrent({
    required AppSession actor,
    required String earnerId,
  });

  Future<EarnerSalaryCycle> cycleOn({
    required AppSession actor,
    required String earnerId,
    required DateTime date,
  });

  Future<List<EarnerCycleStatement>> history({
    required AppSession actor,
    required String earnerId,
    DateTime? from,
    DateTime? until,
  });

  Future<SalaryPayment> recordPayment({
    required AppSession actor,
    required String earnerId,
    required int amount,
    required DateTime receivedDate,
    String? reference,
    String? notes,
    SalaryPaymentMethod? paymentMethod,
  });

  Future<SalaryPayment> editPayment({
    required AppSession actor,
    required String paymentId,
    required int amount,
    String? notes,
  });

  Future<void> deletePayment({
    required AppSession actor,
    required String paymentId,
  });

  Future<SalaryRevision> scheduleSalaryChange({
    required AppSession actor,
    required String memberId,
    required int amount,
    required int salaryDay,
    required DateTime effectiveFrom,
    SalaryFrequency frequency = SalaryFrequency.monthly,
    DateTime? anchorDate,
  });

  /// Describes the next cycle for a change that has not been saved.
  /// Does not record a cycle or a revision.
  Future<SalarySchedulePreview> previewSalaryChange({
    required AppSession actor,
    required String memberId,
    required int amount,
    required int salaryDay,
    required DateTime effectiveFrom,
    SalaryFrequency frequency = SalaryFrequency.monthly,
    DateTime? anchorDate,
  });

  Future<OtherIncome> recordOtherIncome({
    required AppSession actor,
    required OtherIncomeKind kind,
    required int amount,
    required DateTime receivedDate,
    required OtherIncomeStatus status,
    String? description,
    DateTime? expectedDate,
    String? title,
    String? currencyCode,
  });

  Future<OtherIncome> editOtherIncome({
    required AppSession actor,
    required String incomeId,
    required int amount,
    required OtherIncomeStatus status,
    DateTime? receivedDate,
    DateTime? expectedDate,
    String? description,
    String? title,
    String? currencyCode,
  });

  Future<void> deleteOtherIncome({
    required AppSession actor,
    required String incomeId,
  });

  Future<List<RecurringOccurrence>> ensureOccurrences({
    required AppSession actor,
    required DateTime from,
    required DateTime to,
  });

  Future<HouseholdCashFlow> cashFlow({
    required AppSession actor,
    required DateTime from,
    required DateTime to,
  });

  Future<void> setOpeningBalance({
    required AppSession actor,
    required int? amount,
  });
}

class MockIndependentSalaryRepository implements IndependentSalaryRepository {
  MockIndependentSalaryRepository(this._store);

  final MockHouseholdStore _store;
  final EarnerCycleCalculator _calculator = const EarnerCycleCalculator();

  HouseholdLedger get _book => _store.activeLedger;

  @override
  Future<EarnerSalaryCycle> openCurrent({
    required AppSession actor,
    required String earnerId,
  }) async {
    _assertCanView(actor);
    final today = dateOnly(_store.today());
    final existing = _findStored(actor, earnerId, today);
    if (existing != null && existing.frozenAt != null) return existing;
    final profile = _profile(actor, earnerId);
    final preview = _lookup(actor, profile, today);
    if (!preview.contains(today)) {
      throw const ValidationException(
        'This earner has no salary day for the current date.',
      );
    }
    if (preview.frozenAt != null) return preview;
    final frozen = EarnerSalaryCycle(
      id: preview.id,
      householdId: preview.householdId,
      earnerId: preview.earnerId,
      start: preview.start,
      end: preview.end,
      expectedSalary: preview.expectedSalary,
      currencyCode: preview.currencyCode,
      salaryDay: preview.salaryDay,
      frequency: preview.frequency,
      status: EarnerCycleStatus.open,
      openedAt: today,
      frozenAt: today,
    );
    _book.earnerCycles[frozen.id] = frozen;
    _audit(actor, 'earner-cycle-opened', frozen.id);
    await _store.persist();
    return frozen;
  }

  @override
  Future<EarnerSalaryCycle> cycleOn({
    required AppSession actor,
    required String earnerId,
    required DateTime date,
  }) async {
    _assertCanView(actor);
    final profile = _profile(actor, earnerId);
    return _lookup(actor, profile, dateOnly(date));
  }

  @override
  Future<List<EarnerCycleStatement>> history({
    required AppSession actor,
    required String earnerId,
    DateTime? from,
    DateTime? until,
  }) async {
    _assertCanView(actor);
    final profile = _profile(actor, earnerId);
    final today = dateOnly(_store.today());
    final start = from == null ? dateOnly(DateTime(today.year - 20, today.month, today.day)) : dateOnly(from);
    final end = until == null ? today.add(const Duration(days: 1)) : dateOnly(until);
    final cycles = <EarnerSalaryCycle>[];
    var cursor = start;
    var guard = 0;
    while (cursor.isBefore(end) && guard < 2400) {
      final cycle = _lookup(actor, profile, cursor);
      if (!cycle.end.isAfter(cycle.start)) break;
      cycles.add(cycle);
      cursor = cycle.end;
      guard++;
    }
    return [
      for (final cycle in cycles)
        EarnerCycleStatement(
          cycle: cycle,
          received: _received(cycle.id),
          payments: _payments(cycle.id),
        ),
    ];
  }

  @override
  Future<SalaryPayment> recordPayment({
    required AppSession actor,
    required String earnerId,
    required int amount,
    required DateTime receivedDate,
    String? reference,
    String? notes,
    SalaryPaymentMethod? paymentMethod,
  }) async {
    PermissionPolicy.assertCanConfirmSalary(actor);
    _sameHousehold(actor);
    final member = _earner(actor, earnerId);
    final value = rupees(amount);
    final day = dateOnly(receivedDate);
    final profile = _profile(actor, member.id);
    if (profile.currencyCode != _store.activeProfile.currencyCode) {
      throw const ValidationException(
        'This salary uses a different currency and cannot be added to the household currency.',
      );
    }
    final cycle = _lookup(actor, profile, day);
    final ref = _blank(reference);
    final note = _blank(notes);
    if (_isDuplicate(
      earnerId: member.id,
      amount: value,
      date: day,
      reference: ref,
      notes: note,
    )) {
      throw const ValidationException(
        'That salary payment is already recorded.',
      );
    }
    final householdCycle = _store.calculator.cycleContaining(
      salaryDay: _store.activeProfile.salaryDay,
      income: _store.activeProfile.salaryAmount,
      date: day,
    );
    late SalaryPayment payment;
    LedgerTransaction.run(_book, () {
      if (cycle.frozenAt == null) {
        _book.earnerCycles[cycle.id] = cycle;
      }
      payment = SalaryPayment(
        id: _store.ids.next('salary-payment'),
        salaryCycleId: householdCycle.id,
        amount: value,
        currencyCode: profile.currencyCode,
        receivedDate: day,
        paymentMethod: paymentMethod,
        notes: note,
        status: SalaryPaymentStatus.confirmed,
        earnerMemberId: member.id,
        earnerName: member.name,
        householdId: actor.member.householdId,
        earnerCycleId: cycle.id,
        reference: ref,
        createdByMemberId: actor.member.id,
        createdAt: _store.today(),
      );
      _book.salaryPayments.add(payment);
      _book.auditLog.add(FinancialAuditEntry(
        id: _store.ids.next('audit'),
        householdId: actor.member.householdId,
        actorId: actor.member.id,
        action: 'salary-payment-recorded',
        at: _store.today(),
        detail: payment.id,
      ));
    });
    await _store.persist();
    return payment;
  }

  @override
  Future<SalaryPayment> editPayment({
    required AppSession actor,
    required String paymentId,
    required int amount,
    String? notes,
  }) async {
    PermissionPolicy.assertCanConfirmSalary(actor);
    _sameHousehold(actor);
    final value = rupees(amount);
    final index = _book.salaryPayments.indexWhere((item) => item.id == paymentId);
    if (index < 0) {
      throw const ValidationException('That salary payment was not found.');
    }
    final current = _book.salaryPayments[index];
    if (current.householdId != null &&
        current.householdId != actor.member.householdId) {
      throw const PermissionDeniedException(
        'That salary payment is not in this household.',
      );
    }
    final updated = current.copyWith(amount: value, notes: _blank(notes));
    LedgerTransaction.run(_book, () {
      _book.salaryPayments[index] = updated;
      _book.auditLog.add(FinancialAuditEntry(
        id: _store.ids.next('audit'),
        householdId: actor.member.householdId,
        actorId: actor.member.id,
        action: 'salary-payment-edited',
        at: _store.today(),
        detail: paymentId,
      ));
    });
    await _store.persist();
    return updated;
  }

  @override
  Future<void> deletePayment({
    required AppSession actor,
    required String paymentId,
  }) async {
    PermissionPolicy.assertCanConfirmSalary(actor);
    _sameHousehold(actor);
    final index = _book.salaryPayments.indexWhere((item) => item.id == paymentId);
    if (index < 0) {
      throw const ValidationException('That salary payment was not found.');
    }
    LedgerTransaction.run(_book, () {
      _book.salaryPayments.removeAt(index);
      _book.auditLog.add(FinancialAuditEntry(
        id: _store.ids.next('audit'),
        householdId: actor.member.householdId,
        actorId: actor.member.id,
        action: 'salary-payment-deleted',
        at: _store.today(),
        detail: paymentId,
      ));
    });
    await _store.persist();
  }

  @override
  Future<SalaryRevision> scheduleSalaryChange({
    required AppSession actor,
    required String memberId,
    required int amount,
    required int salaryDay,
    required DateTime effectiveFrom,
    SalaryFrequency frequency = SalaryFrequency.monthly,
    DateTime? anchorDate,
  }) async {
    PermissionPolicy.assertCanEditSalary(actor);
    _sameHousehold(actor);
    final member = _earner(actor, memberId);
    final value = rupees(amount);
    final anchor = anchorDate == null ? null : dateOnly(anchorDate);
    if (frequency == SalaryFrequency.monthly) {
      if (salaryDay < 1 || salaryDay > 31) {
        throw const ValidationException('Choose a salary day from 1 to 31.');
      }
    } else if (anchor == null) {
      throw const ValidationException('Choose the date this salary cycle starts.');
    }
    final profile = _store.activeProfile;
    final index = profile.earners.indexWhere((item) => item.memberId == member.id);
    if (index < 0) {
      throw const ValidationException('That earner has no salary profile.');
    }
    final current = profile.earners[index];
    final when = dateOnly(effectiveFrom);
    final revision = SalaryRevision(
      id: _store.ids.next('salary-revision'),
      householdId: profile.id,
      memberId: member.id,
      amount: value,
      salaryDay: salaryDay,
      currencyCode: current.currencyCode,
      frequency: frequency,
      effectiveFrom: when,
      createdAt: _store.today(),
      anchorDate: frequency == SalaryFrequency.monthly ? null : anchor,
    );
    final today = dateOnly(_store.today());
    LedgerTransaction.run(_book, () {
      final known = _book.salaryRevisions.any((item) => item.memberId == member.id);
      if (!known && current.salaryDay != null && current.expectedAmount != null) {
        _book.salaryRevisions.add(SalaryRevision(
          id: _store.ids.next('salary-revision'),
          householdId: profile.id,
          memberId: member.id,
          amount: current.expectedAmount!,
          salaryDay: current.salaryDay!,
          currencyCode: current.currencyCode,
          frequency: current.frequency,
          effectiveFrom: current.effectiveFrom ?? DateTime(1970, 1, 1),
          createdAt: _store.today(),
          anchorDate: current.anchorDate,
        ));
      }
      _book.salaryRevisions.add(revision);
      if (!when.isAfter(today)) {
        profile.earners[index] = current.copyWith(
          expectedAmount: value,
          salaryDay: frequency == SalaryFrequency.monthly ? salaryDay : current.salaryDay,
          frequency: frequency,
          anchorDate: frequency == SalaryFrequency.monthly ? current.anchorDate : anchor,
          updatedAt: _store.today(),
        );
        profile.applyEarnerTotals();
      }
      _book.auditLog.add(FinancialAuditEntry(
        id: _store.ids.next('audit'),
        householdId: profile.id,
        actorId: actor.member.id,
        action: 'salary-revision',
        at: _store.today(),
        detail: '${member.id} from ${when.toIso8601String()}',
      ));
    });
    await _store.persist();
    return revision;
  }

  @override
  Future<SalarySchedulePreview> previewSalaryChange({
    required AppSession actor,
    required String memberId,
    required int amount,
    required int salaryDay,
    required DateTime effectiveFrom,
    SalaryFrequency frequency = SalaryFrequency.monthly,
    DateTime? anchorDate,
  }) async {
    PermissionPolicy.assertCanEditSalary(actor);
    _sameHousehold(actor);
    final member = _earner(actor, memberId);
    final value = rupees(amount);
    final anchor = anchorDate == null ? null : dateOnly(anchorDate);
    if (frequency == SalaryFrequency.monthly) {
      if (salaryDay < 1 || salaryDay > 31) {
        throw const ValidationException('Choose a salary day from 1 to 31.');
      }
    } else if (anchor == null) {
      throw const ValidationException(
        'Choose the date this salary cycle starts.',
      );
    }
    final household = _store.activeProfile;
    final index =
        household.earners.indexWhere((item) => item.memberId == member.id);
    if (index < 0) {
      throw const ValidationException('That earner has no salary profile.');
    }
    final current = household.earners[index];
    final when = dateOnly(effectiveFrom);
    final today = dateOnly(_store.today());
    final pending = SalaryRevision(
      id: 'preview',
      householdId: household.id,
      memberId: member.id,
      amount: value,
      salaryDay: salaryDay,
      currencyCode: current.currencyCode,
      frequency: frequency,
      effectiveFrom: when,
      createdAt: today,
      anchorDate: frequency == SalaryFrequency.monthly ? null : anchor,
    );
    return projectSalarySchedule(
      householdId: household.id,
      profile: current,
      stored: [
        for (final cycle in _book.earnerCycles.values)
          if (cycle.householdId == household.id && cycle.earnerId == member.id)
            cycle,
      ],
      revisions: [
        for (final revision in _book.salaryRevisions)
          if (revision.memberId == member.id) revision,
      ],
      pending: pending,
      today: today,
      currentCycle: _lookup(actor, current, today),
    );
  }

  @override
  Future<OtherIncome> recordOtherIncome({
    required AppSession actor,
    required OtherIncomeKind kind,
    required int amount,
    required DateTime receivedDate,
    required OtherIncomeStatus status,
    String? description,
    DateTime? expectedDate,
    String? title,
    String? currencyCode,
  }) async {
    PermissionPolicy.assertCanManageOtherIncome(actor);
    _sameHousehold(actor);
    final value = rupees(amount);
    final currency = _householdCurrency(currencyCode);
    final planned = expectedDate ??
        (status == OtherIncomeStatus.expected ? receivedDate : null);
    final income = OtherIncome(
      id: _store.ids.next('other-income'),
      householdId: actor.member.householdId,
      kind: kind,
      amount: value,
      currencyCode: currency,
      receivedDate: status == OtherIncomeStatus.received
          ? dateOnly(receivedDate)
          : null,
      expectedDate: planned == null ? null : dateOnly(planned),
      status: status,
      title: _blank(title),
      description: _blank(description),
      createdByMemberId: actor.member.id,
      createdAt: _store.today(),
    );
    LedgerTransaction.run(_book, () {
      _book.otherIncomes.add(income);
      _book.auditLog.add(FinancialAuditEntry(
        id: _store.ids.next('audit'),
        householdId: actor.member.householdId,
        actorId: actor.member.id,
        action: 'other-income-recorded',
        at: _store.today(),
        detail: income.id,
      ));
    });
    await _store.persist();
    return income;
  }

  @override
  Future<OtherIncome> editOtherIncome({
    required AppSession actor,
    required String incomeId,
    required int amount,
    required OtherIncomeStatus status,
    DateTime? receivedDate,
    DateTime? expectedDate,
    String? description,
    String? title,
    String? currencyCode,
  }) async {
    PermissionPolicy.assertCanManageOtherIncome(actor);
    _sameHousehold(actor);
    final value = rupees(amount);
    if (currencyCode != null) _householdCurrency(currencyCode);
    final index = _book.otherIncomes.indexWhere((item) => item.id == incomeId);
    if (index < 0) {
      throw const ValidationException('That income record was not found.');
    }
    final current = _book.otherIncomes[index];
    final actual = receivedDate == null
        ? current.receivedDate
        : dateOnly(receivedDate);
    if (status == OtherIncomeStatus.received && actual == null) {
      throw const ValidationException(
        'Choose the date this income was received.',
      );
    }
    final updated = OtherIncome(
      id: current.id,
      householdId: current.householdId,
      kind: current.kind,
      amount: value,
      currencyCode: current.currencyCode,
      receivedDate: actual,
      expectedDate: expectedDate == null
          ? current.expectedDate
          : dateOnly(expectedDate),
      status: status,
      title: title == null ? current.title : _blank(title),
      description: description == null ? current.description : _blank(description),
      paymentMethod: current.paymentMethod,
      createdByMemberId: current.createdByMemberId,
      createdAt: current.createdAt,
    );
    LedgerTransaction.run(_book, () {
      _book.otherIncomes[index] = updated;
      _book.auditLog.add(FinancialAuditEntry(
        id: _store.ids.next('audit'),
        householdId: actor.member.householdId,
        actorId: actor.member.id,
        action: 'other-income-edited',
        at: _store.today(),
        detail: incomeId,
      ));
    });
    await _store.persist();
    return updated;
  }

  @override
  Future<void> deleteOtherIncome({
    required AppSession actor,
    required String incomeId,
  }) async {
    PermissionPolicy.assertCanManageOtherIncome(actor);
    _sameHousehold(actor);
    final before = _book.otherIncomes.length;
    LedgerTransaction.run(_book, () {
      _book.otherIncomes.removeWhere((item) => item.id == incomeId);
      if (_book.otherIncomes.length == before) {
        throw const ValidationException('That income record was not found.');
      }
      _book.auditLog.add(FinancialAuditEntry(
        id: _store.ids.next('audit'),
        householdId: actor.member.householdId,
        actorId: actor.member.id,
        action: 'other-income-deleted',
        at: _store.today(),
        detail: incomeId,
      ));
    });
    await _store.persist();
  }

  @override
  Future<List<RecurringOccurrence>> ensureOccurrences({
    required AppSession actor,
    required DateTime from,
    required DateTime to,
  }) async {
    if (!actor.permissions.canViewSalaryPlan &&
        !actor.permissions.canManageExpenses) {
      throw const PermissionDeniedException(
        'You do not have permission to view household expenses.',
      );
    }
    _sameHousehold(actor);
    final start = dateOnly(from);
    final end = dateOnly(to);
    if (end.isBefore(start)) {
      throw const ValidationException('Choose a start and end date.');
    }
    final dueFallback = _store.activeProfile.salaryDay;
    final today = dateOnly(_store.today());
    final created = <RecurringOccurrence>[];
    LedgerTransaction.run(_book, () {
      void addDue(RecurringExpenseTemplate template, DateTime due) {
        if (due.isBefore(today)) return;
        if (due.isBefore(start) || due.isAfter(end)) return;
        if (template.effectiveFrom != null &&
            due.isBefore(dateOnly(template.effectiveFrom!))) {
          return;
        }
        if (template.effectiveUntil != null &&
            !due.isBefore(dateOnly(template.effectiveUntil!))) {
          return;
        }
        final id =
            '${actor.member.householdId}:${template.id}:${due.year.toString().padLeft(4, '0')}-${due.month.toString().padLeft(2, '0')}-${due.day.toString().padLeft(2, '0')}';
        if (_book.recurringOccurrences.any((item) => item.id == id)) return;
        final occurrence = RecurringOccurrence(
          id: id,
          householdId: actor.member.householdId,
          templateId: template.id,
          name: template.name,
          amount: template.defaultAmount.round(),
          categoryName: template.category.name,
          dueDate: due,
          preferredEarnerId: template.preferredEarnerId,
        );
        _book.recurringOccurrences.add(occurrence);
        created.add(occurrence);
      }

      _fillRecordedHistory(
        householdId: actor.member.householdId,
        from: start,
        until: end,
        today: today,
        dueFallback: dueFallback,
      );
      var cursor = DateTime(start.year, start.month);
      while (!cursor.isAfter(end)) {
        for (final template in _book.templates) {
          if (!template.active || template.archived) continue;
          if (template.frequency != RecurrenceFrequency.monthly) continue;
          if (template.effectiveFrom != null &&
              dateOnly(template.effectiveFrom!).isAfter(end)) {
            continue;
          }
          final dueDay = template.dueDay ?? dueFallback;
          final last = DateTime(cursor.year, cursor.month + 1, 0).day;
          final day = dueDay > last ? last : dueDay;
          addDue(template, DateTime(cursor.year, cursor.month, day));
        }
        cursor = DateTime(cursor.year, cursor.month + 1);
      }
      for (final template in _book.templates) {
        if (!template.active ||
            template.archived ||
            template.frequency == RecurrenceFrequency.monthly) {
          continue;
        }
        final length = switch (template.frequency) {
          RecurrenceFrequency.daily => 1,
          RecurrenceFrequency.weekly => 7,
          RecurrenceFrequency.biweekly => 14,
          RecurrenceFrequency.monthly => 0,
        };
        final anchor = template.anchorDate ?? template.effectiveFrom;
        if (anchor == null || length == 0) continue;
        if (template.effectiveFrom != null &&
            dateOnly(template.effectiveFrom!).isAfter(end)) {
          continue;
        }
        var due = _calculator.alignedStart(anchor, length, start);
        var guard = 0;
        while (due.isBefore(start) && guard < 4000) {
          due = due.add(Duration(days: length));
          guard++;
        }
        while (!due.isAfter(end) && guard < 4000) {
          addDue(template, due);
          due = due.add(Duration(days: length));
          guard++;
        }
      }
    });
    await _store.persist();
    return _book.recurringOccurrences
        .where((item) =>
            !item.dueDate.isBefore(start) && !item.dueDate.isAfter(end))
        .toList();
  }

  /// Fills dates before [today] from recorded revisions.
  ///
  /// A previous month with no revision becomes one review row. The current
  /// month, before any revision exists, still uses the live template so the
  /// open period keeps its existing commitments.
  void _fillRecordedHistory({
    required String householdId,
    required DateTime from,
    required DateTime until,
    required DateTime today,
    required int dueFallback,
  }) {
    final yesterday = today.subtract(const Duration(days: 1));
    final historyEnd = _earlierDate(yesterday, until);
    if (historyEnd.isBefore(from)) return;
    final openMonth = DateTime(today.year, today.month);
    for (final template in _book.templates) {
      if (template.archived) continue;
      final revisions = [
        for (final revision in _book.templateRevisions)
          if (revision.templateId == template.id) revision,
      ]..sort((a, b) => a.effectiveFrom.compareTo(b.effectiveFrom));
      if (revisions.isEmpty) {
        if (template.active) {
          final legacyStart = from.isBefore(openMonth) ? openMonth : from;
          if (!legacyStart.isAfter(historyEnd)) {
            _emitTemplateDates(
              householdId: householdId,
              template: template,
              from: legacyStart,
              to: historyEnd,
              dueFallback: dueFallback,
            );
          }
        }
      } else {
        for (final revision in revisions) {
          final rangeStart = _laterDate(from, revision.effectiveFrom);
          final closed = revision.effectiveUntil;
          final rangeEnd = closed == null
              ? historyEnd
              : _earlierDate(
                  historyEnd,
                  closed.subtract(const Duration(days: 1)),
                );
          if (rangeEnd.isBefore(rangeStart)) continue;
          _emitRevisionDates(
            householdId: householdId,
            revision: revision,
            template: template,
            from: rangeStart,
            to: rangeEnd,
            dueFallback: dueFallback,
          );
        }
      }
      var month = DateTime(from.year, from.month);
      while (month.isBefore(openMonth) && !month.isAfter(historyEnd)) {
        final monthEnd = DateTime(month.year, month.month + 1, 0);
        final started = template.effectiveFrom;
        if (started != null && dateOnly(started).isAfter(monthEnd)) {
          month = DateTime(month.year, month.month + 1);
          continue;
        }
        final ended = template.effectiveUntil;
        if (ended != null && !dateOnly(ended).isAfter(month)) {
          month = DateTime(month.year, month.month + 1);
          continue;
        }
        var sliceStart = _laterDate(month, from);
        var sliceEnd = _earlierDate(monthEnd, historyEnd);
        if (started != null && dateOnly(started).isAfter(sliceStart)) {
          sliceStart = dateOnly(started);
        }
        if (ended != null) {
          sliceEnd = _earlierDate(
            sliceEnd,
            dateOnly(ended).subtract(const Duration(days: 1)),
          );
        }
        if (!sliceEnd.isBefore(sliceStart)) {
          _markUnknownSpans(
            householdId: householdId,
            template: template,
            revisions: revisions,
            sliceStart: sliceStart,
            sliceEnd: sliceEnd,
          );
        }
        month = DateTime(month.year, month.month + 1);
      }
    }
  }

  void _emitTemplateDates({
    required String householdId,
    required RecurringExpenseTemplate template,
    required DateTime from,
    required DateTime to,
    required int dueFallback,
  }) {
    _emitSchedule(
      householdId: householdId,
      templateId: template.id,
      name: template.name,
      amount: template.defaultAmount.round(),
      categoryName: template.category.name,
      frequency: template.frequency,
      dueDay: template.dueDay,
      anchor: template.anchorDate ?? template.effectiveFrom,
      windowStart: template.effectiveFrom,
      windowEnd: template.effectiveUntil,
      preferredEarnerId: template.preferredEarnerId,
      from: from,
      to: to,
      dueFallback: dueFallback,
    );
  }

  void _emitRevisionDates({
    required String householdId,
    required RecurringTemplateRevision revision,
    required RecurringExpenseTemplate template,
    required DateTime from,
    required DateTime to,
    required int dueFallback,
  }) {
    _emitSchedule(
      householdId: householdId,
      templateId: template.id,
      name: revision.name,
      amount: revision.amount.round(),
      categoryName: revision.category.name,
      frequency: revision.frequency,
      dueDay: revision.dueDay,
      anchor: revision.anchorDate ?? revision.windowStart ?? revision.effectiveFrom,
      windowStart: revision.windowStart,
      windowEnd: revision.windowEnd,
      preferredEarnerId: revision.preferredEarnerId ?? template.preferredEarnerId,
      from: from,
      to: to,
      dueFallback: dueFallback,
    );
  }

  void _emitSchedule({
    required String householdId,
    required String templateId,
    required String name,
    required int amount,
    required String categoryName,
    required RecurrenceFrequency frequency,
    required int? dueDay,
    required DateTime? anchor,
    required DateTime? windowStart,
    required DateTime? windowEnd,
    required String? preferredEarnerId,
    required DateTime from,
    required DateTime to,
    required int dueFallback,
  }) {
    void add(DateTime due) {
      final day = dateOnly(due);
      if (day.isBefore(from) || day.isAfter(to)) return;
      if (windowStart != null && day.isBefore(dateOnly(windowStart))) return;
      if (windowEnd != null && !day.isBefore(dateOnly(windowEnd))) return;
      final id = _occurrenceId(householdId, templateId, day);
      if (_book.recurringOccurrences.any((item) => item.id == id)) return;
      _book.recurringOccurrences.add(RecurringOccurrence(
        id: id,
        householdId: householdId,
        templateId: templateId,
        name: name,
        amount: amount,
        categoryName: categoryName,
        dueDate: day,
        preferredEarnerId: preferredEarnerId,
      ));
    }

    if (frequency == RecurrenceFrequency.monthly) {
      var cursor = DateTime(from.year, from.month);
      final scheduledDay = dueDay ?? dueFallback;
      while (!cursor.isAfter(to)) {
        final last = DateTime(cursor.year, cursor.month + 1, 0).day;
        final day = scheduledDay > last ? last : scheduledDay;
        add(DateTime(cursor.year, cursor.month, day));
        cursor = DateTime(cursor.year, cursor.month + 1);
      }
      return;
    }
    final length = switch (frequency) {
      RecurrenceFrequency.daily => 1,
      RecurrenceFrequency.weekly => 7,
      RecurrenceFrequency.biweekly => 14,
      RecurrenceFrequency.monthly => 0,
    };
    if (anchor == null || length == 0) return;
    var due = _calculator.alignedStart(anchor, length, from);
    var guard = 0;
    while (due.isBefore(from) && guard < 4000) {
      due = due.add(Duration(days: length));
      guard++;
    }
    while (!due.isAfter(to) && guard < 4000) {
      add(due);
      due = due.add(Duration(days: length));
      guard++;
    }
  }

  void _markUnknownSpans({
    required String householdId,
    required RecurringExpenseTemplate template,
    required List<RecurringTemplateRevision> revisions,
    required DateTime sliceStart,
    required DateTime sliceEnd,
  }) {
    final covered = <(DateTime, DateTime)>[];
    for (final revision in revisions) {
      var start = _laterDate(sliceStart, revision.effectiveFrom);
      var end = sliceEnd;
      if (revision.effectiveUntil != null) {
        end = _earlierDate(
          end,
          dateOnly(revision.effectiveUntil!).subtract(const Duration(days: 1)),
        );
      }
      if (revision.windowStart != null) {
        start = _laterDate(start, revision.windowStart!);
      }
      if (revision.windowEnd != null) {
        end = _earlierDate(
          end,
          dateOnly(revision.windowEnd!).subtract(const Duration(days: 1)),
        );
      }
      if (!end.isBefore(start)) covered.add((start, end));
    }
    covered.sort((a, b) => a.$1.compareTo(b.$1));
    final merged = <(DateTime, DateTime)>[];
    for (final interval in covered) {
      if (merged.isEmpty ||
          interval.$1.isAfter(merged.last.$2.add(const Duration(days: 1)))) {
        merged.add(interval);
      } else {
        final last = merged.removeLast();
        final end = interval.$2.isAfter(last.$2) ? interval.$2 : last.$2;
        merged.add((last.$1, end));
      }
    }
    var cursor = sliceStart;
    for (final interval in merged) {
      if (cursor.isBefore(interval.$1)) {
        _addReviewSpan(
          householdId: householdId,
          template: template,
          from: cursor,
          untilInclusive: interval.$1.subtract(const Duration(days: 1)),
        );
      }
      final next = interval.$2.add(const Duration(days: 1));
      if (next.isAfter(cursor)) cursor = next;
    }
    if (!cursor.isAfter(sliceEnd)) {
      _addReviewSpan(
        householdId: householdId,
        template: template,
        from: cursor,
        untilInclusive: sliceEnd,
      );
    }
  }

  void _addReviewSpan({
    required String householdId,
    required RecurringExpenseTemplate template,
    required DateTime from,
    required DateTime untilInclusive,
  }) {
    final start = dateOnly(from);
    final end = dateOnly(untilInclusive);
    if (end.isBefore(start)) return;
    final monthEnd = DateTime(start.year, start.month + 1, 0);
    final entireMonth = start.day == 1 &&
        start.year == end.year &&
        start.month == end.month &&
        end.day == monthEnd.day;
    final stamp = entireMonth
        ? '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}'
        : '${_dayStamp(start)}:${_dayStamp(end)}';
    final id = '$householdId:${template.id}:$stamp:review';
    if (_book.recurringOccurrences.any((item) => item.id == id)) return;
    _book.recurringOccurrences.add(RecurringOccurrence(
      id: id,
      householdId: householdId,
      templateId: template.id,
      name: 'Not on record',
      amount: 0,
      categoryName: '',
      dueDate: start,
      preferredEarnerId: template.preferredEarnerId,
      needsReview: true,
      reviewFrom: start,
      reviewUntil: end.add(const Duration(days: 1)),
    ));
  }

  String _dayStamp(DateTime day) {
    final date = dateOnly(day);
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  String _occurrenceId(String householdId, String templateId, DateTime due) {
    final day = dateOnly(due);
    return '$householdId:$templateId:${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
  }

  DateTime _laterDate(DateTime left, DateTime right) =>
      dateOnly(left).isAfter(dateOnly(right)) ? dateOnly(left) : dateOnly(right);

  DateTime _earlierDate(DateTime left, DateTime right) =>
      dateOnly(left).isBefore(dateOnly(right)) ? dateOnly(left) : dateOnly(right);

  @override
  Future<HouseholdCashFlow> cashFlow({
    required AppSession actor,
    required DateTime from,
    required DateTime to,
  }) async {
    _assertCanView(actor);
    final start = dateOnly(from);
    final end = dateOnly(to);
    if (end.isBefore(start)) {
      throw const ValidationException('Choose a start and end date.');
    }
    final currency = _store.activeProfile.currencyCode;
    await ensureOccurrences(actor: actor, from: start, to: end);
    var salaryIn = 0;
    for (final payment in _book.salaryPayments) {
      if (!_inRange(payment.receivedDate, start, end)) continue;
      if (payment.currencyCode != currency) continue;
      if (payment.status != SalaryPaymentStatus.confirmed) continue;
      salaryIn += payment.amount;
    }
    var otherIn = 0;
    for (final income in _book.otherIncomes) {
      if (income.status != OtherIncomeStatus.received) continue;
      final receivedOn = income.receivedDate;
      if (receivedOn == null || !_inRange(receivedOn, start, end)) continue;
      if (income.currencyCode != currency) continue;
      otherIn += income.amount;
    }
    var actualOut = 0;
    for (final expense in _book.actualExpenses) {
      if (!_inRange(expense.expenseDate, start, end)) continue;
      if (expense.currencyCode != currency) continue;
      actualOut += expense.amount;
    }
    var savingsOut = 0;
    for (final saving in _book.savingsContributions) {
      if (!_inRange(saving.date, start, end)) continue;
      final savingCurrency = saving.currencyCode;
      if (savingCurrency != null && savingCurrency != currency) continue;
      savingsOut += saving.amount;
    }
    var unpaid = 0;
    for (final occurrence in _book.recurringOccurrences) {
      if (!_inRange(occurrence.dueDate, start, end)) continue;
      if (!occurrence.countsAsCommitment) continue;
      unpaid += occurrence.amount;
    }
    var reserved = 0;
    for (final hold in _book.allocations) {
      final spent = _linkedAmount(
        (expense) => expense.linkedAllocationId == hold.id,
      );
      final remaining = hold.estimatedAmount.round() - spent;
      if (remaining > 0) reserved += remaining;
    }
    for (final plan in _book.scheduled) {
      if (!_inRange(plan.plannedDate, start, end)) continue;
      final spent = _linkedAmount(
        (expense) => expense.linkedScheduledPurchaseId == plan.id,
      );
      final remaining = plan.estimatedAmount.round() - spent;
      if (remaining > 0) reserved += remaining;
    }
    return HouseholdCashFlow(
      from: start,
      to: end,
      openingBalance: _book.openingBalance,
      salaryIn: salaryIn,
      otherIncomeIn: otherIn,
      actualOut: actualOut,
      savingsOut: savingsOut,
      unpaidCommitments: unpaid,
      outstandingReservations: reserved,
      currencyCode: currency,
    );
  }

  @override
  Future<void> setOpeningBalance({
    required AppSession actor,
    required int? amount,
  }) async {
    PermissionPolicy.assertCanEditSalary(actor);
    _sameHousehold(actor);
    if (amount != null && amount < 0) {
      throw const ValidationException('An opening balance cannot be negative.');
    }
    _book.openingBalance = amount;
    _audit(actor, 'opening-balance', amount?.toString() ?? 'cleared');
    await _store.persist();
  }

  Future<void> recordSavings({
    required AppSession actor,
    required int amount,
    required DateTime date,
  }) async {
    PermissionPolicy.assertCanEditSalary(actor);
    _sameHousehold(actor);
    final value = rupees(amount);
    final day = dateOnly(date);
    final cycle = _store.calculator.cycleContaining(
      salaryDay: _store.activeProfile.salaryDay,
      income: _store.activeProfile.salaryAmount,
      date: day,
    );
    LedgerTransaction.run(_book, () {
      _book.savingsContributions.removeWhere((item) => item.cycleId == cycle.id);
      _book.savingsContributions.add(SavingsContribution(
        id: _store.ids.next('savings'),
        householdId: actor.member.householdId,
        amount: value,
        date: day,
        cycleId: cycle.id,
        currencyCode: _store.activeProfile.currencyCode,
      ));
      _book.savingsByCycle[cycle.id] = value.toDouble();
    });
    await _store.persist();
  }

  Future<void> markOccurrencePaid({
    required AppSession actor,
    required String occurrenceId,
    required String expenseId,
  }) async {
    PermissionPolicy.assertCanManageExpenses(actor);
    final index =
        _book.recurringOccurrences.indexWhere((item) => item.id == occurrenceId);
    if (index < 0) {
      throw const ValidationException('That recurring occurrence was not found.');
    }
    final current = _book.recurringOccurrences[index];
    if (current.isPaid) {
      throw const ValidationException('That occurrence is already paid.');
    }
    if (current.isCancelled) {
      throw const ValidationException('That occurrence is cancelled.');
    }
    if (current.needsReview) {
      throw const ValidationException(
        'That occurrence has no recorded amount.',
      );
    }
    _book.recurringOccurrences[index] =
        current.copyWith(paidExpenseId: expenseId);
    await _store.persist();
  }

  EarnerSalaryCycle _lookup(
    AppSession actor,
    EarnerSalaryConfig profile,
    DateTime date,
  ) {
    final stored = _findStored(actor, profile.memberId, date);
    if (stored != null) return stored;
    final prior = _latestPrior(actor, profile.memberId, date);
    if (prior != null) return _chainFrom(actor, profile, prior.end, date);
    final terms = _termsOn(profile, date);
    if (terms == null) return _unrecorded(actor, profile, date);
    final bounds = _boundsFromTerms(actor, profile, terms, date);
    if (!bounds.end.isAfter(bounds.start)) return bounds;
    return _withPreview(profile, bounds);
  }

  EarnerSalaryCycle _chainFrom(
    AppSession actor,
    EarnerSalaryConfig profile,
    DateTime start,
    DateTime date,
  ) {
    var cursor = dateOnly(start);
    var guard = 0;
    while (guard < 2400) {
      final terms = _termsOn(profile, cursor);
      if (terms == null) {
        throw const ValidationException(
          'That salary date is outside the recorded cycles.',
        );
      }
      final end = _advance(cursor, terms);
      if (!end.isAfter(cursor)) {
        throw const ValidationException(
          'That salary date is outside the recorded cycles.',
        );
      }
      if (!date.isBefore(cursor) && date.isBefore(end)) {
        return _withPreview(
          profile,
          _calculator.between(
            householdId: actor.member.householdId,
            earnerId: profile.memberId,
            start: cursor,
            end: end,
            salaryDay: terms.salaryDay ?? 1,
            currencyCode: profile.currencyCode,
            frequency: terms.frequency,
          ),
        );
      }
      if (date.isBefore(cursor)) break;
      cursor = end;
      guard++;
    }
    throw const ValidationException('That salary date is outside the recorded cycles.');
  }

  EarnerSalaryCycle _withPreview(EarnerSalaryConfig profile, EarnerSalaryCycle bounds) {
    final today = dateOnly(_store.today());
    return EarnerSalaryCycle(
      id: bounds.id,
      householdId: bounds.householdId,
      earnerId: bounds.earnerId,
      start: bounds.start,
      end: bounds.end,
      expectedSalary: _expectedPreview(profile, bounds.start, bounds.end, today),
      currencyCode: bounds.currencyCode,
      salaryDay: bounds.salaryDay,
      frequency: bounds.frequency,
      status: _statusFor(bounds.start, bounds.end, today),
    );
  }

  EarnerSalaryCycle _unrecorded(
    AppSession actor,
    EarnerSalaryConfig profile,
    DateTime date,
  ) {
    return EarnerSalaryCycle(
      id: '${actor.member.householdId}:${profile.memberId}:unrecorded',
      householdId: actor.member.householdId,
      earnerId: profile.memberId,
      start: date,
      end: date,
      currencyCode: profile.currencyCode,
      salaryDay: profile.salaryDay ?? 1,
      frequency: profile.frequency,
      status: EarnerCycleStatus.unrecorded,
    );
  }

  EarnerSalaryCycle _boundsFromTerms(
    AppSession actor,
    EarnerSalaryConfig profile,
    _SalaryTerms terms,
    DateTime date,
  ) {
    if (terms.frequency == SalaryFrequency.weekly ||
        terms.frequency == SalaryFrequency.biweekly) {
      final anchor = terms.anchor;
      if (anchor == null) return _unrecorded(actor, profile, date);
      return _calculator.anchored(
        householdId: actor.member.householdId,
        earnerId: profile.memberId,
        anchor: anchor,
        length: terms.frequency == SalaryFrequency.weekly ? 7 : 14,
        date: date,
        currencyCode: profile.currencyCode,
        frequency: terms.frequency,
        salaryDay: terms.salaryDay ?? anchor.day,
      );
    }
    final day = terms.salaryDay;
    if (day == null || day < 1 || day > 31) {
      return _unrecorded(actor, profile, date);
    }
    return _calculator.monthly(
      householdId: actor.member.householdId,
      earnerId: profile.memberId,
      salaryDay: day,
      date: date,
      currencyCode: profile.currencyCode,
    );
  }

  DateTime _advance(DateTime start, _SalaryTerms terms) {
    if (terms.frequency == SalaryFrequency.weekly) {
      return start.add(const Duration(days: 7));
    }
    if (terms.frequency == SalaryFrequency.biweekly) {
      return start.add(const Duration(days: 14));
    }
    final day = terms.salaryDay;
    if (day == null || day < 1 || day > 31) {
      throw const ValidationException('Choose a salary day from 1 to 31.');
    }
    return _calculator.nextBoundary(start, day);
  }

  int? _expectedPreview(
    EarnerSalaryConfig profile,
    DateTime start,
    DateTime end,
    DateTime today,
  ) {
    final containsToday = !today.isBefore(start) && today.isBefore(end);
    final upcoming = start.isAfter(today);
    if (!containsToday && !upcoming) return null;
    final revision = _revisionOn(profile.memberId, start);
    if (revision != null) return revision.amount;
    if (!profile.active) return 0;
    if (!profile.isConfigured) return null;
    return profile.expectedAmount;
  }

  EarnerCycleStatus _statusFor(DateTime start, DateTime end, DateTime today) {
    if (start.isAfter(today)) return EarnerCycleStatus.upcoming;
    if (!today.isBefore(start) && today.isBefore(end)) return EarnerCycleStatus.open;
    return EarnerCycleStatus.unrecorded;
  }

  EarnerSalaryCycle? _findStored(AppSession actor, String earnerId, DateTime date) {
    for (final cycle in _book.earnerCycles.values) {
      if (cycle.householdId != actor.member.householdId) continue;
      if (cycle.earnerId != earnerId) continue;
      if (cycle.contains(date)) return cycle;
    }
    return null;
  }

  EarnerSalaryCycle? _latestPrior(AppSession actor, String earnerId, DateTime date) {
    EarnerSalaryCycle? prior;
    for (final cycle in _book.earnerCycles.values) {
      if (cycle.householdId != actor.member.householdId) continue;
      if (cycle.earnerId != earnerId) continue;
      if (cycle.end.isAfter(date)) continue;
      if (prior == null || cycle.end.isAfter(prior.end)) prior = cycle;
    }
    return prior;
  }

  _SalaryTerms? _termsOn(EarnerSalaryConfig profile, DateTime date) {
    final revision = _revisionOn(profile.memberId, date);
    if (revision != null) {
      return _SalaryTerms(
        frequency: revision.frequency,
        salaryDay: revision.salaryDay,
        anchor: revision.anchorDate,
        effectiveFrom: revision.effectiveFrom,
      );
    }
    if (profile.effectiveFrom != null &&
        dateOnly(date).isBefore(dateOnly(profile.effectiveFrom!))) {
      return null;
    }
    return _SalaryTerms(
      frequency: profile.frequency,
      salaryDay: profile.salaryDay,
      anchor: profile.anchorDate,
      effectiveFrom: profile.effectiveFrom ?? DateTime(1970, 1, 1),
    );
  }

  SalaryRevision? _revisionOn(String memberId, DateTime date) {
    SalaryRevision? best;
    for (final revision in _book.salaryRevisions) {
      if (revision.memberId != memberId) continue;
      if (dateOnly(revision.effectiveFrom).isAfter(dateOnly(date))) continue;
      if (best == null || revision.effectiveFrom.isAfter(best.effectiveFrom)) {
        best = revision;
      }
    }
    return best;
  }

  int _received(String cycleId) {
    var total = 0;
    for (final payment in _payments(cycleId)) {
      total += payment.amount;
    }
    return total;
  }

  List<SalaryPayment> _payments(String cycleId) {
    return _book.salaryPayments
        .where((payment) => payment.earnerCycleId == cycleId)
        .toList();
  }

  bool _isDuplicate({
    required String earnerId,
    required int amount,
    required DateTime date,
    required String? reference,
    required String? notes,
  }) {
    for (final payment in _book.salaryPayments) {
      if (reference != null &&
          payment.reference != null &&
          payment.reference == reference) {
        return true;
      }
      if (payment.earnerMemberId == earnerId &&
          payment.amount == amount &&
          dateOnly(payment.receivedDate) == date &&
          payment.reference == reference &&
          payment.notes == notes) {
        return true;
      }
    }
    return false;
  }

  int _linkedAmount(bool Function(ActualExpense expense) match) {
    var total = 0;
    for (final expense in _book.actualExpenses) {
      if (match(expense)) total += expense.amount;
    }
    return total;
  }

  bool _inRange(DateTime date, DateTime start, DateTime end) {
    final day = dateOnly(date);
    return !day.isBefore(start) && !day.isAfter(end);
  }

  EarnerSalaryConfig _profile(AppSession actor, String earnerId) {
    _sameHousehold(actor);
    final member = _earner(actor, earnerId);
    for (final earner in _store.activeProfile.earners) {
      if (earner.memberId == member.id) return earner;
    }
    return EarnerSalaryConfig(
      memberId: member.id,
      earnerName: member.name,
      currencyCode: _store.activeProfile.currencyCode,
    );
  }

  HouseholdMember _earner(AppSession actor, String earnerId) {
    final member = _store.findMember(earnerId);
    if (member == null || member.householdId != actor.member.householdId) {
      throw const ValidationException('That earner is not in this household.');
    }
    if (member.role != AppRole.earner) {
      throw const ValidationException('Salary can only be recorded for an earner.');
    }
    return member;
  }

  void _assertCanView(AppSession actor) {
    if (!actor.permissions.canViewSalaryPlan) {
      throw const PermissionDeniedException(
        'You do not have permission to view this salary plan.',
      );
    }
    _sameHousehold(actor);
  }

  void _sameHousehold(AppSession actor) {
    if (actor.member.householdId != _store.activeProfile.id) {
      throw const PermissionDeniedException(
        'Those records are not in this household.',
      );
    }
  }

  void _audit(AppSession actor, String action, String? detail) {
    _book.auditLog.add(FinancialAuditEntry(
      id: _store.ids.next('audit'),
      householdId: actor.member.householdId,
      actorId: actor.member.id,
      action: action,
      at: _store.today(),
      detail: detail,
    ));
  }

  String _householdCurrency(String? requested) {
    final household = _store.activeProfile.currencyCode;
    final code = (requested ?? household).trim().toUpperCase();
    if (code != household) {
      throw const ValidationException(
        'This income uses a different currency and cannot be added to the household currency.',
      );
    }
    return household;
  }

  String? _blank(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }
}

class _SalaryTerms {
  const _SalaryTerms({
    required this.frequency,
    required this.effectiveFrom,
    this.salaryDay,
    this.anchor,
  });

  final SalaryFrequency frequency;
  final int? salaryDay;
  final DateTime? anchor;
  final DateTime effectiveFrom;
}

/// Applies several ledger writes and restores the previous lists if one fails.
abstract final class LedgerTransaction {
  static void run(HouseholdLedger ledger, void Function() action) {
    final payments = [...ledger.salaryPayments];
    final cycles = Map<String, EarnerSalaryCycle>.from(ledger.earnerCycles);
    final income = [...ledger.otherIncomes];
    final templates = [...ledger.templates];
    final templateRevisions = [...ledger.templateRevisions];
    final occurrences = [...ledger.recurringOccurrences];
    final audit = [...ledger.auditLog];
    final revisions = [...ledger.salaryRevisions];
    final savings = [...ledger.savingsContributions];
    final savingsByCycle = Map<String, double>.from(ledger.savingsByCycle);
    final opening = ledger.openingBalance;
    try {
      action();
    } catch (_) {
      ledger.salaryPayments
        ..clear()
        ..addAll(payments);
      ledger.earnerCycles
        ..clear()
        ..addAll(cycles);
      ledger.otherIncomes
        ..clear()
        ..addAll(income);
      ledger.templates
        ..clear()
        ..addAll(templates);
      ledger.templateRevisions
        ..clear()
        ..addAll(templateRevisions);
      ledger.recurringOccurrences
        ..clear()
        ..addAll(occurrences);
      ledger.auditLog
        ..clear()
        ..addAll(audit);
      ledger.salaryRevisions
        ..clear()
        ..addAll(revisions);
      ledger.savingsContributions
        ..clear()
        ..addAll(savings);
      ledger.savingsByCycle
        ..clear()
        ..addAll(savingsByCycle);
      ledger.openingBalance = opening;
      rethrow;
    }
  }
}
