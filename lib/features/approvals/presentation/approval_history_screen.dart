import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/features/approvals/domain/approval_action.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/approvals/domain/approval_record.dart';
import 'package:day_one_budget/features/approvals/presentation/approvals_controller.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class ApprovalHistoryScreen extends ConsumerStatefulWidget {
  const ApprovalHistoryScreen({super.key});

  static const searchKey = Key('history-search');

  @override
  ConsumerState<ApprovalHistoryScreen> createState() =>
      _ApprovalHistoryScreenState();
}

class _ApprovalHistoryScreenState extends ConsumerState<ApprovalHistoryScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final history = ref.watch(approvalHistoryProvider);
    final requests = ref.watch(approvalsControllerProvider).valueOrNull ?? const [];
    return Scaffold(
      appBar: AppBar(title: Text(strings.approvalHistory)),
      body: history.when(
        loading: () => LoadingView(message: strings.loading),
        error: (error, _) => ErrorState(
          title: strings.errorTitle,
          message: '$error',
          retryLabel: strings.retry,
          onRetry: () => ref.invalidate(approvalHistoryProvider),
        ),
        data: (events) {
          final needle = _query.trim().toLowerCase();
          final visible = events.reversed.where((event) {
            if (needle.isEmpty) return true;
            final request = _request(requests, event.requestId);
            final haystack = [
              event.actorName,
              event.reason,
              request?.productName ?? '',
            ].join(' ').toLowerCase();
            return haystack.contains(needle);
          }).toList();
          return ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              TextField(
                key: ApprovalHistoryScreen.searchKey,
                decoration: InputDecoration(
                  hintText: strings.searchRequests,
                  prefixIcon: const Icon(Icons.search_rounded),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 16),
              if (visible.isEmpty)
                SizedBox(
                  height: 280,
                  child: EmptyState(
                    title: strings.historyEmpty,
                    message: strings.historyEmptyBody,
                  ),
                )
              else
                for (final event in visible) ...[
                  _HistoryCard(
                    event: event,
                    productName: _request(requests, event.requestId)?.productName ??
                        event.requestId,
                    strings: strings,
                    onTap: () => context.push(
                      '${RoutePaths.approvals}/${event.requestId}',
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
            ],
          );
        },
      ),
    );
  }

  PurchaseRequest? _request(List<PurchaseRequest> requests, String id) {
    for (final request in requests) {
      if (request.id == id) return request;
    }
    return null;
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.event,
    required this.productName,
    required this.strings,
    required this.onTap,
  });

  final ApprovalEvent event;
  final String productName;
  final AppStrings strings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = switch (event.action) {
      ApprovalAction.approve => strings.approve,
      ApprovalAction.defer => strings.defer,
      ApprovalAction.reject => strings.reject,
    };
    return AppCard(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(productName, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(
                  '$label · ${event.actorName}',
                  style: const TextStyle(
                    color: AppColors.emeraldDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (event.reason.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(event.reason),
                ],
                const SizedBox(height: 6),
                Text(
                  formatDayMonthYear(event.createdAt),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
