import 'dart:convert';

import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';

/// Where a tapped device notification should open.
///
/// A missing occurrence, another household, or a member who cannot see
/// reminders lands on the in-app notification list.
String notificationDestination({
  required String? payload,
  required AppSession? session,
  required MockHouseholdStore store,
}) {
  if (payload == null || payload.isEmpty) return RoutePaths.notifications;
  try {
    final decoded = jsonDecode(payload);
    if (decoded is! Map) return RoutePaths.notifications;
    final data = Map<String, dynamic>.from(decoded);
    final householdId = data['householdId'] as String?;
    final templateId = data['templateId'] as String?;
    final occurrenceId = data['occurrenceId'] as String?;
    if (session == null ||
        householdId == null ||
        templateId == null ||
        occurrenceId == null) {
      return RoutePaths.notifications;
    }
    if (session.member.householdId != householdId) {
      return RoutePaths.notifications;
    }
    final permissions = session.permissions;
    final allowed = permissions.canManageExpenses || permissions.canViewSalaryPlan;
    if (!allowed) return RoutePaths.notifications;
    final ledger = store.ledgerFor(householdId);
    final occurrence = ledger.recurringOccurrences.any(
      (item) => item.id == occurrenceId && item.householdId == householdId,
    );
    final template = ledger.templates.any(
      (item) => item.id == templateId && !item.archived,
    );
    if (!occurrence || !template) return RoutePaths.notifications;
    return '${RoutePaths.recurringExpenses}/$templateId/occurrences';
  } catch (_) {
    return RoutePaths.notifications;
  }
}
