import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/home/domain/home_snapshot.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/home/presentation/home_controller.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:day_one_budget/features/salary_planner/presentation/earner_selection.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class HouseholdDashboardSections extends ConsumerWidget {
  const HouseholdDashboardSections({required this.data, super.key});

  final HomeSnapshot data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flow = data.cashFlow;
    if (flow == null) return const SizedBox.shrink();
    final strings = ref.watch(stringsProvider);
    final session = ref.watch(sessionControllerProvider);
    final household = ref.watch(mockStoreProvider).activeProfile;
    final plan = data.plan;
    final canPay = session != null && PermissionPolicy.canConfirmSalary(session);
    final canIncome = session?.permissions.canManageOtherIncome ?? false;
    final canExpense = session?.permissions.canManageExpenses ?? false;
    final canSalary = session?.permissions.canViewSalaryPlan ?? false;
    final canEdit = session?.permissions.canEditSalaryPlan ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        AppCard(
          key: const Key('household-overview'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Household reporting period',
                  key: const Key('household-period-label'),
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(household.name, key: const Key('household-name')),
              if (plan != null)
                Text(
                  '${formatDayMonthYear(plan.cycle.start)} – ${formatDayMonthYear(plan.cycle.end)}',
                  key: const Key('household-period'),
                ),
              const SizedBox(height: 10),
              _MoneyRow(strings.confirmedIncome, flow.confirmedIncome,
                  const Key('household-confirmed')),
              _MoneyRow('Expenses', flow.actualOut, const Key('household-expenses')),
              _MoneyRow('Savings', flow.savingsOut, const Key('household-savings')),
              _MoneyRow(
                strings.outstandingCommitments,
                flow.outstandingReservations + flow.unpaidCommitments,
                const Key('household-outstanding'),
              ),
              const SizedBox(height: 8),
              Text(
                flow.openingConfigured
                    ? formatPkr(flow.availableAfterReservations ?? 0)
                    : strings.openingBalanceMissing,
                key: const Key('household-available'),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                  fontSize: 20,
                ),
              ),
              Text(strings.availableBalance,
                  style: Theme.of(context).textTheme.bodySmall),
              if (!flow.openingConfigured && canEdit)
                TextButton(
                  key: const Key('set-opening-balance'),
                  onPressed: () => showOpeningBalanceDialog(context, ref),
                  child: Text(strings.setOpeningBalance),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text('Earner salary cycles',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (data.earners.isEmpty)
          const Text(
            'No earner salary is configured.',
            key: Key('earners-empty'),
          )
        else
          for (final earner in data.earners) ...[
            _EarnerCard(earner: earner),
            const SizedBox(height: 10),
          ],
        const SizedBox(height: 4),
        AppCard(
          key: const Key('income-summary'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Confirmed in the household period',
                  style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 6),
              _MoneyRow('Household salary received', flow.salaryIn,
                  const Key('income-salary')),
              _MoneyRow(strings.otherReceivedIncome, flow.otherIncomeIn,
                  const Key('income-other')),
              _MoneyRow(strings.confirmedIncome, flow.confirmedIncome,
                  const Key('income-total')),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (canPay)
              _Action(
                key: const Key('action-add-salary'),
                label: strings.addSalaryPayment,
                onTap: () => showEarnerPaymentSheet(context),
              ),
            if (canIncome)
              _Action(
                key: const Key('action-add-income'),
                label: strings.otherIncome,
                onTap: () => context.push(RoutePaths.otherIncome),
              ),
            if (canExpense)
              _Action(
                key: const Key('action-add-expense'),
                label: strings.addActualExpense,
                onTap: () => context.push(RoutePaths.expenseNew),
              ),
            if (canSalary)
              _Action(
                key: const Key('action-open-planner'),
                label: 'Salary planner',
                onTap: () => context.go(RoutePaths.salary),
              ),
            if (canSalary)
              _Action(
                key: const Key('action-open-reports'),
                label: strings.reports,
                onTap: () => context.push(RoutePaths.reports),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(strings.recentActivity,
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            TextButton(
              key: const Key('activity-view-all'),
              onPressed: () => context.push(RoutePaths.activity),
              child: Text(strings.viewAll),
            ),
          ],
        ),
        if (data.activity.isEmpty)
          Text('No transactions yet.', key: const Key('activity-empty'))
        else
          for (final item in data.activity.take(4))
            _ActivityTile(item: item),
        _UpcomingRecurring(
          enabled: canSalary || canExpense,
          fallback: data.upcomingRecurring,
        ),
      ],
    );
  }
}

class _UpcomingRecurring extends ConsumerStatefulWidget {
  const _UpcomingRecurring({required this.enabled, required this.fallback});

  final bool enabled;
  final List<RecurringOccurrence> fallback;

  @override
  ConsumerState<_UpcomingRecurring> createState() => _UpcomingRecurringState();
}

class _UpcomingRecurringState extends ConsumerState<_UpcomingRecurring> {
  List<RecurringOccurrence>? _items;
  String? _error;
  var _ready = false;

  @override
  void initState() {
    super.initState();
    if (widget.enabled) Future.microtask(_load);
  }

  @override
  void didUpdateWidget(_UpcomingRecurring oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !oldWidget.enabled) _load();
  }

  Future<void> _load() async {
    if (!widget.enabled) return;
    final session = ref.read(sessionControllerProvider);
    if (session == null) return;
    final householdId = ref.read(mockStoreProvider).activeProfile.id;
    try {
      final items = await ref.read(recurringExpenseRepositoryProvider).upcoming(
            actor: session,
            limit: 3,
            generate: true,
          );
      if (!mounted || !widget.enabled) return;
      if (ref.read(mockStoreProvider).activeProfile.id != householdId) return;
      setState(() {
        _items = items;
        _ready = true;
        _error = null;
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _ready = true;
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(householdEpochProvider, (previous, next) {
      if (widget.enabled) _load();
    });
    if (!widget.enabled) return const SizedBox.shrink();
    final strings = ref.watch(stringsProvider);
    final items = _items ?? widget.fallback;
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Text(_error!,
            key: const Key('upcoming-recurring-error'),
            style: const TextStyle(color: AppColors.danger)),
      );
    }
    if (!_ready && items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 16),
        child: Text(
          'Loading upcoming payments',
          key: Key('upcoming-recurring-loading'),
        ),
      );
    }
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text('Upcoming recurring',
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            TextButton(
              key: const Key('upcoming-recurring-view-all'),
              onPressed: () => context.push(RoutePaths.recurringExpenses),
              child: Text(strings.viewAll),
            ),
          ],
        ),
        for (final item in items.take(3))
          AppCard(
            key: Key('upcoming-${item.id}'),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.name,
                          style: Theme.of(context).textTheme.titleSmall),
                      const SizedBox(height: 4),
                      Text(formatDayMonthYear(item.dueDate),
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                Text(formatPkr(item.amount),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
      ],
    );
  }
}

