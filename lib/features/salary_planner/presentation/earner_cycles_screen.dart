import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/presentation/independent_salary_widgets.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class EarnerCyclesScreen extends ConsumerStatefulWidget {
  const EarnerCyclesScreen({super.key});

  @override
  ConsumerState<EarnerCyclesScreen> createState() => _EarnerCyclesScreenState();
}

class _EarnerCyclesScreenState extends ConsumerState<EarnerCyclesScreen> {
  Map<String, String> _names = {};
  Map<String, List<EarnerSalaryCycle>> _cycles = {};
  Object? _error;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    final session = ref.read(sessionControllerProvider);
    final store = ref.read(mockStoreProvider);
    if (session == null) return;
    final repo = ref.read(independentSalaryRepositoryProvider);
    final names = <String, String>{};
    final cycles = <String, List<EarnerSalaryCycle>>{};
    try {
      final today = dateOnly(store.today());
      for (final earner in store.activeProfile.earners) {
        if (!earner.active || !earner.isConfigured) continue;
        names[earner.memberId] = earner.earnerName;
        final current = await repo.cycleOn(
          actor: session,
          earnerId: earner.memberId,
          date: today,
        );
        final previous = await repo.cycleOn(
          actor: session,
          earnerId: earner.memberId,
          date: current.start.subtract(const Duration(days: 1)),
        );
        final upcoming = await repo.cycleOn(
          actor: session,
          earnerId: earner.memberId,
          date: current.end,
        );
        cycles[earner.memberId] = [previous, current, upcoming];
      }
      if (!mounted) return;
      setState(() {
        _names = names;
        _cycles = cycles;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final session = ref.watch(sessionControllerProvider);
    ref.listen<int>(householdEpochProvider, (previous, next) => _load());
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.earnerCycles),
        actions: [
          IconButton(
            key: const Key('salary-cycles-refresh'),
            tooltip: strings.retry,
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? LoadingView(message: strings.loading)
          : _error != null
              ? ErrorState(
                  title: strings.errorTitle,
                  message: _error.toString(),
                  retryLabel: strings.retry,
                  onRetry: () {
                    setState(() {
                      _loading = true;
                      _error = null;
                    });
                    _load();
                  },
                )
              : _names.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(20),
                      child: UnconfiguredSalaryNotice(),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                      children: [
                        EarnerCycleBrowser(names: _names, cycles: _cycles),
                        const SizedBox(height: 16),
                        PartialPaymentForm(
                          onSubmit: (amount) async {
                            if (session == null) return;
                            final earnerId = session.role == AppRole.earner
                                ? session.member.id
                                : _names.keys.first;
                            try {
                              await ref
                                  .read(independentSalaryRepositoryProvider)
                                  .recordPayment(
                                    actor: session,
                                    earnerId: earnerId,
                                    amount: amount,
                                    receivedDate: dateOnly(
                                      ref.read(mockStoreProvider).today(),
                                    ),
                                  );
                              ref.read(householdEpochProvider.notifier).bump();
                            } on AppException catch (error) {
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(error.message)),
                              );
                            }
                          },
                        ),
                      ],
                    ),
    );
  }
}
