import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/salary_planner/data/actual_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class PurchaseFilter extends Notifier<({
  String? cycleId,
  ExpenseCategory? category,
  ExpensePaymentMethod? method,
  String? memberId,
  String search,
  DateTime? from,
  DateTime? to,
})> {
  @override
  ({
    String? cycleId,
    ExpenseCategory? category,
    ExpensePaymentMethod? method,
    String? memberId,
    String search,
    DateTime? from,
    DateTime? to,
  }) build() => (
        cycleId: null,
        category: null,
        method: null,
        memberId: null,
        search: '',
        from: null,
        to: null,
      );

  void search(String value) => state = (
        cycleId: state.cycleId,
        category: state.category,
        method: state.method,
        memberId: state.memberId,
        search: value,
        from: state.from,
        to: state.to,
      );

  void cycle(String? cycleId) => state = (
        cycleId: cycleId,
        category: state.category,
        method: state.method,
        memberId: state.memberId,
        search: state.search,
        from: state.from,
        to: state.to,
      );

  void category(ExpenseCategory? category) => state = (
        cycleId: state.cycleId,
        category: category,
        method: state.method,
        memberId: state.memberId,
        search: state.search,
        from: state.from,
        to: state.to,
      );

  void method(ExpensePaymentMethod? method) => state = (
        cycleId: state.cycleId,
        category: state.category,
        method: method,
        memberId: state.memberId,
        search: state.search,
        from: state.from,
        to: state.to,
      );

  void member(String? memberId) => state = (
        cycleId: state.cycleId,
        category: state.category,
        method: state.method,
        memberId: memberId,
        search: state.search,
        from: state.from,
        to: state.to,
      );

  void dates(DateTime? from, DateTime? to) => state = (
        cycleId: state.cycleId,
        category: state.category,
        method: state.method,
        memberId: state.memberId,
        search: state.search,
        from: from,
        to: to,
      );
}

final purchaseFilterProvider = NotifierProvider<PurchaseFilter, ({
  String? cycleId,
  ExpenseCategory? category,
  ExpensePaymentMethod? method,
  String? memberId,
  String search,
  DateTime? from,
  DateTime? to,
})>(PurchaseFilter.new);

class PurchaseHistoryController extends AsyncNotifier<PurchaseList> {
  @override
  Future<PurchaseList> build() {
    ref.watch(householdEpochProvider);
    final session = ref.watch(sessionControllerProvider);
    final filter = ref.watch(purchaseFilterProvider);
    if (session == null) return Future.error(StateError('signed out'));
    return ref.read(actualExpenseRepositoryProvider).purchases(
          actor: session,
          cycleId: filter.cycleId,
          category: filter.category,
          paymentMethod: filter.method,
          memberId: filter.memberId,
          search: filter.search,
          from: filter.from,
          to: filter.to,
        );
  }
}

final purchaseHistoryProvider =
    AsyncNotifierProvider<PurchaseHistoryController, PurchaseList>(
  PurchaseHistoryController.new,
);

