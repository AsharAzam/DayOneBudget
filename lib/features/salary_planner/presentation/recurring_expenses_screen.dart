import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class RecurringExpensesScreen extends ConsumerStatefulWidget {
  const RecurringExpensesScreen({super.key});

  @override
  ConsumerState<RecurringExpensesScreen> createState() =>
      _RecurringExpensesScreenState();
}

class _RecurringExpensesScreenState
    extends ConsumerState<RecurringExpensesScreen> {
  List<RecurringExpenseTemplate> _templates = const [];
  var _upcoming = 0;
  var _loading = true;
  String? _error;
  _TemplateFilter _filter = _TemplateFilter.all;
  ExpenseCategory? _category;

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
    try {
      final repo = ref.read(recurringExpenseRepositoryProvider);
      final templates = await repo.list(actor: session);
      await repo.upcoming(actor: session, limit: 3, generate: true);
      if (!mounted) return;
      setState(() {
        _templates = templates;
        _upcoming = repo.upcomingCount(session);
        _loading = false;
        _error = null;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  List<RecurringExpenseTemplate> get _visible {
    return [
      for (final template in _templates)
        if (_matches(template)) template,
    ];
  }

  bool _matches(RecurringExpenseTemplate template) {
    final status = switch (_filter) {
      _TemplateFilter.all => true,
      _TemplateFilter.active => template.active,
      _TemplateFilter.paused => template.isPaused,
    };
    final category = _category == null || template.category == _category;
    return status && category;
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final session = ref.watch(sessionControllerProvider);
    final canEdit = session?.permissions.canManageExpenses ?? false;
    final currency =
        ref.watch(mockStoreProvider).activeProfile.currencyCode;
    final repo = ref.watch(recurringExpenseRepositoryProvider);
    final active = _templates.where((item) => item.active).length;
    final paused = _templates.where((item) => item.isPaused).length;
    final monthly = estimatedMonthlyTotal(_templates);
    final visible = _visible;
    return Scaffold(
      appBar: AppBar(title: Text(strings.recurringExpenses)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              children: [
                Text(strings.recurringExpensesSubtitle,
                    style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: 16),
                if (canEdit)
                  PrimaryButton(
                    key: const Key('recurring-add'),
                    label: strings.addRecurringExpense,
                    icon: Icons.add,
                    onPressed: () {
                      context
                          .push('${RoutePaths.recurringExpenses}/add')
                          .then((_) => _load());
                    },
                  ),
                const SizedBox(height: 16),
                _SummaryGrid(
                  active: active,
                  monthly: monthly,
                  upcoming: _upcoming,
                  paused: paused,
                  currency: currency,
                  estimatedLabel: strings.estimatedMonthly,
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final filter in _TemplateFilter.values)
                      ChoiceChip(
                        key: Key('recurring-filter-${filter.name}'),
                        label: Text(switch (filter) {
                          _TemplateFilter.all => 'All',
                          _TemplateFilter.active => 'Active',
                          _TemplateFilter.paused => 'Paused',
                        }),
                        selected: _filter == filter,
                        onSelected: (_) => setState(() => _filter = filter),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<ExpenseCategory?>(
                  key: ValueKey('recurring-category-$_category'),
                  initialValue: _category,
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
                  onChanged: (value) => setState(() => _category = value),
                ),
                const SizedBox(height: 16),
                if (_error != null)
                  Text(_error!,
                      key: const Key('recurring-error'),
                      style: const TextStyle(color: AppColors.danger)),
                if (_templates.isEmpty)
                  _EmptyState(
                    title: strings.recurringEmpty,
                    subtitle: strings.recurringEmptySubtitle,
                  )
                else if (visible.isEmpty)
                  const _EmptyState(
                    title: 'No recurring expenses match these filters.',
                    subtitle: 'Try another status or category.',
                  )
                else
                  for (final template in visible) ...[
                    _TemplateCard(
                      template: template,
                      currency: currency,
                      categoryLabel: strings.categoryLabel(template.category),
                      nextDue: repo.nextDue(template),
                      canEdit: canEdit,
                      onSelected: (action) => _act(action, template),
                    ),
                    const SizedBox(height: 10),
                  ],
              ],
            ),
    );
  }

  Future<void> _act(String action, RecurringExpenseTemplate template) async {
    final session = ref.read(sessionControllerProvider);
    if (session == null) return;
    final repo = ref.read(recurringExpenseRepositoryProvider);
    if (action == 'edit') {
      await context.push(
        '${RoutePaths.recurringExpenses}/${template.id}/edit',
      );
      await _load();
      return;
    }
    if (action == 'occurrences') {
      await context.push(
        '${RoutePaths.recurringExpenses}/${template.id}/occurrences',
      );
      await _load();
      return;
    }
    if (action == 'delete') {
      final confirmed = await ConfirmationDialog.show(
        context,
        title: 'Delete recurring expense',
        message:
            'This stops future bills for ${template.name}. Paid records and earlier occurrences stay in the household books.',
        confirmLabel: 'Delete',
        cancelLabel: 'Cancel',
        destructive: true,
      );
      if (!confirmed || !mounted) return;
    }
    var cancelFutureUnpaid = false;
    var restoreCancelled = false;
    if (action == 'pause') {
      final choice = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Pause recurring expense'),
          content: const Text(
            'Some future payments have already been scheduled. What would you like to do?',
          ),
          actions: [
            TextButton(
              key: const Key('pause-keep-scheduled'),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep existing scheduled payments'),
            ),
            TextButton(
              key: const Key('pause-cancel-future'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Cancel future unpaid scheduled payments'),
            ),
          ],
        ),
      );
      if (choice == null || !mounted) return;
      cancelFutureUnpaid = choice;
    }
    if (action == 'resume') {
      final today = dateOnly(ref.read(mockStoreProvider).today());
      final rows = await repo.occurrences(
        actor: session,
        templateId: template.id,
        from: today,
        to: DateTime(today.year, today.month + 6, today.day),
      );
      if (rows.any((item) => item.isCancelled) && mounted) {
        final choice = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Resume recurring expense'),
            content: const Text(
              'Some future payments were previously cancelled. Would you like to restore them?',
            ),
            actions: [
              TextButton(
                key: const Key('resume-keep-cancelled'),
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Resume without restoring cancelled payments'),
              ),
              TextButton(
                key: const Key('resume-restore-cancelled'),
                onPressed: () => Navigator.pop(context, true),
                child: const Text(
                  'Resume and restore eligible cancelled future payments',
                ),
              ),
            ],
          ),
        );
        if (choice == null || !mounted) return;
        restoreCancelled = choice;
      }
    }
    try {
      switch (action) {
        case 'pause':
          await repo.pause(
            actor: session,
            templateId: template.id,
            cancelFutureUnpaid: cancelFutureUnpaid,
          );
        case 'resume':
          await repo.resume(
            actor: session,
            templateId: template.id,
            restoreCancelled: restoreCancelled,
          );
        case 'delete':
          await repo.delete(actor: session, templateId: template.id);
      }
      if (!mounted) return;
      ref.read(householdEpochProvider.notifier).bump();
      final message = switch (action) {
        'pause' => cancelFutureUnpaid
            ? 'Future unpaid payments cancelled.'
            : 'Scheduled payments kept.',
        'resume' => restoreCancelled
            ? 'Cancelled future payments restored.'
            : 'Recurring expense resumed.',
        _ => 'Recurring expense deleted.',
      };
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
      await _load();
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    }
  }
}

enum _TemplateFilter { all, active, paused }

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({
    required this.active,
    required this.monthly,
    required this.upcoming,
    required this.paused,
    required this.currency,
    required this.estimatedLabel,
  });

  final int active;
  final double monthly;
  final int upcoming;
  final int paused;
  final String currency;
  final String estimatedLabel;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 640;
        final width = wide
            ? (constraints.maxWidth - 12) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _SummaryCard(
              width: width,
              label: 'Active recurring expenses',
              value: '$active',
              cardKey: const Key('recurring-active-count'),
            ),
            _SummaryCard(
              width: width,
              label: estimatedLabel,
              value: _money(currency, monthly),
              cardKey: const Key('recurring-monthly-total'),
              caption: 'Estimated from each frequency',
            ),
            _SummaryCard(
              width: width,
              label: 'Upcoming payments',
              value: '$upcoming',
              cardKey: const Key('recurring-upcoming-count'),
            ),
            _SummaryCard(
              width: width,
              label: 'Paused templates',
              value: '$paused',
              cardKey: const Key('recurring-paused-count'),
            ),
          ],
        );
      },
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.width,
    required this.label,
    required this.value,
    required this.cardKey,
    this.caption,
  });

  final double width;
  final String label;
  final String value;
  final Key cardKey;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: AppCard(
        key: cardKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 6),
            Text(value,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: AppColors.emerald,
                      fontWeight: FontWeight.w700,
                    )),
            if (caption != null) ...[
              const SizedBox(height: 4),
              Text(caption!, style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({
    required this.template,
    required this.currency,
    required this.categoryLabel,
    required this.nextDue,
    required this.canEdit,
    required this.onSelected,
  });

  final RecurringExpenseTemplate template;
  final String currency;
  final String categoryLabel;
  final DateTime? nextDue;
  final bool canEdit;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final status = template.isPaused ? 'Paused' : 'Active';
    return AppCard(
      key: Key('recurring-card-${template.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(template.name,
                    style: Theme.of(context).textTheme.titleMedium),
              ),
              PopupMenuButton<String>(
                key: Key('recurring-menu-${template.id}'),
                onSelected: onSelected,
                itemBuilder: (context) => [
                  if (canEdit)
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  if (canEdit && template.active)
                    const PopupMenuItem(value: 'pause', child: Text('Pause')),
                  if (canEdit && template.isPaused)
                    const PopupMenuItem(value: 'resume', child: Text('Resume')),
                  const PopupMenuItem(
                    value: 'occurrences',
                    child: Text('View occurrences'),
                  ),
                  if (canEdit)
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          Text('$categoryLabel · ${recurrenceFrequencyLabel(template.frequency)}'),
          const SizedBox(height: 6),
          Text(
            _money(currency, template.defaultAmount),
            style: const TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(nextDue == null
              ? status
              : '$status · Next due ${formatDayMonthYear(nextDue!)}'),
          if (template.effectiveUntil != null)
            Text('Ends ${formatDayMonthYear(template.effectiveUntil!)}',
                style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

String _money(String currency, num amount) {
  if (currency.toUpperCase() == 'PKR') return formatPkr(amount);
  return '$currency ${formatPkr(amount).replaceFirst('Rs ', '')}';
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: const Key('recurring-empty'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}
