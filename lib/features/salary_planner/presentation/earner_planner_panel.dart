import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/home/presentation/home_controller.dart';
import 'package:day_one_budget/features/home/presentation/household_dashboard.dart';
import 'package:day_one_budget/features/salary_planner/domain/cycle_budget.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:day_one_budget/features/salary_planner/presentation/earner_selection.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class HouseholdCycleBalance extends ConsumerStatefulWidget {
  const HouseholdCycleBalance({required this.budget, super.key});

  final CycleBudget budget;

  @override
  ConsumerState<HouseholdCycleBalance> createState() =>
      _HouseholdCycleBalanceState();
}

class _HouseholdCycleBalanceState extends ConsumerState<HouseholdCycleBalance> {
  HouseholdCashFlow? _flow;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  void didUpdateWidget(covariant HouseholdCycleBalance oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.budget.cycle.id != widget.budget.cycle.id) _load();
  }

  Future<void> _load() async {
    final session = ref.read(sessionControllerProvider);
    if (session == null || !session.permissions.canViewSalaryPlan || !mounted) {
      return;
    }
    final end = widget.budget.cycle.end.subtract(const Duration(days: 1));
    final flow = await ref.read(independentSalaryRepositoryProvider).cashFlow(
          actor: session,
          from: widget.budget.cycle.start,
          to: end.isBefore(widget.budget.cycle.start)
              ? widget.budget.cycle.start
              : end,
        );
    if (!mounted) return;
    setState(() => _flow = flow);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(householdEpochProvider, (previous, next) => _load());
    final flow = _flow;
    final budget = widget.budget;
    return AppCard(
      key: const Key('planner-household-overview'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Household reporting period',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            '${formatDayMonthYear(budget.cycle.start)} – ${formatDayMonthYear(budget.cycle.end)}',
            key: const Key('planner-household-period'),
          ),
          Text('Household expected ${formatPkr(budget.expectedSalary.round())}',
              key: const Key('planner-household-expected')),
          Text(
            'Household salary received ${formatPkr(budget.salaryReceived.round())}',
            key: const Key('planner-household-salary'),
          ),
          Text(
            flow == null
                ? 'Household confirmed income'
                : 'Household confirmed income ${formatPkr(flow.confirmedIncome)}',
            key: const Key('planner-household-confirmed'),
          ),
          Text('Spending ${formatPkr(budget.actualSpent.round())}',
              key: const Key('planner-household-spending')),
          Text('Savings ${formatPkr(budget.savings.round())}',
              key: const Key('planner-household-savings')),
          Text(
            'Outstanding ${formatPkr((flow?.outstandingReservations ?? budget.approvedAllocated.round()) + (flow?.unpaidCommitments ?? budget.installments.round()))}',
            key: const Key('planner-household-outstanding'),
          ),
          Text(
            flow == null || !flow.openingConfigured
                ? 'Opening balance is not configured.'
                : 'Available ${formatPkr(flow.availableAfterReservations ?? 0)}',
            key: const Key('planner-household-available'),
          ),
        ],
      ),
    );
  }
}

class EarnerPlannerPanel extends ConsumerWidget {
  const EarnerPlannerPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    final earners = ref.watch(mockStoreProvider).activeProfile.earners
        .where((item) => item.active)
        .toList();
    if (session == null || !session.permissions.canViewSalaryPlan) {
      return const SizedBox.shrink();
    }
    if (earners.isEmpty) {
      return const Text(
        'No earner salary is configured.',
        key: Key('planner-earners-empty'),
      );
    }
    final selected = ref.watch(selectedEarnerProvider);
    final current = earners.any((item) => item.memberId == selected)
        ? selected!
        : earners.first.memberId;
    final canPay = PermissionPolicy.canConfirmSalary(session);
    return Column(
      key: const Key('earner-planner-panel'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Earner salary cycle',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final earner in earners)
              ChoiceChip(
                key: Key('planner-earner-${earner.memberId}'),
                label: Text(earner.earnerName.split(' ').first),
                selected: current == earner.memberId,
                onSelected: (_) =>
                    ref.read(selectedEarnerProvider.notifier).select(earner.memberId),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _EarnerCycleDetail(memberId: current),
        if (canPay)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('planner-add-salary'),
              onPressed: () {
                ref.read(selectedEarnerProvider.notifier).select(current);
                showEarnerPaymentSheet(context);
              },
              child: const Text('Add salary payment'),
            ),
          ),
      ],
    );
  }
}

