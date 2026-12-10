import 'package:day_one_budget/app/router/back_navigation.dart';
import 'package:day_one_budget/app/router/route_guard.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/features/ai_assistant/presentation/ai_assistant_screen.dart';
import 'package:day_one_budget/features/approvals/presentation/approval_detail_screen.dart';
import 'package:day_one_budget/features/approvals/presentation/approval_history_screen.dart';
import 'package:day_one_budget/features/approvals/presentation/household_requests_inbox_screen.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/family_permissions/presentation/permissions_screen.dart';
import 'package:day_one_budget/features/home/presentation/home_screen.dart';
import 'package:day_one_budget/features/home/presentation/household_dashboard.dart';
import 'package:day_one_budget/features/household_inventory/presentation/inventory_screen.dart';
import 'package:day_one_budget/features/household_requests/presentation/my_requests_screen.dart';
import 'package:day_one_budget/features/household_requests/presentation/request_detail_screen.dart';
import 'package:day_one_budget/features/household_requests/presentation/request_form_screen.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_settings_screen.dart';
import 'package:day_one_budget/features/notifications/presentation/notifications_screen.dart';
import 'package:day_one_budget/features/purchase_scheduler/presentation/purchase_scheduler_screen.dart';
import 'package:day_one_budget/features/reports/presentation/reports_screen.dart';
import 'package:day_one_budget/features/salary_planner/presentation/add_expense_screen.dart';
import 'package:day_one_budget/features/salary_planner/presentation/earner_cycles_screen.dart';
import 'package:day_one_budget/features/salary_planner/presentation/other_income_screen.dart';
import 'package:day_one_budget/features/salary_planner/presentation/purchase_detail_screen.dart';
import 'package:day_one_budget/features/salary_planner/presentation/purchase_history_screen.dart';
import 'package:day_one_budget/features/salary_planner/presentation/recurring_expense_form_screen.dart';
import 'package:day_one_budget/features/salary_planner/presentation/recurring_expenses_screen.dart';
import 'package:day_one_budget/features/salary_planner/presentation/recurring_occurrences_screen.dart';
import 'package:day_one_budget/features/salary_planner/presentation/expense_history_screen.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_payment_history_screen.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_planner_screen.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_settings_screen.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_setup_screen.dart';
import 'package:day_one_budget/features/backup/presentation/backup_screen.dart';
import 'package:day_one_budget/features/legal/presentation/licenses_screen.dart';
import 'package:day_one_budget/features/auth/domain/auth_models.dart';
import 'package:day_one_budget/features/auth/presentation/auth_controller.dart';
import 'package:day_one_budget/features/auth/presentation/auth_screens.dart';
import 'package:day_one_budget/features/auth/presentation/family_screens.dart';
import 'package:day_one_budget/features/session/presentation/member_pin_screen.dart';
import 'package:day_one_budget/features/session/presentation/role_select_screen.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:day_one_budget/features/shell/presentation/app_shell.dart';
import 'package:day_one_budget/features/smart_scan/presentation/ai_result_screen.dart';
import 'package:day_one_budget/features/smart_scan/presentation/product_request_form_screen.dart';
import 'package:day_one_budget/features/smart_scan/presentation/scan_preview_screen.dart';
import 'package:day_one_budget/features/smart_scan/presentation/scan_processing_screen.dart';
import 'package:day_one_budget/features/smart_scan/presentation/scan_success_screen.dart';
import 'package:day_one_budget/features/smart_scan/presentation/smart_scan_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen<AppSession?>(sessionControllerProvider, (previous, next) {
    refresh.value++;
  });
  ref.listen<AuthState>(authControllerProvider, (previous, next) {
    refresh.value++;
  });
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: RoutePaths.splash,
    refreshListenable: refresh,
    redirect: (context, state) {
      return RouteGuard.redirect(
        session: ref.read(sessionControllerProvider),
        account: ref.read(authControllerProvider),
        location: state.matchedLocation,
      );
    },
    routes: [
      GoRoute(
        path: RoutePaths.splash,
        builder: (context, state) => _page(const SplashScreen()),
      ),
      GoRoute(
        path: RoutePaths.welcome,
        builder: (context, state) => _page(const WelcomeScreen()),
      ),
      GoRoute(
        path: RoutePaths.signIn,
        builder: (context, state) => _page(const SignInScreen()),
      ),
      GoRoute(
        path: RoutePaths.signUp,
        builder: (context, state) => _page(const SignUpScreen()),
      ),
      GoRoute(
        path: RoutePaths.forgotPassword,
        builder: (context, state) => _page(const ForgotPasswordScreen()),
      ),
      GoRoute(
        path: RoutePaths.verifyEmail,
        builder: (context, state) => _page(const VerifyEmailScreen()),
      ),
      GoRoute(
        path: RoutePaths.familySetup,
        builder: (context, state) => _page(const FamilySetupScreen()),
        routes: [
          GoRoute(
            path: 'create',
            builder: (context, state) => _page(const CreateFamilyScreen()),
          ),
          GoRoute(
            path: 'join',
            builder: (context, state) => _page(const JoinFamilyScreen()),
          ),
          GoRoute(
            path: 'salary',
            builder: (context, state) => _page(const SalarySetupScreen()),
          ),
          GoRoute(
            path: 'invite',
            builder: (context, state) => _page(const InviteFamilyScreen()),
          ),
        ],
      ),
      GoRoute(
        path: RoutePaths.continueAs,
        builder: (context, state) => _page(const RoleSelectScreen()),
        routes: [
          GoRoute(
            path: ':memberId',
            builder: (context, state) => _page(MemberPinScreen(
              memberId: state.pathParameters['memberId']!,
            )),
          ),
        ],
      ),
      ShellRoute(
        builder: (context, state, child) => BackNavigation(
          shell: true,
          child: AppShell(child: child),
        ),
        routes: [
          GoRoute(
            path: RoutePaths.home,
            builder: (context, state) => _page(const HomeScreen()),
          ),
          GoRoute(
            path: RoutePaths.salary,
            builder: (context, state) => _page(const SalaryPlannerScreen()),
            routes: [
              GoRoute(
                path: 'history',
                builder: (context, state) =>
                    _page(const SalaryPaymentHistoryScreen()),
              ),
              GoRoute(
                path: 'purchases',
                builder: (context, state) =>
                    _page(const PurchaseHistoryScreen()),
                routes: [
                  GoRoute(
                    path: ':purchaseId',
                    builder: (context, state) => _page(PurchaseDetailScreen(
                      expenseId: state.pathParameters['purchaseId']!,
                    )),
                  ),
                ],
              ),
              GoRoute(
                path: 'reports',
                builder: (context, state) => _page(const ReportsScreen()),
              ),
              GoRoute(
                path: 'earners',
                builder: (context, state) => _page(const EarnerCyclesScreen()),
              ),
              GoRoute(
                path: 'income',
                builder: (context, state) => _page(const OtherIncomeScreen()),
              ),
              GoRoute(
                path: 'activity',
                builder: (context, state) => _page(const ActivityScreen()),
              ),
              GoRoute(
                path: 'expenses',
                builder: (context, state) =>
                    _page(const ExpenseHistoryScreen()),
                routes: [
                  GoRoute(
                    path: 'new',
                    builder: (context, state) => _page(AddExpenseScreen(
                      occurrenceId: state.uri.queryParameters['occurrence'],
                    )),
                  ),
                  GoRoute(
                    path: ':expenseId',
                    builder: (context, state) => _page(AddExpenseScreen(
                      expenseId: state.pathParameters['expenseId'],
                    )),
                  ),
                ],
              ),
            ],
          ),
          GoRoute(
            path: RoutePaths.approvals,
            builder: (context, state) =>
                _page(const HouseholdRequestsInboxScreen()),
            routes: [
              GoRoute(
                path: 'history',
                builder: (context, state) =>
                    _page(const ApprovalHistoryScreen()),
              ),
              GoRoute(
                path: ':requestId',
                builder: (context, state) => _page(ApprovalDetailScreen(
                  requestId: state.pathParameters['requestId']!,
                )),
              ),
            ],
          ),
          GoRoute(
            path: RoutePaths.requests,
            builder: (context, state) => _page(const MyRequestsScreen()),
            routes: [
              GoRoute(
                path: 'new',
                builder: (context, state) => _page(const RequestFormScreen()),
              ),
              GoRoute(
                path: ':requestId',
                builder: (context, state) => _page(RequestDetailScreen(
                  requestId: state.pathParameters['requestId']!,
                )),
              ),
            ],
          ),
          GoRoute(
            path: RoutePaths.inventory,
            builder: (context, state) => _page(const InventoryScreen()),
          ),
          GoRoute(
            path: RoutePaths.schedule,
            builder: (context, state) => _page(const PurchaseSchedulerScreen()),
          ),
          GoRoute(
            path: RoutePaths.scan,
            builder: (context, state) => _page(const SmartScanScreen()),
            routes: [
              GoRoute(
                path: 'preview',
                builder: (context, state) => _page(const ScanPreviewScreen()),
              ),
              GoRoute(
                path: 'processing',
                builder: (context, state) =>
                    _page(const ScanProcessingScreen()),
              ),
              GoRoute(
                path: 'result',
                builder: (context, state) => _page(const AiResultScreen()),
              ),
              GoRoute(
                path: 'request',
                builder: (context, state) =>
                    _page(const ProductRequestFormScreen()),
              ),
              GoRoute(
                path: 'submitted',
                builder: (context, state) => _page(const ScanSuccessScreen()),
              ),
              GoRoute(
                path: 'review',
                builder: (context, state) => _page(const AiResultScreen()),
              ),
            ],
          ),
          GoRoute(
            path: RoutePaths.notifications,
            builder: (context, state) => _page(const NotificationsScreen()),
          ),
          GoRoute(
            path: RoutePaths.permissions,
            builder: (context, state) => _page(const PermissionsScreen()),
          ),
          GoRoute(
            path: RoutePaths.assistant,
            builder: (context, state) => _page(const AiAssistantScreen()),
          ),
          GoRoute(
            path: RoutePaths.language,
            builder: (context, state) => _page(const LanguageSettingsScreen()),
          ),
          GoRoute(
            path: RoutePaths.backup,
            builder: (context, state) => _page(const BackupScreen()),
          ),
          GoRoute(
            path: RoutePaths.licenses,
            builder: (context, state) => _page(const LicensesScreen()),
          ),
          GoRoute(
            path: RoutePaths.salarySettings,
            builder: (context, state) => _page(const SalarySettingsScreen()),
          ),
          GoRoute(
            path: RoutePaths.more,
            builder: (context, state) => _page(const MoreScreen()),
          ),
          GoRoute(
            path: RoutePaths.recurringExpenses,
            builder: (context, state) => _page(const RecurringExpensesScreen()),
            routes: [
              GoRoute(
                path: 'add',
                builder: (context, state) =>
                    _page(const RecurringExpenseFormScreen()),
              ),
              GoRoute(
                path: ':templateId',
                builder: (context, state) => _page(RecurringOccurrencesScreen(
                  templateId: state.pathParameters['templateId']!,
                )),
                routes: [
                  GoRoute(
                    path: 'edit',
                    builder: (context, state) => _page(
                      RecurringExpenseFormScreen(
                        templateId: state.pathParameters['templateId'],
                      ),
                    ),
                  ),
                  GoRoute(
                    path: 'occurrences',
                    builder: (context, state) =>
                        _page(RecurringOccurrencesScreen(
                      templateId: state.pathParameters['templateId']!,
                    )),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

Widget _page(Widget child) => BackNavigation(child: child);
