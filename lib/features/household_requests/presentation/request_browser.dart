import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/household_requests/domain/request_query.dart';
import 'package:day_one_budget/features/household_requests/presentation/request_card.dart';
import 'package:material_ui/material_ui.dart';

class RequestBrowser extends StatelessWidget {
  const RequestBrowser({
    required this.strings,
    required this.requests,
    required this.query,
    required this.onQuery,
    required this.filter,
    required this.onFilter,
    required this.onOpen,
    required this.emptyTitle,
    required this.emptyBody,
    this.header,
    this.searchKey,
    this.bottomPadding = 28,
    super.key,
  });

  final AppStrings strings;
  final List<PurchaseRequest> requests;
  final String query;
  final ValueChanged<String> onQuery;
  final RequestListFilter filter;
  final ValueChanged<RequestListFilter> onFilter;
  final ValueChanged<PurchaseRequest> onOpen;
  final String emptyTitle;
  final String emptyBody;
  final Widget? header;
  final Key? searchKey;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(20, 8, 20, bottomPadding),
      children: [
        if (header != null) ...[
          header!,
          const SizedBox(height: 12),
        ],
        TextField(
          key: searchKey,
          decoration: InputDecoration(
            hintText: strings.searchRequests,
            prefixIcon: const Icon(Icons.search_rounded),
          ),
          textInputAction: TextInputAction.search,
          onChanged: onQuery,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in RequestListFilter.values)
              ChoiceChip(
                label: Text(_label(strings, item)),
                selected: filter == item,
                selectedColor: AppColors.emeraldTint,
                onSelected: (_) => onFilter(item),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (requests.isEmpty)
          SizedBox(
            height: 280,
            child: EmptyState(title: emptyTitle, message: emptyBody),
          )
        else
          for (final request in requests) ...[
            RequestCard(
              request: request,
              strings: strings,
              onTap: () => onOpen(request),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  String _label(AppStrings strings, RequestListFilter filter) {
    return switch (filter) {
      RequestListFilter.all => strings.filterAll,
      RequestListFilter.pending => strings.statusLabel(RequestStatus.pending),
      RequestListFilter.deferred => strings.statusLabel(RequestStatus.deferred),
      RequestListFilter.approved => strings.statusLabel(RequestStatus.approved),
      RequestListFilter.rejected => strings.statusLabel(RequestStatus.rejected),
    };
  }
}