class _EarnerCard extends ConsumerWidget {
  const _EarnerCard({required this.earner});

  final EarnerCardData earner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expected = earner.cycle.expectedSalary;
    final progress = earner.progress;
    final status = expected == null
        ? 'Not recorded'
        : earner.received <= 0
            ? 'Awaiting payment'
            : earner.received < expected
                ? 'Partial'
                : earner.received == expected
                    ? 'Paid'
                    : 'Over expected';
    final initials = earner.name.trim().isEmpty
        ? '?'
        : earner.name.trim().split(' ').map((part) => part[0]).take(2).join();
    return AppCard(
      key: Key('earner-card-${earner.memberId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
                child: Text(initials),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(earner.name,
                        style: Theme.of(context).textTheme.titleMedium),
                    Text('Earner salary cycle'),
                    Text(earner.frequency == SalaryFrequency.monthly
                        ? 'Monthly · salary day ${earner.salaryDay ?? '—'}'
                        : earner.anchorDate == null
                            ? salaryFrequencyLabel(earner.frequency)
                            : '${salaryFrequencyLabel(earner.frequency)} · from ${formatDayMonthYear(earner.anchorDate!)}'),
                  ],
                ),
              ),
              Text(status, key: Key('earner-status-${earner.memberId}')),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${formatDayMonthYear(earner.cycle.start)} – ${formatDayMonthYear(earner.cycle.end)}',
            key: Key('earner-range-${earner.memberId}'),
          ),
          const SizedBox(height: 6),
          Text(
            expected == null
                ? 'Earner expected not recorded'
                : 'Earner expected ${formatPkr(expected)}',
            key: Key('earner-expected-${earner.memberId}'),
          ),
          Text('Earner received ${formatPkr(earner.received)}',
              key: Key('earner-received-${earner.memberId}')),
          Text('Earner pending ${formatPkr(earner.pending)}',
              key: Key('earner-pending-${earner.memberId}')),
          if (progress != null) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(value: progress),
            Text('${(progress * 100).round()}%',
                key: Key('earner-progress-${earner.memberId}')),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: Key('earner-open-${earner.memberId}'),
              onPressed: () {
                ref.read(selectedEarnerProvider.notifier).select(earner.memberId);
                context.go(RoutePaths.salary);
              },
              child: const Text('View salary'),
            ),
          ),
        ],
      ),
    );
  }
}

class _MoneyRow extends StatelessWidget {
  const _MoneyRow(this.label, this.amount, this.rowKey);

