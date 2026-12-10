import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';

/// Product rules that stay fixed while the rest of access is configurable.
abstract final class PermissionPolicy {
  static bool canDecide(AppSession session) {
    return session.role == AppRole.earner &&
        session.permissions.canApproveRequests;
  }

  static void assertCanDecide(AppSession session) {
    if (!canDecide(session)) {
      throw const PermissionDeniedException(
        'Only an authorized earner can approve, defer, or reject requests.',
      );
    }
  }

  static void assertCanManageExpenses(AppSession session) {
    if (!session.permissions.canManageExpenses) {
      throw const PermissionDeniedException(
        'You do not have permission to record household expenses.',
      );
    }
  }

  static void assertCanEditSalary(AppSession session) {
    if (!session.permissions.canEditSalaryPlan) {
      throw const PermissionDeniedException(
        'You do not have permission to edit this salary cycle.',
      );
    }
  }

  static bool canConfirmSalary(AppSession session) {
    return session.role == AppRole.earner &&
        session.permissions.canEditSalaryPlan;
  }

  static void assertCanConfirmSalary(AppSession session) {
    if (!canConfirmSalary(session)) {
      throw const PermissionDeniedException(
        'Only an authorized earner can confirm salary received.',
      );
    }
  }

  static void assertCanManageOtherIncome(AppSession session) {
    if (!session.permissions.canManageOtherIncome) {
      throw const PermissionDeniedException(
        'You do not have permission to manage other household income.',
      );
    }
  }

  static void assertCanUpdateFutureAmount(AppSession session) {
    if (!session.permissions.canManageRecurringDefaults) {
      throw const PermissionDeniedException(
        'Updating future amounts requires permission to manage recurring defaults.',
      );
    }
  }

  static void assertCanSubmit(AppSession session) {
    if (!session.permissions.canSubmitRequests) {
      throw const PermissionDeniedException(
        'You do not have permission to submit household requests.',
      );
    }
  }

  static void assertCanScan(AppSession session) {
    if (!session.permissions.canUseSmartScan) {
      throw const PermissionDeniedException(
        'You do not have permission to use Smart Scan.',
      );
    }
  }

  static void assertCanManageInventory(AppSession session) {
    if (!session.permissions.canManageInventory) {
      throw const PermissionDeniedException(
        'You do not have permission to change inventory.',
      );
    }
  }

  static void assertCanSchedule(AppSession session) {
    if (!session.permissions.canSchedulePurchases) {
      throw const PermissionDeniedException(
        'You do not have permission to schedule purchases.',
      );
    }
  }

  static void assertCanManagePermissions(AppSession session) {
    if (!session.permissions.canManageMemberPermissions) {
      throw const PermissionDeniedException(
        'You do not have permission to change family access.',
      );
    }
  }
}
