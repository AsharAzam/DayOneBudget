import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/approvals/presentation/approvals_controller.dart';
import 'package:day_one_budget/features/household_requests/domain/request_query.dart';
import 'package:day_one_budget/features/household_requests/presentation/request_browser.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class HouseholdRequestsInboxScreen extends ConsumerStatefulWidget {
  const HouseholdRequestsInboxScreen({super.key});

  static const searchKey = Key('inbox-search');

  @override
  ConsumerState<HouseholdRequestsInboxScreen> createState() =>
      _HouseholdRequestsInboxScreenState();
}

class _HouseholdRequestsInboxScreenState
    extends ConsumerState<HouseholdRequestsInboxScreen> {
  String _query = '';
  RequestListFilter _filter = RequestListFilter.pending;

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final approvals = ref.watch(approvalsControllerProvider);
    final pending = ref.watch(pendingApprovalCountProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.inboxTitle),
        actions: [
          IconButton(
            tooltip: strings.viewHistory,
            onPressed: () => context.push(RoutePaths.approvalHistory),
            icon: const Icon(Icons.history_rounded),
          ),
        ],
      ),
      body: approvals.when(
        loading: () => LoadingView(message: strings.loading),
        error: (error, _) => ErrorState(
          title: strings.errorTitle,
          message: '$error',
          retryLabel: strings.retry,
          onRetry: () => ref.invalidate(approvalsControllerProvider),
        ),
        data: (items) {
          final visible = queryRequests(items, query: _query, filter: _filter);
          return RequestBrowser(
            strings: strings,
            requests: visible,
            query: _query,
            onQuery: (value) => setState(() => _query = value),
            filter: _filter,
            onFilter: (value) => setState(() => _filter = value),
            onOpen: (request) =>
                context.push('${RoutePaths.approvals}/${request.id}'),
            searchKey: HouseholdRequestsInboxScreen.searchKey,
            emptyTitle: _query.trim().isEmpty && _filter == RequestListFilter.pending
                ? strings.emptyApprovals
                : strings.noMatchingRequests,
            emptyBody: _query.trim().isEmpty && _filter == RequestListFilter.pending
                ? strings.emptyApprovalsBody
                : strings.noMatchingRequestsBody,
            header: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InfoBanner(message: strings.noAutomaticPayments),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Text(
                    strings.pendingCount(pending),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                        ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
