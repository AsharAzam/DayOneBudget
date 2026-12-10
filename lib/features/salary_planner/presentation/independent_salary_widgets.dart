import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class EarnerCycleBrowser extends StatefulWidget {
  const EarnerCycleBrowser({
    required this.names,
    required this.cycles,
    super.key,
  });

  final Map<String, String> names;
  final Map<String, List<EarnerSalaryCycle>> cycles;

  @override
  State<EarnerCycleBrowser> createState() => _EarnerCycleBrowserState();
}

class _EarnerCycleBrowserState extends State<EarnerCycleBrowser> {
  late String _earnerId = widget.names.keys.first;
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final cycles = widget.cycles[_earnerId] ?? const <EarnerSalaryCycle>[];
    final index = cycles.isEmpty ? 0 : _index.clamp(0, cycles.length - 1);
    final cycle = cycles.isEmpty ? null : cycles[index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final entry in widget.names.entries)
              ChoiceChip(
                key: Key('earner-option-${entry.key}'),
                label: Text(entry.value),
                selected: _earnerId == entry.key,
                onSelected: (_) => setState(() {
                  _earnerId = entry.key;
                  final next = widget.cycles[entry.key] ?? const <EarnerSalaryCycle>[];
                  _index = next.isEmpty ? 0 : next.length - 1;
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (cycle == null)
          const Text('This earner has no salary cycle to show.')
        else ...[
          Text(
            salaryFrequencyLabel(cycle.frequency),
            key: const Key('earner-cycle-frequency'),
          ),
          Text(
            cycle.expectedSalary == null
                ? 'Salary for this cycle was not recorded.'
                : 'Expected ${formatPkr(cycle.expectedSalary!)}',
            key: const Key('earner-report-expected'),
          ),
          Text(
            '${formatDayMonthYear(cycle.start)} to ${formatDayMonthYear(cycle.end)}',
            key: const Key('earner-cycle-range'),
          ),
          Row(
            children: [
              TextButton(
                key: const Key('cycle-previous'),
                onPressed: index > 0 ? () => setState(() => _index = index - 1) : null,
                child: const Text('Previous cycle'),
              ),
              TextButton(
                key: const Key('cycle-next'),
                onPressed: index < cycles.length - 1
                    ? () => setState(() => _index = index + 1)
                    : null,
                child: const Text('Next cycle'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class PartialPaymentForm extends StatefulWidget {
  const PartialPaymentForm({required this.onSubmit, super.key});

  final Future<void> Function(int amount) onSubmit;

  @override
  State<PartialPaymentForm> createState() => _PartialPaymentFormState();
}

class _PartialPaymentFormState extends State<PartialPaymentForm> {
  final _amount = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppTextField(
          key: const Key('payment-amount'),
          controller: _amount,
          label: 'Amount',
          keyboardType: TextInputType.number,
        ),
        if (_error != null)
          Text(_error!, key: const Key('payment-error')),
        const SizedBox(height: 8),
        PrimaryButton(
          key: const Key('payment-save'),
          label: 'Save payment',
          onPressed: () {
            final amount = wholeRupees(_amount.text);
            if (amount == null) {
              setState(() => _error = 'Enter a whole amount greater than zero.');
              return;
            }
            setState(() => _error = null);
            widget.onSubmit(amount);
          },
        ),
      ],
    );
  }
}

class OtherIncomeForm extends StatefulWidget {
  const OtherIncomeForm({required this.onSubmit, super.key});

  final Future<void> Function(int amount) onSubmit;

  @override
  State<OtherIncomeForm> createState() => _OtherIncomeFormState();
}

class _OtherIncomeFormState extends State<OtherIncomeForm> {
  final _amount = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AppTextField(
          key: const Key('other-income-amount'),
          controller: _amount,
          label: 'Amount',
          keyboardType: TextInputType.number,
        ),
        if (_error != null)
          Text(_error!, key: const Key('other-income-error')),
        const SizedBox(height: 8),
        PrimaryButton(
          key: const Key('other-income-save'),
          label: 'Save income',
          onPressed: () {
            final amount = wholeRupees(_amount.text);
            if (amount == null) {
              setState(() => _error = 'Enter a whole amount greater than zero.');
              return;
            }
            setState(() => _error = null);
            widget.onSubmit(amount);
          },
        ),
      ],
    );
  }
}

class HouseholdCashFlowCard extends StatelessWidget {
  const HouseholdCashFlowCard({required this.flow, super.key});

  final HouseholdCashFlow flow;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: const Key('household-cash-flow'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            flow.openingConfigured
                ? formatPkr(flow.openingBalance!)
                : 'Opening balance is not configured.',
            key: const Key('cash-flow-opening'),
          ),
          Text(
            formatPkr(flow.salaryIn),
            key: const Key('cash-flow-salary'),
          ),
          Text(formatPkr(flow.otherIncomeIn), key: const Key('cash-flow-other')),
          Text(formatPkr(flow.actualOut), key: const Key('cash-flow-spending')),
        ],
      ),
    );
  }
}

class UnconfiguredSalaryNotice extends StatelessWidget {
  const UnconfiguredSalaryNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return const Text(
      'Salary for this cycle was not recorded.',
      key: Key('salary-unconfigured'),
    );
  }
}

class HouseholdCashFlowLoader extends ConsumerStatefulWidget {
  const HouseholdCashFlowLoader({
    required this.from,
    required this.to,
    super.key,
  });

  final DateTime from;
  final DateTime to;

  @override
  ConsumerState<HouseholdCashFlowLoader> createState() =>
      _HouseholdCashFlowLoaderState();
}

class _HouseholdCashFlowLoaderState extends ConsumerState<HouseholdCashFlowLoader> {
  HouseholdCashFlow? _flow;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    final session = ref.read(sessionControllerProvider);
    if (session == null || !mounted) return;
    final flow = await ref.read(independentSalaryRepositoryProvider).cashFlow(
          actor: session,
          from: widget.from,
          to: widget.to,
        );
    if (!mounted) return;
    setState(() => _flow = flow);
  }

  @override
  Widget build(BuildContext context) {
    final flow = _flow;
    if (flow == null) return const SizedBox.shrink();
    return HouseholdCashFlowCard(flow: flow);
  }
}
