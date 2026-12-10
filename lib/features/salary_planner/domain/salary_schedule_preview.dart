import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';

enum SalaryDraftIssue { amount, salaryDay, anchor, effective, currency }

/// Form checks for a salary schedule change. The ledger still enforces
/// permissions and the same day and anchor rules when the change is saved.
SalaryDraftIssue? salaryDraftIssue({
  required int? amount,
  required SalaryFrequency frequency,
  required int? salaryDay,
  required DateTime? anchor,
  required DateTime? effective,
  required String currency,
  required String householdCurrency,
  required DateTime today,
}) {
  if (amount == null || amount <= 0) return SalaryDraftIssue.amount;
  if (frequency == SalaryFrequency.monthly) {
    if (salaryDay == null || salaryDay < 1 || salaryDay > 31) {
      return SalaryDraftIssue.salaryDay;
    }
  } else if (anchor == null) {
    return SalaryDraftIssue.anchor;
  }
  if (effective == null) return SalaryDraftIssue.effective;
  final when = dateOnly(effective);
  final earliest = DateTime(2000);
  final latest = DateTime(today.year + 10, today.month, today.day);
  if (when.isBefore(earliest) || when.isAfter(latest)) {
    return SalaryDraftIssue.effective;
  }
  if (currency.trim().toUpperCase() != householdCurrency.trim().toUpperCase()) {
    return SalaryDraftIssue.currency;
  }
  return null;
}

/// Read-only picture of a salary change before it is saved.
///
/// [nextStart] and [nextEnd] are the first cycle that begins on or after the
/// effective date. A recorded cycle is never moved. When one already covers
/// the effective date, the next cycle begins on that cycle's exclusive end.
class SalarySchedulePreview {
  const SalarySchedulePreview({
    required this.currentFrequency,
    required this.currentStart,
    required this.currentEnd,
    required this.currentExpected,
    required this.currentUnrecorded,
    required this.newFrequency,
    required this.newAmount,
    required this.salaryDay,
    required this.anchorDate,
    required this.effectiveFrom,
    required this.focusStart,
    required this.focusEnd,
    required this.focusRecorded,
    required this.nextStart,
    required this.nextEnd,
    required this.recordedFixesBoundary,
    required this.anchorAlignedStart,
    required this.appliesOnFollowingCycle,
  });

  final SalaryFrequency currentFrequency;
  final DateTime currentStart;
  final DateTime currentEnd;
  final int? currentExpected;
  final bool currentUnrecorded;
  final SalaryFrequency newFrequency;
  final int newAmount;
  final int salaryDay;
  final DateTime? anchorDate;
  final DateTime effectiveFrom;
  final DateTime focusStart;
  final DateTime focusEnd;
  final bool focusRecorded;
  final DateTime nextStart;
  final DateTime nextEnd;
  final bool recordedFixesBoundary;
  final DateTime? anchorAlignedStart;
  final bool appliesOnFollowingCycle;

  bool get anchorCanApplyNow {
    final aligned = anchorAlignedStart;
    if (newFrequency == SalaryFrequency.monthly || aligned == null) {
      return false;
    }
    return dateOnly(aligned) == dateOnly(nextStart);
  }

  bool get focusDiffersFromNext =>
      dateOnly(focusStart) != dateOnly(nextStart) ||
      dateOnly(focusEnd) != dateOnly(nextEnd);
}