  final String label;
  final int amount;
  final Key rowKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(formatPkr(amount), key: rowKey),
        ],
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.label, required this.onTap, super.key});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilledButton.tonal(onPressed: onTap, child: Text(label));
  }
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.item});

  final HouseholdActivity item;

  @override
  Widget build(BuildContext context) {
    final signed = item.inflow ? formatPkr(item.amount) : '-${formatPkr(item.amount)}';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(item.title),
      subtitle: Text('${item.kind} · ${formatDayMonthYear(item.date)}'),
      trailing: Text(signed),
    );
  }
}

Future<void> showOpeningBalanceDialog(BuildContext context, WidgetRef ref) {
  final amount = TextEditingController();
  return showDialog<void>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: const Text('Opening balance'),
        content: AppTextField(
          key: const Key('opening-balance-amount'),
          controller: amount,
          label: 'Amount',
          keyboardType: TextInputType.number,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const Key('opening-balance-save'),
            onPressed: () {
              _saveOpeningBalance(context, ref, amount);
            },
            child: const Text('Save'),
          ),
        ],
      );
    },
  );
}

Future<void> showEarnerPaymentSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    builder: (context) => const Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: EarnerPaymentForm(),
    ),
  );
}

class EarnerPaymentForm extends ConsumerStatefulWidget {
  const EarnerPaymentForm({super.key});

  @override
  ConsumerState<EarnerPaymentForm> createState() => _EarnerPaymentFormState();
}

class _EarnerPaymentFormState extends ConsumerState<EarnerPaymentForm> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime? _date;
  String? _earnerId;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final earners = ref.watch(mockStoreProvider).activeProfile.earners
        .where((item) => item.active && item.isConfigured)
        .toList();
    final selected = _earnerId ?? (earners.isEmpty ? null : earners.first.memberId);
    final today = dateOnly(ref.watch(mockStoreProvider).today());
    if (earners.isEmpty) {
      return const Text('No configured earner.');
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Salary payment', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          key: const Key('payment-earner'),
          initialValue: selected,
          items: [
            for (final earner in earners)
              DropdownMenuItem(value: earner.memberId, child: Text(earner.earnerName)),
          ],
          onChanged: (value) => setState(() => _earnerId = value),
        ),
        const SizedBox(height: 8),
        AppTextField(
          key: const Key('earner-payment-amount'),
          controller: _amount,
          label: 'Amount',
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: 8),
        TextButton(
          key: const Key('earner-payment-date'),
          onPressed: () {
            _pickPaymentDate(context, today);
          },
          child: Text(formatDayMonthYear(_date ?? today)),
        ),
        AppTextField(controller: _note, label: 'Note'),
        if (_error != null) Text(_error!, key: const Key('earner-payment-error')),
        const SizedBox(height: 8),
        PrimaryButton(
          key: const Key('earner-payment-save'),
          label: 'Save payment',
          onPressed: () {
            _savePayment(selected, today);
          },
        ),
      ],
    );
  }

  void _pickPaymentDate(BuildContext context, DateTime today) {
    showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: DateTime(today.year - 5),
      lastDate: DateTime(today.year + 1),
    ).then((picked) {
      if (picked != null) setState(() => _date = dateOnly(picked));
    });
  }

  void _savePayment(String? earnerId, DateTime today) {
    final session = ref.read(sessionControllerProvider);
    final amount = wholeRupees(_amount.text);
    if (session == null || earnerId == null || amount == null) {
      setState(() => _error = 'Enter a whole amount greater than zero.');
      return;
    }
    ref.read(independentSalaryRepositoryProvider).recordPayment(
          actor: session,
          earnerId: earnerId,
          amount: amount,
          receivedDate: _date ?? today,
          notes: _note.text,
        ).then((_) {
      ref.read(householdEpochProvider.notifier).bump();
      if (mounted) Navigator.of(context).pop();
    }).catchError((Object error) {
      final message = error is AppException
          ? error.message
          : 'That salary payment could not be saved.';
      if (mounted) setState(() => _error = message);
    });
  }
}

Future<void> _saveOpeningBalance(
  BuildContext context,
  WidgetRef ref,
  TextEditingController amount,
) {
  final session = ref.read(sessionControllerProvider);
  if (session == null) return Future<void>.value();
  final parsed = wholeRupees(amount.text);
  final value = amount.text.trim() == '0' ? 0 : parsed;
  if (value == null) return Future<void>.value();
  return ref.read(independentSalaryRepositoryProvider).setOpeningBalance(
        actor: session,
        amount: value,
      ).then((_) {
    ref.read(householdEpochProvider.notifier).bump();
    if (context.mounted) Navigator.of(context).pop();
  });
}

class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(homeControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Activity')),
      body: data.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('$error')),
        data: (snapshot) => ListView(
          key: const Key('activity-list'),
          padding: const EdgeInsets.all(20),
          children: [
            if (snapshot.activity.isEmpty)
              const Text('No transactions yet.')
            else
              for (final item in snapshot.activity) _ActivityTile(item: item),
          ],
        ),
      ),
    );
  }
}
