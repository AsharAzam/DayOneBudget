/// Spring Boot contract. There is intentionally no payments or tax resource.
abstract final class ApiEndpoints {
  static const session = '/api/v1/session';
  static const signOut = '/api/v1/session/sign-out';
  static const authRegister = '/api/v1/auth/register';
  static const authLogin = '/api/v1/auth/login';
  static const authForgotPassword = '/api/v1/auth/forgot-password';
  static const authResetPassword = '/api/v1/auth/reset-password';
  static const authVerifyEmail = '/api/v1/auth/verify-email';
  static const authFamilies = '/api/v1/auth/families';
  static const authJoinFamily = '/api/v1/auth/families/join';
  static const authInvitations = '/api/v1/auth/families/invitations';
  static const authSignOut = '/api/v1/auth/sign-out';
  static const authSession = '/api/v1/auth/session';
  static const smartScan = '/api/v1/smart-scan';
  static const aiAssist = '/api/v1/ai/assist';

  static String salaryPlan(String householdId) =>
      '/api/v1/households/$householdId/salary-plan';

  static String cycleBudget(String householdId) =>
      '/api/v1/households/$householdId/salary-cycles/budget';

  static String salaryPayments(String householdId) =>
      '/api/v1/households/$householdId/salary-payments';

  static String salarySummary(String householdId) =>
      '/api/v1/households/$householdId/salary-summary';

  static String salarySettings(String householdId) =>
      '/api/v1/households/$householdId/salary-settings';

  static const authOnboarding = '/api/v1/auth/families/onboarding';
  static const authFamilyPreview = '/api/v1/auth/families/preview';

  static String cycleSavings(String householdId, String cycleId) =>
      '/api/v1/households/$householdId/salary-cycles/$cycleId/savings';

  static String requestAllocation(String householdId, String requestId) =>
      '/api/v1/households/$householdId/purchase-requests/$requestId/allocation';

  static String plannerDefer(String householdId, String requestId) =>
      '/api/v1/households/$householdId/purchase-requests/$requestId/planner-defer';

  static String cycleExpense(String householdId, String expenseId) =>
      '/api/v1/households/$householdId/cycle-expenses/$expenseId';

  static String cycleExpenses(String householdId) =>
      '/api/v1/households/$householdId/cycle-expenses';

  static String requests(String householdId) =>
      '/api/v1/households/$householdId/purchase-requests';

  static String decision(String householdId, String requestId) =>
      '/api/v1/households/$householdId/purchase-requests/$requestId/decision';

  static String approvalHistory(String householdId) =>
      '/api/v1/households/$householdId/purchase-requests/history';

  static String carryForward(String householdId) =>
      '/api/v1/households/$householdId/purchase-requests/carry-forward';

  static String allocations(String householdId) =>
      '/api/v1/households/$householdId/purchase-requests/allocations';

  static String targetCycles(String householdId) =>
      '/api/v1/households/$householdId/salary-cycles/upcoming';

  static String inventory(String householdId) =>
      '/api/v1/households/$householdId/inventory';

  static String schedule(String householdId) =>
      '/api/v1/households/$householdId/scheduled-purchases';

  static String scheduleItem(String householdId, String itemId) =>
      '/api/v1/households/$householdId/scheduled-purchases/$itemId';

  static String notifications(String householdId) =>
      '/api/v1/households/$householdId/notifications';

  static String readNotifications(String householdId) =>
      '/api/v1/households/$householdId/notifications/read';

  static String permissions(String householdId) =>
      '/api/v1/households/$householdId/permissions';

  static String memberPermissions(String householdId, String memberId) =>
      '/api/v1/households/$householdId/members/$memberId/permissions';
}
