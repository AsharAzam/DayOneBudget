import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class RecurringOccurrencesScreen extends ConsumerStatefulWidget {
  const RecurringOccurrencesScreen({required this.templateId, super.key});

  final String templateId;

  @override
  ConsumerState<RecurringOccurrencesScreen> createState() =>
      _RecurringOccurrencesScreenState();
}

enum _OccurrenceFilter { all, upcoming, paid, overdue, cancelled }

class _RecurringOccurrencesScreenState
    extends ConsumerState<RecurringOccurrencesScreen> {
  List<RecurringOccurrence> _items = const [];
  RecurringExpenseTemplate? _template;
  DateTime? _month;
  var _loading = true;
  String? _error;
  _OccurrenceFilter _filter = _OccurrenceFilter.all;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    final session = ref.read(sessionControllerProvider);
    if (session == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final today = dateOnly(ref.read(mockStoreProvider).today());
    final month = _month ?? DateTime(today.year, today.month);
    try {
      final repo = ref.read(recurringExpenseRepositoryProvider);
      final template = await repo.get(
        actor: session,
        templateId: widget.templateId,
      );
      final items = await repo.occurrencesForMonth(
        actor: session,
        templateId: widget.templateId,
        month: month,
      );
      if (!mounted) return;
      setState(() {
        _month = month;
        _template = template;
        _items = items;
        _loading = false;
        _error = null;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _month = month;
        _loading = false;
        _error = error.message;
      });
    }
  }

  void _showMonth(DateTime month) {
    setState(() {
      _month = DateTime(month.year, month.month);
      _loading = true;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionControllerProvider);
    final canEdit = session?.permissions.canManageExpenses ?? false;
    final template = _template;
    final today = dateOnly(ref.watch(mockStoreProvider).today());
    final month = _month ?? DateTime(today.year, today.month);
    final visible = [
      for (final item in _items)
        if (_matches(item, today)) item,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(template?.name ?? 'Occurrences')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              children: [
                if (_error != null)
                  Text(_error!,
                      key: const Key('occurrence-error'),
                      style: const TextStyle(color: AppColors.danger)),
                if (template != null) ...[
                  Text(recurrenceFrequencyLabel(template.frequency)),
                  const SizedBox(height: 4),
                  Text(formatPkr(template.defaultAmount),
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                ],
                if (_items.any((item) => item.needsReview))
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Some historical dates in this month are not on record.',
                      key: Key('occurrence-needs-review'),
                    ),
                  ),
                Row(
                  children: [
                    IconButton(
                      key: const Key('occurrence-prev-month'),
                      tooltip: 'Previous month',
                      onPressed: _loading
                          ? null
                          : () => _showMonth(
                                DateTime(month.year, month.month - 1),
                              ),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: Text(
                        _monthLabel(month),
                        key: const Key('occurrence-month'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      key: const Key('occurrence-next-month'),
                      tooltip: 'Next month',
                      onPressed: _loading
                          ? null
                          : () => _showMonth(
                                DateTime(month.year, month.month + 1),
                              ),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                Align(
                  alignment: Alignment.center,
                  child: TextButton(
                    key: const Key('occurrence-current-month'),
                    onPressed: _loading
                        ? null
                        : () => _showMonth(DateTime(today.year, today.month)),
                    child: const Text('Current month'),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final filter in _OccurrenceFilter.values)
                      ChoiceChip(
                        key: Key('occurrence-filter-${filter.name}'),
                        label: Text(switch (filter) {
                          _OccurrenceFilter.all => 'All',
                          _OccurrenceFilter.upcoming => 'Upcoming',
                          _OccurrenceFilter.paid => 'Paid',
                          _OccurrenceFilter.overdue => 'Overdue',
                          _OccurrenceFilter.cancelled => 'Cancelled',
                        }),
                        selected: _filter == filter,
                        onSelected: (_) => setState(() => _filter = filter),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                if (visible.isEmpty)
                  const Text(
                    'No occurrences in this view.',
                    key: Key('occurrences-empty'),
                  )
                else
                  for (final item in visible)
                    _OccurrenceTile(
                      item: item,
                      today: today,
                      canEdit: canEdit,
                      expense: _expense(item.paidExpenseId),
                      onRecord: () {
                        context
                            .push(
                              '${RoutePaths.expenseNew}?occurrence=${item.id}',
                            )
                            .then((_) => _load());
                      },
                    ),
              ],
            ),
    );
  }

  bool _matches(RecurringOccurrence item, DateTime today) {
    final upcoming = item.countsAsCommitment && !item.dueDate.isBefore(today);
    final overdue = item.countsAsCommitment && item.dueDate.isBefore(today);
    return switch (_filter) {
      _OccurrenceFilter.all => true,
      _OccurrenceFilter.upcoming => upcoming,
      _OccurrenceFilter.paid => item.isPaid,
      _OccurrenceFilter.overdue => overdue,
      _OccurrenceFilter.cancelled => item.isCancelled,
    };
  }

  ActualExpense? _expense(String? id) {
    if (id == null) return null;
    for (final expense in ref.read(mockStoreProvider).activeLedger.actualExpenses) {
      if (expense.id == id) return expense;
    }
    return null;
  }
}

String _unknownCoverage(RecurringOccurrence item) {
  final start = item.reviewFrom;
  final end = item.reviewUntil;
  if (start == null || end == null) return 'Amount not on record';
  final last = end.subtract(const Duration(days: 1));
  return 'Amount not on record · ${formatDayMonthYear(start)} – ${formatDayMonthYear(last)}';
}

class _OccurrenceTile extends StatelessWidget {
  const _OccurrenceTile({
    required this.item,
    required this.today,
    required this.canEdit,
    required this.expense,
    required this.onRecord,
  });

  final RecurringOccurrence item;
  final DateTime today;
  final bool canEdit;
  final ActualExpense? expense;
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context) {
    final status = item.needsReview
        ? 'Unknown history'
        : item.isCancelled
            ? 'Cancelled'
            : item.isPaid
                ? 'Recorded payment'
                : item.dueDate.isBefore(today)
                    ? 'Recorded unpaid'
                    : 'Unpaid';
    final amount = item.needsReview ? _unknownCoverage(item) : formatPkr(item.amount);
    return AppCard(
      key: Key('occurrence-${item.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(formatDayMonthYear(item.dueDate),
              style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Text('${item.name} · $amount · $status'),
          if (item.isPaid) ...[
            const SizedBox(height: 4),
            Text(
              expense == null
                  ? 'Actual expense ${item.paidExpenseId}'
                  : 'Actual expense: ${expense!.title}',
              key: Key('occurrence-expense-${item.id}'),
            ),
          ] else if (canEdit && item.countsAsCommitment) ...[
            const SizedBox(height: 8),
            TextButton(
              key: Key('occurrence-record-${item.id}'),
              onPressed: onRecord,
              child: const Text('Record expense'),
            ),
          ],
        ],
      ),
    );
  }
}

String _monthLabel(DateTime month) {
  const names = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${names[month.month - 1]} ${month.year}';
}
