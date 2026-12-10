import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/features/auth/domain/auth_models.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';

abstract final class RouteGuard {
  static const _public = {
    RoutePaths.welcome,
    RoutePaths.signIn,
    RoutePaths.signUp,
    RoutePaths.forgotPassword,
  };

  static String? redirect({
    required AppSession? session,
    AuthState? account,
    required String location,
  }) {
    if (session != null) {
      if (_beforeMember(location) || location == '/') return RoutePaths.home;
      if (location == RoutePaths.salarySetup ||
          location == RoutePaths.inviteFamily) {
        return RoutePaths.home;
      }
      if (!canAccess(session, location)) return RoutePaths.home;
      return null;
    }
    if (account == null) {
      return location == RoutePaths.welcome ? null : RoutePaths.welcome;
    }
    if (account.status == AuthStatus.loading) {
      return location == RoutePaths.splash ? null : RoutePaths.splash;
    }
    if (!account.isAuthenticated) {
      if (location == RoutePaths.splash) return RoutePaths.welcome;
      return _public.contains(location) ? null : RoutePaths.welcome;
    }
    if (!account.emailVerified) {
      return location == RoutePaths.verifyEmail ? null : RoutePaths.verifyEmail;
    }
    if (account.family == null) {
      return _familyFlow(location) ? null : RoutePaths.familySetup;
    }
    final stage = account.family!.onboarding;
    if (stage == OnboardingStage.salary) {
      return location == RoutePaths.salarySetup ? null : RoutePaths.salarySetup;
    }
    if (stage == OnboardingStage.invite) {
      return location == RoutePaths.inviteFamily
          ? null
          : RoutePaths.inviteFamily;
    }
    if (location == RoutePaths.familySetup ||
        location == RoutePaths.createFamily ||
        location == RoutePaths.joinFamily ||
        location == RoutePaths.continueAs ||
        location.startsWith('${RoutePaths.continueAs}/')) {
      return null;
    }
    return RoutePaths.continueAs;
  }

  static bool _beforeMember(String location) {
    return location == RoutePaths.splash ||
        _public.contains(location) ||
        location == RoutePaths.verifyEmail ||
        _familyFlow(location) ||
        location == RoutePaths.continueAs ||
        location.startsWith('${RoutePaths.continueAs}/');
  }

  static bool _familyFlow(String location) {
    return location == RoutePaths.familySetup ||
        location == RoutePaths.createFamily ||
        location == RoutePaths.joinFamily;
  }

  static bool canAccess(AppSession session, String location) {
    final permissions = session.permissions;
    if (location.startsWith(RoutePaths.approvals)) {
      return PermissionPolicy.canDecide(session);
    }
    if (location.startsWith(RoutePaths.salarySettings)) {
      return permissions.canViewSalaryPlan;
    }
    if (location.startsWith(RoutePaths.purchaseHistory)) {
      return permissions.canViewSalaryPlan || permissions.canManageExpenses;
    }
    if (location.startsWith(RoutePaths.reports)) {
      return permissions.canViewSalaryPlan;
    }
    if (location.startsWith(RoutePaths.otherIncome)) {
      return permissions.canViewSalaryPlan || permissions.canManageOtherIncome;
    }
    if (location.startsWith(RoutePaths.earnerCycles)) {
      return permissions.canViewSalaryPlan;
    }
    if (location.startsWith(RoutePaths.expenseHistory)) {
      return permissions.canViewSalaryPlan || permissions.canManageExpenses;
    }
    if (location.startsWith(RoutePaths.recurringExpenses)) {
      return permissions.canViewSalaryPlan || permissions.canManageExpenses;
    }
    if (location.startsWith(RoutePaths.salary)) {
      return permissions.canViewSalaryPlan;
    }
    if (location.startsWith(RoutePaths.permissions)) {
      return permissions.canManageMemberPermissions;
    }
    if (location.startsWith(RoutePaths.schedule)) {
      return permissions.canSchedulePurchases;
    }
    if (location.startsWith(RoutePaths.scan)) {
      return permissions.canUseSmartScan;
    }
    if (location.startsWith(RoutePaths.inventory)) {
      return permissions.canViewInventory;
    }
    if (location.startsWith(RoutePaths.requestNew)) {
      return permissions.canViewRequests && permissions.canSubmitRequests;
    }
    if (location.startsWith(RoutePaths.requests)) {
      return permissions.canViewRequests;
    }
    return true;
  }
}
