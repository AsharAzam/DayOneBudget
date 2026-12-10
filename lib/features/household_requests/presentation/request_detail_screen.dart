import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/approvals/presentation/approvals_controller.dart';
import 'package:day_one_budget/features/household_requests/presentation/request_facts.dart';
import 'package:day_one_budget/features/household_requests/presentation/request_status_timeline.dart';
import 'package:day_one_budget/features/household_requests/presentation/requests_controller.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class RequestDetailScreen extends ConsumerWidget {
  const RequestDetailScreen({required this.requestId, super.key});

  final String requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final requests = ref.watch(requestsControllerProvider);
    final history = ref.watch(approvalHistoryProvider);
    return Scaffold(
      appBar: AppBar(title: Text(strings.requests)),
      body: requests.when(
        loading: () => LoadingView(message: strings.loading),
        error: (error, _) => ErrorState(
          title: strings.errorTitle,
          message: '$error',
          retryLabel: strings.retry,
          onRetry: () => ref.invalidate(requestsControllerProvider),
        ),
        data: (items) {
          final matches = items.where((request) => request.id == requestId);
          if (matches.isEmpty) {
            return EmptyState(
              title: strings.emptyRequests,
              message: strings.emptyRequestsBody,
              actionLabel: strings.myRequests,
              onAction: () => context.go(RoutePaths.requests),
            );
          }
          final request = matches.first;
          final events = history.valueOrNull
                  ?.where((event) => event.requestId == request.id)
                  .toList() ??
              const [];
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              RequestFacts(request: request, strings: strings),
              const SizedBox(height: 20),
              RequestStatusTimeline(
                request: request,
                events: events,
                strings: strings,
              ),
            ],
          );
        },
      ),
    );
  }
}