class _EarnerCycleDetail extends ConsumerStatefulWidget {
  const _EarnerCycleDetail({required this.memberId});

  final String memberId;

  @override
  ConsumerState<_EarnerCycleDetail> createState() => _EarnerCycleDetailState();
}

class _EarnerCycleDetailState extends ConsumerState<_EarnerCycleDetail> {
  EarnerSalaryCycle? _current;
  EarnerSalaryCycle? _previous;
  EarnerSalaryCycle? _upcoming;
  int _received = 0;
  List<SalaryPayment> _payments = const [];

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  @override
  void didUpdateWidget(covariant _EarnerCycleDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.memberId != widget.memberId) _load();
  }

  Future<void> _load() async {
    final session = ref.read(sessionControllerProvider);
    if (session == null || !mounted) return;
    final store = ref.read(mockStoreProvider);
    final repo = ref.read(independentSalaryRepositoryProvider);
    final today = dateOnly(store.today());
    try {
      final current = await repo.cycleOn(
        actor: session,
        earnerId: widget.memberId,
        date: today,
      );
      final previous = await repo.cycleOn(
        actor: session,
        earnerId: widget.memberId,
        date: current.start.subtract(const Duration(days: 1)),
      );
      final upcoming = await repo.cycleOn(
        actor: session,
        earnerId: widget.memberId,
        date: current.end,
      );
      final payments = store.activeLedger.salaryPayments
          .where((payment) =>
              payment.earnerMemberId == widget.memberId &&
              (payment.earnerCycleId == current.id ||
                  current.contains(payment.receivedDate)))
          .toList();
      if (!mounted) return;
      setState(() {
        _current = current;
        _previous = previous;
        _upcoming = upcoming;
        _received = receivedForEarnerCycle(current, store.activeLedger.salaryPayments);
        _payments = payments;
      });
    } on AppException {
      if (!mounted) return;
      setState(() => _current = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cycle = _current;
    if (cycle == null) {
      return const Text('Salary for this cycle was not recorded.');
    }
    final expected = cycle.expectedSalary;
    return AppCard(
      key: Key('planner-cycle-${widget.memberId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            cycle.frequency == SalaryFrequency.monthly
                ? 'Monthly · salary day ${cycle.salaryDay}'
                : salaryFrequencyLabel(cycle.frequency),
            key: const Key('planner-cycle-frequency'),
          ),
          Text(
            '${formatDayMonthYear(cycle.start)} – ${formatDayMonthYear(cycle.end)}',
            key: const Key('planner-cycle-range'),
          ),
          Text(expected == null
              ? 'Earner expected not recorded'
              : 'Earner expected ${formatPkr(expected)}'),
          Text('Earner received ${formatPkr(_received)}',
              key: const Key('planner-cycle-received')),
          Text('Earner pending ${formatPkr(cycle.pending(_received))}'),
          if (expected != null && expected > 0) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: (_received / expected).clamp(0, 1).toDouble(),
            ),
            Text(
              '${((_received / expected).clamp(0, 1) * 100).round()}%',
              key: const Key('planner-cycle-progress'),
            ),
          ],
          if (_previous != null)
            Text(
              'Previous ${formatDayMonthYear(_previous!.start)} – ${formatDayMonthYear(_previous!.end)}',
              key: const Key('planner-previous-cycle'),
            ),
          if (_upcoming != null)
            Text(
              'Upcoming ${formatDayMonthYear(_upcoming!.start)} – ${formatDayMonthYear(_upcoming!.end)}',
              key: const Key('planner-upcoming-cycle'),
            ),
          for (final payment in _payments)
            Text(
              '${formatDayMonthYear(payment.receivedDate)} · ${formatPkr(payment.amount)}',
              key: Key('planner-payment-${payment.id}'),
            ),
        ],
      ),
    );
  }
}