/// Projects the next cycle with the ledger's current rules.
///
/// Recorded cycles stay as stored. After one of them, the following cycle
/// starts on its exclusive end and then steps by 7 days, 14 days, or the
/// next monthly salary day. The anchor is not given a new boundary rule here.
SalarySchedulePreview projectSalarySchedule({
  required String householdId,
  required EarnerSalaryConfig profile,
  required List<EarnerSalaryCycle> stored,
  required List<SalaryRevision> revisions,
  required SalaryRevision pending,
  required DateTime today,
  required EarnerSalaryCycle currentCycle,
}) {
  final memberId = profile.memberId;
  final when = dateOnly(pending.effectiveFrom);
  final day = dateOnly(today);
  final focus = when.isAfter(day) ? when : day;
  final owned = stored
      .where(
        (cycle) =>
            cycle.householdId == householdId && cycle.earnerId == memberId,
      )
      .toList();
  final storedAtFocus = _findStored(owned, focus);
  final EarnerSalaryCycle focusCycle;
  final EarnerSalaryCycle next;
  if (storedAtFocus != null) {
    focusCycle = storedAtFocus;
    next = _lookup(
      householdId: householdId,
      profile: profile,
      stored: owned,
      revisions: revisions,
      pending: pending,
      date: storedAtFocus.end,
    );
    if (dateOnly(next.start) != dateOnly(storedAtFocus.end)) {
      throw const ValidationException(
        'This change would leave a gap between salary cycles.',
      );
    }
  } else {
    focusCycle = _lookup(
      householdId: householdId,
      profile: profile,
      stored: owned,
      revisions: revisions,
      pending: pending,
      date: focus,
    );
    if (!focusCycle.end.isAfter(focusCycle.start)) {
      throw ValidationException(
        pending.frequency == SalaryFrequency.monthly
            ? 'Choose a salary day from 1 to 31.'
            : 'Choose the date this salary cycle starts.',
      );
    }
    if (focusCycle.start.isBefore(when)) {
      next = _lookup(
        householdId: householdId,
        profile: profile,
        stored: owned,
        revisions: revisions,
        pending: pending,
        date: focusCycle.end,
      );
      if (dateOnly(next.start) != dateOnly(focusCycle.end)) {
        throw const ValidationException(
          'This change would leave a gap between salary cycles.',
        );
      }
    } else {
      next = focusCycle;
    }
  }
  if (next.start.isBefore(focusCycle.end) &&
      dateOnly(next.start) != dateOnly(focusCycle.start)) {
    throw const ValidationException(
      'This change would overlap a salary cycle.',
    );
  }
  final length = switch (pending.frequency) {
    SalaryFrequency.weekly => 7,
    SalaryFrequency.biweekly => 14,
    SalaryFrequency.monthly => null,
  };
  final anchor = pending.anchorDate;
  final aligned = length == null || anchor == null
      ? null
      : const EarnerCycleCalculator().alignedStart(anchor, length, next.start);
  final recordedFixes = owned.any(
    (cycle) => !dateOnly(cycle.end).isAfter(dateOnly(next.start)),
  );
  final unrecorded = currentCycle.status == EarnerCycleStatus.unrecorded ||
      !currentCycle.end.isAfter(currentCycle.start);
  return SalarySchedulePreview(
    currentFrequency: currentCycle.frequency,
    currentStart: dateOnly(currentCycle.start),
    currentEnd: dateOnly(currentCycle.end),
    currentExpected: unrecorded ? null : currentCycle.expectedSalary,
    currentUnrecorded: unrecorded,
    newFrequency: pending.frequency,
    newAmount: pending.amount,
    salaryDay: pending.salaryDay,
    anchorDate: pending.anchorDate == null ? null : dateOnly(pending.anchorDate!),
    effectiveFrom: when,
    focusStart: dateOnly(focusCycle.start),
    focusEnd: dateOnly(focusCycle.end),
    focusRecorded: storedAtFocus != null,
    nextStart: dateOnly(next.start),
    nextEnd: dateOnly(next.end),
    recordedFixesBoundary: recordedFixes,
    anchorAlignedStart: aligned == null ? null : dateOnly(aligned),
    appliesOnFollowingCycle: dateOnly(next.start) != dateOnly(focusCycle.start),
  );
}

EarnerSalaryCycle? _findStored(List<EarnerSalaryCycle> stored, DateTime date) {
  for (final cycle in stored) {
    if (cycle.contains(date)) return cycle;
  }
  return null;
}

EarnerSalaryCycle? _latestPrior(List<EarnerSalaryCycle> stored, DateTime date) {
  EarnerSalaryCycle? prior;
  for (final cycle in stored) {
    if (dateOnly(cycle.end).isAfter(dateOnly(date))) continue;
    if (prior == null || dateOnly(cycle.end).isAfter(dateOnly(prior.end))) {
      prior = cycle;
    }
  }
  return prior;
}

class _Terms {
  const _Terms(this.frequency, this.salaryDay, this.anchor);

  final SalaryFrequency frequency;
  final int? salaryDay;
  final DateTime? anchor;
}

