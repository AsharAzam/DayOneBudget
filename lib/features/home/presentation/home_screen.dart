import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/price_display.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/home/presentation/home_controller.dart';
import 'package:day_one_budget/features/home/presentation/household_dashboard.dart';
import 'package:day_one_budget/features/household_requests/presentation/request_card.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_confirmation_card.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_settings_screen.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_confirmation_sheet.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final session = ref.watch(sessionControllerProvider);
    final snapshot = ref.watch(homeControllerProvider);
    final salaryConfigured = ref.watch(salaryConfiguredProvider);
    final unread = snapshot.asData?.value.unreadNotifications ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.appName),
        actions: [
          IconButton(
            tooltip: strings.notifications,
            onPressed: () => context.push(RoutePaths.notifications),
            icon: Badge(
              isLabelVisible: unread > 0,
              backgroundColor: AppColors.emerald,
              label: Text('$unread'),
              child: const Icon(Icons.notifications_none_rounded),
            ),
          ),
        ],
      ),
      body: snapshot.when(
        loading: () => LoadingView(message: strings.loading),
        error: (error, _) => ErrorState(
          title: strings.errorTitle,
          message: error.toString(),
          retryLabel: strings.retry,
          onRetry: () => ref.invalidate(homeControllerProvider),
        ),
        data: (data) {
          final salary = data.salary;
          final requests = data.requests.take(3).toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            children: [
              Text(
                strings.greeting(DateTime.now().hour),
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: AppColors.muted),
              ),
              const SizedBox(height: 4),
              Text(
                session?.member.name ?? strings.householdLabel,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              if (session != null) ...[
                const SizedBox(height: 4),
                Text(
                  strings.roleLabel(session.role),
                  style: const TextStyle(
                      color: AppColors.emeraldDark,
                      fontWeight: FontWeight.w600),
                ),
              ],
              const SizedBox(height: 18),
              if (session?.permissions.canViewSalaryPlan == true &&
                  !salaryConfigured)
                _SalaryEmpty(
                  message: strings.salaryNotConfigured,
                  action: strings.setUpSalary,
                  onTap: session != null &&
                          PermissionPolicy.canConfirmSalary(session)
                      ? () => context.push(RoutePaths.salarySettings)
                      : null,
                )
              else if (salary != null)
                SalaryConfirmationCard(
                  summary: salary,
                  strings: strings,
                  canConfirm: session != null &&
                      PermissionPolicy.canConfirmSalary(session),
                  onConfirm: () => showSalaryConfirmationSheet(context),
                  onHistory: () => context.push(RoutePaths.salaryHistory),
                )
              else
                InfoBanner(message: strings.memberHomeNote),
              HouseholdDashboardSections(data: data),
              if (salary != null &&
                  session?.permissions.canApproveRequests == true) ...[
                const SizedBox(height: 18),
                _Metric(
                  label: strings.pendingApprovals,
                  value: '${data.openDecisions}',
                  onTap: () => context.go(RoutePaths.approvals),
                ),
              ],
              const SizedBox(height: 8),
              SectionLabel(strings.recentRequests),
              if (requests.isEmpty)
                Text(strings.emptyRequestsBody,
                    style: Theme.of(context).textTheme.bodySmall)
              else
                for (final request in requests) ...[
                  RequestCard(request: request, strings: strings),
                  const SizedBox(height: 10),
                ],
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => context.go(RoutePaths.requests),
                  child: Text(strings.viewAll),
                ),
              ),
              if (data.upcoming.isNotEmpty) ...[
                SectionLabel(strings.upcomingPlans),
                for (final item in data.upcoming) ...[
                  AppCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.name,
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 4),
                              Text(
                                formatDayMonth(item.plannedDate),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        PriceDisplay(
                            amount: item.estimatedAmount,
                            emphasis: PriceEmphasis.subtle),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}

class _SalaryEmpty extends StatelessWidget {
  const _SalaryEmpty({
    required this.message,
    required this.action,
    required this.onTap,
  });

  final String message;
  final String action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: const Key('salary-not-configured'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message, style: Theme.of(context).textTheme.titleMedium),
          if (onTap != null) ...[
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('setup-salary-action'),
              onPressed: onTap,
              child: Text(action),
            ),
          ],
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(
      {required this.label, required this.value, required this.onTap});

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: InkWell(
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
                child: Text(label,
                    style: Theme.of(context).textTheme.titleMedium)),
            Text(value,
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(color: AppColors.emeraldDark)),
          ],
        ),
      ),
    );
  }
}
