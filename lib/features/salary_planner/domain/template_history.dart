import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';

/// Counts from one historical reconciliation pass.
class HistoricalReconciliation {
  const HistoricalReconciliation({
    required this.corrected,
    required this.preserved,
    required this.markedForReview,
  });

  final int corrected;
  final int preserved;
  final int markedForReview;
}

/// Fields that change what a future occurrence shows or when it falls.
bool templateContentChanged(
  RecurringExpenseTemplate before,
  RecurringExpenseTemplate after,
) {
  return before.name != after.name ||
      before.defaultAmount != after.defaultAmount ||
      before.category != after.category ||
      before.note != after.note ||
      before.frequency != after.frequency ||
      before.dueDay != after.dueDay ||
      !_sameDay(before.anchorDate, after.anchorDate) ||
      !_sameDay(before.effectiveFrom, after.effectiveFrom) ||
      !_sameDay(before.effectiveUntil, after.effectiveUntil) ||
      before.preferredEarnerId != after.preferredEarnerId;
}

RecurringTemplateRevision templateRevision({
  required String id,
  required String householdId,
  required RecurringExpenseTemplate template,
  required DateTime effectiveFrom,
  DateTime? effectiveUntil,
}) {
  return RecurringTemplateRevision(
    id: id,
    householdId: householdId,
    templateId: template.id,
    effectiveFrom: dateOnly(effectiveFrom),
    effectiveUntil: effectiveUntil == null ? null : dateOnly(effectiveUntil),
    name: template.name,
    amount: template.defaultAmount,
    category: template.category,
    frequency: template.frequency,
    dueDay: template.dueDay,
    anchorDate: template.anchorDate,
    windowStart: template.effectiveFrom,
    windowEnd: template.effectiveUntil,
    note: template.note,
    preferredEarnerId: template.preferredEarnerId,
  );
}

/// Closes the revision that was open before [today] and records [next] from today.
///
/// A second edit on the same day replaces today's revision. A template with no
/// earlier revision records the previous values only from the current month.
void recordTemplateRevision({
  required List<RecurringTemplateRevision> revisions,
  required String householdId,
  required RecurringExpenseTemplate previous,
  required RecurringExpenseTemplate next,
  required DateTime today,
  required String revisionId,
}) {
  if (!templateContentChanged(previous, next)) return;
  final day = dateOnly(today);
  final existing = [
    for (final revision in revisions)
      if (revision.templateId == previous.id) revision,
  ];
  final startsToday = existing.any(
    (revision) => dateOnly(revision.effectiveFrom) == day,
  );
  if (startsToday) {
    revisions.removeWhere((revision) =>
        revision.templateId == previous.id &&
        !dateOnly(revision.effectiveFrom).isBefore(day));
    revisions.add(templateRevision(
      id: revisionId,
      householdId: householdId,
      template: next,
      effectiveFrom: day,
    ));
    return;
  }
  final open = existing.where((revision) =>
      revision.effectiveFrom.isBefore(day) &&
      (revision.effectiveUntil == null ||
          dateOnly(revision.effectiveUntil!).isAfter(day)));
  if (open.isEmpty) {
    final monthStart = DateTime(day.year, day.month);
    var from = monthStart;
    if (previous.effectiveFrom != null &&
        dateOnly(previous.effectiveFrom!).isAfter(from)) {
      from = dateOnly(previous.effectiveFrom!);
    }
    if (from.isBefore(day)) {
      revisions.add(templateRevision(
        id: '$revisionId-prior',
        householdId: householdId,
        template: previous,
        effectiveFrom: from,
        effectiveUntil: day,
      ));
    }
  } else {
    for (var index = 0; index < revisions.length; index++) {
      final revision = revisions[index];
      if (revision.templateId != previous.id) continue;
      if (!revision.effectiveFrom.isBefore(day)) continue;
      if (revision.effectiveUntil != null &&
          !dateOnly(revision.effectiveUntil!).isAfter(day)) {
        continue;
      }
      revisions[index] = revision.copyWith(effectiveUntil: day);
    }
  }
  revisions.removeWhere((revision) =>
      revision.templateId == previous.id &&
      !dateOnly(revision.effectiveFrom).isBefore(day));
  revisions.add(templateRevision(
    id: revisionId,
    householdId: householdId,
    template: next,
    effectiveFrom: day,
  ));
}

/// The revision explains [due] when its window contains the date and the date
/// is one of that revision's scheduled dues.
bool revisionExplainsDate(
  RecurringTemplateRevision revision,
  DateTime due, {
  required int salaryDay,
}) {
  if (!revision.covers(due)) return false;
  final day = dateOnly(due);
  if (revision.frequency == RecurrenceFrequency.monthly) {
    final dueDay = revision.dueDay ?? salaryDay;
    final last = DateTime(day.year, day.month + 1, 0).day;
    final expected = dueDay > last ? last : (dueDay < 1 ? 1 : dueDay);
    return day.day == expected;
  }
  final length = switch (revision.frequency) {
    RecurrenceFrequency.daily => 1,
    RecurrenceFrequency.weekly => 7,
    RecurrenceFrequency.biweekly => 14,
    RecurrenceFrequency.monthly => 0,
  };
  final anchor =
      revision.anchorDate ?? revision.windowStart ?? revision.effectiveFrom;
  if (length == 0) return false;
  return const EarnerCycleCalculator().alignedStart(anchor, length, day) == day;
}

/// Corrects unpaid past rows from a known revision. Paid rows, snapshots, and
/// actual expenses are left untouched. Unknown rows are marked for review.
HistoricalReconciliation reconcileOccurrences({
  required List<RecurringOccurrence> occurrences,
  required List<RecurringTemplateRevision> revisions,
  required int salaryDay,
  required DateTime today,
  required String householdId,
}) {
  final day = dateOnly(today);
  var corrected = 0;
  var preserved = 0;
  var markedForReview = 0;
  for (var index = 0; index < occurrences.length; index++) {
    final item = occurrences[index];
    if (item.householdId != householdId) continue;
    if (!dateOnly(item.dueDate).isBefore(day) ||
        item.isPaid ||
        item.isCancelled ||
        item.needsReview) {
      preserved++;
      continue;
    }
    RecurringTemplateRevision? match;
    for (final revision in revisions) {
      if (revision.householdId != householdId) continue;
      if (revision.templateId != item.templateId) continue;
      if (revisionExplainsDate(revision, item.dueDate, salaryDay: salaryDay)) {
        match = revision;
        break;
      }
    }
    if (match == null) {
      occurrences[index] = item.copyWith(needsReview: true);
      markedForReview++;
      continue;
    }
    final amount = match.amount.round();
    final category = match.category.name;
    final earner = match.preferredEarnerId;
    final same = item.name == match.name &&
        item.amount == amount &&
        item.categoryName == category &&
        (earner == null || item.preferredEarnerId == earner);
    if (same) {
      preserved++;
      continue;
    }
    occurrences[index] = item.copyWith(
      name: match.name,
      amount: amount,
      categoryName: category,
      preferredEarnerId: earner,
    );
    corrected++;
  }
  return HistoricalReconciliation(
    corrected: corrected,
    preserved: preserved,
    markedForReview: markedForReview,
  );
}

bool _sameDay(DateTime? left, DateTime? right) {
  if (left == null || right == null) return left == null && right == null;
  return dateOnly(left) == dateOnly(right);
}