_Terms? _termsOn({
  required EarnerSalaryConfig profile,
  required List<SalaryRevision> revisions,
  required SalaryRevision pending,
  required DateTime date,
}) {
  SalaryRevision? best;
  for (final revision in revisions) {
    if (revision.memberId != profile.memberId) continue;
    if (dateOnly(revision.effectiveFrom).isAfter(dateOnly(date))) continue;
    if (best == null ||
        dateOnly(revision.effectiveFrom).isAfter(dateOnly(best.effectiveFrom))) {
      best = revision;
    }
  }
  if (pending.memberId == profile.memberId &&
      !dateOnly(pending.effectiveFrom).isAfter(dateOnly(date))) {
    if (best == null ||
        dateOnly(pending.effectiveFrom).isAfter(dateOnly(best.effectiveFrom))) {
      best = pending;
    }
  }
  if (best != null) {
    return _Terms(best.frequency, best.salaryDay, best.anchorDate);
  }
  if (profile.effectiveFrom != null &&
      dateOnly(date).isBefore(dateOnly(profile.effectiveFrom!))) {
    return null;
  }
  return _Terms(profile.frequency, profile.salaryDay, profile.anchorDate);
}

EarnerSalaryCycle _lookup({
  required String householdId,
  required EarnerSalaryConfig profile,
  required List<EarnerSalaryCycle> stored,
  required List<SalaryRevision> revisions,
  required SalaryRevision pending,
  required DateTime date,
}) {
  final storedHit = _findStored(stored, date);
  if (storedHit != null) return storedHit;
  final prior = _latestPrior(stored, date);
  if (prior != null) {
    return _chain(
      householdId: householdId,
      profile: profile,
      revisions: revisions,
      pending: pending,
      start: prior.end,
      date: date,
    );
  }
  final terms = _termsOn(
    profile: profile,
    revisions: revisions,
    pending: pending,
    date: date,
  );
  if (terms == null) {
    return _unrecorded(householdId, profile, date);
  }
  return _bounds(householdId, profile, terms, date);
}

EarnerSalaryCycle _chain({
  required String householdId,
  required EarnerSalaryConfig profile,
  required List<SalaryRevision> revisions,
  required SalaryRevision pending,
  required DateTime start,
  required DateTime date,
}) {
  var cursor = dateOnly(start);
  const calculator = EarnerCycleCalculator();
  for (var guard = 0; guard < 2400; guard++) {
    final terms = _termsOn(
      profile: profile,
      revisions: revisions,
      pending: pending,
      date: cursor,
    );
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
      return calculator.between(
        householdId: householdId,
        earnerId: profile.memberId,
        start: cursor,
        end: end,
        salaryDay: terms.salaryDay ?? 1,
        currencyCode: profile.currencyCode,
        frequency: terms.frequency,
      );
    }
    if (dateOnly(date).isBefore(cursor)) break;
    cursor = end;
  }
  throw const ValidationException(
    'That salary date is outside the recorded cycles.',
  );
}

EarnerSalaryCycle _bounds(
  String householdId,
  EarnerSalaryConfig profile,
  _Terms terms,
  DateTime date,
) {
  const calculator = EarnerCycleCalculator();
  if (terms.frequency == SalaryFrequency.weekly ||
      terms.frequency == SalaryFrequency.biweekly) {
    final anchor = terms.anchor;
    if (anchor == null) return _unrecorded(householdId, profile, date);
    return calculator.anchored(
      householdId: householdId,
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
    return _unrecorded(householdId, profile, date);
  }
  return calculator.monthly(
    householdId: householdId,
    earnerId: profile.memberId,
    salaryDay: day,
    date: date,
    currencyCode: profile.currencyCode,
  );
}

DateTime _advance(DateTime start, _Terms terms) {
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
  return const EarnerCycleCalculator().nextBoundary(start, day);
}

EarnerSalaryCycle _unrecorded(
  String householdId,
  EarnerSalaryConfig profile,
  DateTime date,
) {
  final day = dateOnly(date);
  return EarnerSalaryCycle(
    id: '$householdId:${profile.memberId}:unrecorded',
    householdId: householdId,
    earnerId: profile.memberId,
    start: day,
    end: day,
    currencyCode: profile.currencyCode,
    salaryDay: profile.salaryDay ?? 1,
    frequency: profile.frequency,
    status: EarnerCycleStatus.unrecorded,
  );
}