class PurchaseHistoryScreen extends ConsumerWidget {
  const PurchaseHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final history = ref.watch(purchaseHistoryProvider);
    final filter = ref.watch(purchaseFilterProvider);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(strings.purchaseHistory)),
      body: history.when(
        loading: () => LoadingView(message: strings.loading),
        error: (error, _) => ErrorState(
          title: strings.errorTitle,
          message: error.toString(),
          retryLabel: strings.retry,
          onRetry: () => ref.invalidate(purchaseHistoryProvider),
        ),
        data: (data) => ListView(
          key: const Key('purchase-history-list'),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            const _PurchaseSearch(),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    key: const Key('purchase-cycle-all'),
                    label: Text(strings.allCycles),
                    selected: filter.cycleId == null,
                    onSelected: (_) =>
                        ref.read(purchaseFilterProvider.notifier).cycle(null),
                  ),
                  const SizedBox(width: 8),
                  for (final cycle in data.cycles) ...[
                    ChoiceChip(
                      key: Key('purchase-cycle-${cycle.id}'),
                      label: Text(formatDayMonth(cycle.start)),
                      selected: filter.cycleId == cycle.id,
                      onSelected: (_) => ref
                          .read(purchaseFilterProvider.notifier)
                          .cycle(cycle.id),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<ExpenseCategory?>(
              key: const Key('purchase-category'),
              initialValue: filter.category,
              decoration: InputDecoration(labelText: strings.category),
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(strings.allCategories),
                ),
                for (final category in ExpenseCategory.values)
                  DropdownMenuItem(
                    value: category,
                    child: Text(strings.categoryLabel(category)),
                  ),
              ],
              onChanged: (value) =>
                  ref.read(purchaseFilterProvider.notifier).category(value),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<ExpensePaymentMethod?>(
              key: const Key('purchase-method'),
              initialValue: filter.method,
              decoration: InputDecoration(labelText: strings.paymentMethod),
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(strings.allMethods),
                ),
                for (final method in ExpensePaymentMethod.values)
                  DropdownMenuItem(
                    value: method,
                    child: Text(_methodLabel(strings, method)),
                  ),
              ],
              onChanged: (value) =>
                  ref.read(purchaseFilterProvider.notifier).method(value),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              key: const Key('purchase-member'),
              initialValue: filter.memberId,
              decoration: InputDecoration(labelText: strings.createdBy),
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(strings.allMembers),
                ),
                for (final member in data.members)
                  DropdownMenuItem(
                    value: member.id,
                    child: Text(member.name),
                  ),
              ],
              onChanged: (value) =>
                  ref.read(purchaseFilterProvider.notifier).member(value),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const Key('purchase-from'),
                    onPressed: () => _pickDate(context, ref, start: true),
                    child: Text(filter.from == null
                        ? strings.fromDate
                        : formatDayMonthYear(filter.from!)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    key: const Key('purchase-to'),
                    onPressed: () => _pickDate(context, ref, start: false),
                    child: Text(filter.to == null
                        ? strings.toDate
                        : formatDayMonthYear(filter.to!)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (data.purchases.isEmpty)
              const SizedBox(
                height: 280,
                child: _PurchaseEmpty(),
              )
            else
              for (final purchase in data.purchases) ...[
                _PurchaseCard(purchase: purchase),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate(
    BuildContext context,
    WidgetRef ref, {
    required bool start,
  }) async {
    final filter = ref.read(purchaseFilterProvider);
    final today = dateOnly(ref.read(mockStoreProvider).today());
    final initial = start ? filter.from ?? today : filter.to ?? today;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(initial.year - 5),
      lastDate: DateTime(initial.year + 2),
    );
    if (picked == null) return;
    final day = dateOnly(picked);
    ref.read(purchaseFilterProvider.notifier).dates(
          start ? day : filter.from,
          start ? filter.to : day,
        );
  }
}

class _PurchaseSearch extends ConsumerStatefulWidget {
  const _PurchaseSearch();

  @override
  ConsumerState<_PurchaseSearch> createState() => _PurchaseSearchState();
}

class _PurchaseSearchState extends ConsumerState<_PurchaseSearch> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    return AppTextField(
      key: const Key('purchase-search'),
      controller: _search,
      label: strings.searchPurchases,
      onChanged: (value) =>
          ref.read(purchaseFilterProvider.notifier).search(value),
    );
  }
}

class _PurchaseEmpty extends ConsumerWidget {
  const _PurchaseEmpty();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    return EmptyState(
      key: const Key('purchase-empty'),
      title: strings.purchaseHistory,
      message: strings.noPurchases,
      icon: Icons.shopping_bag_outlined,
    );
  }
}

class _PurchaseCard extends ConsumerWidget {
  const _PurchaseCard({required this.purchase});

  final PurchaseView purchase;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final expense = purchase.expense;
    final settlement = purchase.settlement;
    return AppCard(
      key: Key('purchase-${expense.id}'),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => context.push('${RoutePaths.purchaseHistory}/${expense.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(expense.title,
                        style: Theme.of(context).textTheme.titleMedium),
                  ),
                  Text(
                    formatPkr(expense.amount),
                    key: Key('purchase-amount-${expense.id}'),
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${strings.categoryLabel(expense.category)} · ${formatDayMonthYear(expense.expenseDate)} · ${_methodLabel(strings, expense.paymentMethod)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              Text(
                '${strings.createdBy}: ${purchase.memberName}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (purchase.allocationLabel != null)
                Text('${strings.linkAllocation}: ${purchase.allocationLabel}'),
              if (purchase.installmentLabel != null)
                Text('${strings.linkInstallment}: ${purchase.installmentLabel}'),
              if (purchase.requestLabel != null)
                Text('${strings.linkedRequest}: ${purchase.requestLabel}'),
              if (settlement.reserved != null)
                Text(
                  '${strings.reservedAmount(formatPkr(settlement.reserved!))} · ${settlement.released > 0 ? strings.releasedAmount(formatPkr(settlement.released)) : strings.excessAmount(formatPkr(settlement.excess))}',
                  key: Key('purchase-adjustment-${expense.id}'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String _methodLabel(AppStrings strings, ExpensePaymentMethod method) {
  return switch (method) {
    ExpensePaymentMethod.cash => strings.cashPayment,
    ExpensePaymentMethod.bank => strings.bankTransfer,
    ExpensePaymentMethod.card => strings.cardPayment,
    ExpensePaymentMethod.other => strings.otherMethod,
  };
}
