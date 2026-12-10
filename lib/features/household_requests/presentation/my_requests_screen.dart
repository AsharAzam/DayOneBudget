import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/household_requests/domain/request_query.dart';
import 'package:day_one_budget/features/household_requests/presentation/request_browser.dart';
import 'package:day_one_budget/features/household_requests/presentation/requests_controller.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class MyRequestsScreen extends ConsumerStatefulWidget {
  const MyRequestsScreen({super.key});

  static const searchKey = Key('my-requests-search');

  @override
  ConsumerState<MyRequestsScreen> createState() => _MyRequestsScreenState();
}

class _MyRequestsScreenState extends ConsumerState<MyRequestsScreen> {
  String _query = '';
  RequestListFilter _filter = RequestListFilter.all;

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final session = ref.watch(sessionControllerProvider);
    final canSubmit = session?.permissions.canSubmitRequests ?? false;
    final requests = ref.watch(requestsControllerProvider);
    return Scaffold(
      appBar: AppBar(title: Text(strings.myRequests)),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: canSubmit
          ? FloatingActionButton.extended(
              onPressed: () => context.push(RoutePaths.requestNew),
              backgroundColor: AppColors.emerald,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: Text(strings.newRequest),
            )
          : null,
      body: requests.when(
        loading: () => LoadingView(message: strings.loading),
        error: (error, _) => ErrorState(
          title: strings.errorTitle,
          message: '$error',
          retryLabel: strings.retry,
          onRetry: () => ref.invalidate(requestsControllerProvider),
        ),
        data: (items) {
          final mine = queryRequests(
            items,
            query: _query,
            filter: _filter,
            requesterId: session?.member.id,
          );
          final untouched = items
              .where((request) => request.requesterId == session?.member.id)
              .isEmpty;
          return RequestBrowser(
            strings: strings,
            requests: mine,
            query: _query,
            onQuery: (value) => setState(() => _query = value),
            filter: _filter,
            onFilter: (value) => setState(() => _filter = value),
            onOpen: (request) =>
                context.push('${RoutePaths.requests}/${request.id}'),
            searchKey: MyRequestsScreen.searchKey,
            bottomPadding: canSubmit ? 96 : 28,
            emptyTitle:
                untouched ? strings.emptyRequests : strings.noMatchingRequests,
            emptyBody: untouched
                ? strings.emptyRequestsBody
                : strings.noMatchingRequestsBody,
          );
        },
      ),
    );
  }
}
