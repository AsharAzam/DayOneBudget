import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/salary_planner/data/actual_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class ExpenseFilter extends Notifier<({String? cycleId, ExpenseCategory? category})> {
  @override
  ({String? cycleId, ExpenseCategory? category}) build() =>
      (cycleId: null, category: null);

  void selectCycle(String cycleId) =>
      state = (cycleId: cycleId, category: state.category);

  void selectCategory(ExpenseCategory? category) =>
      state = (cycleId: state.cycleId, category: category);
}

final expenseFilterProvider =
    NotifierProvider<ExpenseFilter, ({String? cycleId, ExpenseCategory? category})>(
  ExpenseFilter.new,
);

class ExpenseHistoryController extends AsyncNotifier<ExpenseHistory> {
  @override
  Future<ExpenseHistory> build() {
    ref.watch(householdEpochProvider);
    final session = ref.watch(sessionControllerProvider);
    final filter = ref.watch(expenseFilterProvider);
    if (session == null) {
      return Future.error(StateError('signed out'));
    }
    return ref.read(actualExpenseRepositoryProvider).history(
          actor: session,
          cycleId: filter.cycleId,
          category: filter.category,
        );
  }
}

final expenseHistoryProvider =
    AsyncNotifierProvider<ExpenseHistoryController, ExpenseHistory>(
  ExpenseHistoryController.new,
);

class ExpenseHistoryScreen extends ConsumerWidget {
  const ExpenseHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final session = ref.watch(sessionControllerProvider);
    final history = ref.watch(expenseHistoryProvider);
    final canEdit = session?.permissions.canManageExpenses ?? false;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(strings.expenseHistory)),
      floatingActionButton: canEdit
          ? FloatingActionButton.extended(
              key: const Key('expense-history-add'),
              backgroundColor: AppColors.emerald,
              foregroundColor: Colors.white,
              onPressed: () => context.push(RoutePaths.expenseNew),
              icon: const Icon(Icons.add),
              label: Text(strings.addActualExpense),
            )
          : null,
      body: history.when(
        loading: () => LoadingView(message: strings.loading),
        error: (error, _) => ErrorState(
          title: strings.errorTitle,
          message: error.toString(),
          retryLabel: strings.retry,
          onRetry: () => ref.invalidate(expenseHistoryProvider),
        ),
        data: (data) => _HistoryBody(data: data, canEdit: canEdit),
      ),
    );
  }
}

class _HistoryBody extends ConsumerWidget {
  const _HistoryBody({required this.data, required this.canEdit});

  final ExpenseHistory data;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final categories = ExpenseCategory.values
        .where((category) => (data.byCategory[category] ?? 0) > 0)
        .toList();
    return ListView(
      key: const Key('expense-history-list'),
      padding: EdgeInsets.fromLTRB(20, 12, 20, canEdit ? 96 : 28),
      children: [
        Container(
          key: const Key('expense-history-total'),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.navy,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.actualSpent,
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 6),
              Text(
                formatPkr(data.total),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                strings.expenseCountLabel(data.count),
                style: const TextStyle(color: Colors.white70),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final cycle in data.timeline) ...[
                ChoiceChip(
                  key: Key('expense-cycle-${cycle.id}'),
                  label: Text(formatDayMonth(cycle.start)),
                  selected: cycle.id == data.cycle.id,
                  onSelected: (_) => ref
                      .read(expenseFilterProvider.notifier)
                      .selectCycle(cycle.id),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(strings.categorySpending,
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (categories.isEmpty)
          Text(strings.noExpenses, style: Theme.of(context).textTheme.bodySmall)
        else
          for (final category in categories) ...[
            AppCard(
              key: Key('category-total-${category.name}'),
              child: Row(
                children: [
                  Expanded(child: Text(strings.categoryLabel(category))),
                  Text(formatPkr(data.byCategory[category] ?? 0)),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilterChip(
                label: Text(strings.allCategories),
                selected: ref.watch(expenseFilterProvider).category == null,
                onSelected: (_) => ref
                    .read(expenseFilterProvider.notifier)
                    .selectCategory(null),
              ),
              const SizedBox(width: 8),
              for (final category in ExpenseCategory.values) ...[
                FilterChip(
                  key: Key('expense-filter-${category.name}'),
                  label: Text(strings.categoryLabel(category)),
                  selected:
                      ref.watch(expenseFilterProvider).category == category,
                  onSelected: (_) => ref
                      .read(expenseFilterProvider.notifier)
                      .selectCategory(category),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (data.expenses.isEmpty)
          SizedBox(
            height: 280,
            child: EmptyState(
              title: strings.expenseHistory,
              message: strings.noExpenses,
              icon: Icons.receipt_long_outlined,
              actionLabel: canEdit ? strings.addActualExpense : null,
              onAction:
                  canEdit ? () => context.push(RoutePaths.expenseNew) : null,
            ),
          )
        else
          for (final expense in data.expenses) ...[
            _ExpenseRow(
              expense: expense,
              settlement: data.settlements[expense.id],
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _ExpenseRow extends ConsumerWidget {
  const _ExpenseRow({required this.expense, this.settlement});

  final ActualExpense expense;
  final ExpenseSettlement? settlement;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    return AppCard(
      key: Key('expense-${expense.id}'),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
        onTap: () => context.push('${RoutePaths.expenseHistory}/${expense.id}'),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(expense.title,
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    '${strings.categoryLabel(expense.category)} · ${formatDayMonthYear(expense.expenseDate)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    _methodLabel(strings, expense.paymentMethod),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (expense.linkedRecurringExpenseId != null)
                    Text(strings.linkedRecurringExpense,
                        style: Theme.of(context).textTheme.bodySmall)
                  else if (settlement?.reserved != null) ...[
                    Text(
                      expense.linkedScheduledPurchaseId != null
                          ? strings.linkInstallment
                          : strings.linkAllocation,
                      key: Key('expense-link-${expense.id}'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    Text(
                      '${formatPkr(expense.amount)} · ${strings.reservedAmount(formatPkr(settlement!.reserved!))}',
                      key: Key('expense-reconcile-${expense.id}'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (settlement!.released > 0)
                      Text(strings.releasedAmount(formatPkr(settlement!.released)),
                          style: const TextStyle(color: AppColors.emeraldDark)),
                    if (settlement!.excess > 0)
                      Text(strings.excessAmount(formatPkr(settlement!.excess)),
                          style: const TextStyle(color: AppColors.danger)),
                  ],
                ],
              ),
            ),
            Text(
              formatPkr(expense.amount),
              style: const TextStyle(
                color: AppColors.navy,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  String _methodLabel(AppStrings strings, ExpensePaymentMethod method) {
    return switch (method) {
      ExpensePaymentMethod.cash => strings.cashPayment,
      ExpensePaymentMethod.bank => strings.bankTransfer,
      ExpensePaymentMethod.card => strings.cardPayment,
      ExpensePaymentMethod.other => strings.otherMethod,
    };
  }
}
