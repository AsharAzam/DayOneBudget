import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/presentation/independent_salary_widgets.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class OtherIncomeScreen extends ConsumerStatefulWidget {
  const OtherIncomeScreen({super.key});

  @override
  ConsumerState<OtherIncomeScreen> createState() => _OtherIncomeScreenState();
}

class _OtherIncomeScreenState extends ConsumerState<OtherIncomeScreen> {
  OtherIncomeStatus _status = OtherIncomeStatus.received;
  final _title = TextEditingController();
  final _note = TextEditingController();
  final _currency = TextEditingController();
  DateTime? _expectedDate;
  DateTime? _receivedDate;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted || _currency.text.isNotEmpty) return;
      setState(() {
        _currency.text = ref.read(mockStoreProvider).activeProfile.currencyCode;
      });
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    _currency.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final session = ref.watch(sessionControllerProvider);
    ref.watch(householdEpochProvider);
    final incomes = ref.watch(mockStoreProvider).activeLedger.otherIncomes;
    final actor = session;
    return Scaffold(
      appBar: AppBar(title: Text(strings.otherIncome)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          if (actor != null && actor.permissions.canManageOtherIncome) ...[
            AppTextField(
              key: const Key('other-income-title'),
              controller: _title,
              label: 'Title',
            ),
            const SizedBox(height: 8),
            AppTextField(
              key: const Key('other-income-note'),
              controller: _note,
              label: 'Note',
            ),
            const SizedBox(height: 8),
            AppTextField(
              key: const Key('other-income-currency'),
              controller: _currency,
              label: 'Currency',
            ),
            const SizedBox(height: 8),
            TextButton(
              key: const Key('other-income-expected-date'),
              onPressed: () => _pickDate(expected: true),
              child: Text(
                _expectedDate == null
                    ? 'Expected date'
                    : 'Expected ${formatDayMonthYear(_expectedDate!)}',
              ),
            ),
            if (_status == OtherIncomeStatus.received)
              TextButton(
                key: const Key('other-income-received-date'),
                onPressed: () => _pickDate(expected: false),
                child: Text(
                  _receivedDate == null
                      ? 'Received date'
                      : 'Received ${formatDayMonthYear(_receivedDate!)}',
                ),
              ),
            DropdownButtonFormField<OtherIncomeStatus>(
              key: const Key('other-income-status'),
              initialValue: _status,
              items: const [
                DropdownMenuItem(
                  value: OtherIncomeStatus.expected,
                  child: Text('Expected'),
                ),
                DropdownMenuItem(
                  value: OtherIncomeStatus.received,
                  child: Text('Received'),
                ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _status = value);
              },
            ),
            OtherIncomeForm(
              onSubmit: (amount) async {
                final signedIn = actor;
                if (_status == OtherIncomeStatus.expected && _expectedDate == null) {
                  _showMessage('Choose the expected date.');
                  return;
                }
                if (_status == OtherIncomeStatus.received && _receivedDate == null) {
                  _showMessage('Choose the date this income was received.');
                  return;
                }
                try {
                  await ref.read(independentSalaryRepositoryProvider).recordOtherIncome(
                        actor: signedIn,
                        kind: OtherIncomeKind.other,
                        amount: amount,
                        title: _title.text,
                        description: _note.text,
                        currencyCode: _currency.text,
                        receivedDate: _receivedDate ?? _expectedDate!,
                        expectedDate: _expectedDate,
                        status: _status,
                      );
                  ref.read(householdEpochProvider.notifier).bump();
                } on AppException catch (error) {
                  _showMessage(error.message);
                }
              },
            ),
          ]
          else
            const Text('You can view other income, not change it.'),
          const SizedBox(height: 16),
          for (final income in incomes)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${income.title ?? income.kind.name} · ${formatPkr(income.amount)} · ${income.status.name} · ${income.currencyCode}',
                  ),
                  Text(
                    income.expectedDate == null
                        ? 'Expected date not set'
                        : 'Expected ${formatDayMonthYear(income.expectedDate!)}',
                    key: Key('income-expected-${income.id}'),
                  ),
                  Text(
                    income.receivedDate == null
                        ? 'Received date not set'
                        : 'Received ${formatDayMonthYear(income.receivedDate!)}',
                    key: Key('income-received-${income.id}'),
                  ),
                  if (income.description != null) Text(income.description!),
                  if (actor != null && actor.permissions.canManageOtherIncome)
                    TextButton(
                      key: Key('edit-expected-${income.id}'),
                      onPressed: () => _editDate(actor, income, expected: true),
                      child: const Text('Edit expected date'),
                    ),
                  if (actor != null && actor.permissions.canManageOtherIncome)
                    TextButton(
                      key: Key('edit-received-${income.id}'),
                      onPressed: () => _editDate(actor, income, expected: false),
                      child: const Text('Edit received date'),
                    ),
                  if (income.status == OtherIncomeStatus.expected &&
                      actor != null &&
                      actor.permissions.canManageOtherIncome)
                    TextButton(
                      key: Key('mark-received-${income.id}'),
                      onPressed: () => _markReceived(actor, income),
                      child: const Text('Mark received'),
                    ),
                  if (actor != null && actor.permissions.canManageOtherIncome)
                    TextButton(
                      key: Key('delete-income-${income.id}'),
                      onPressed: () {
                        final signedIn = actor;
                        ref.read(independentSalaryRepositoryProvider).deleteOtherIncome(
                              actor: signedIn,
                              incomeId: income.id,
                            ).then((_) {
                          ref.read(householdEpochProvider.notifier).bump();
                        });
                      },
                      child: const Text('Delete'),
                    ),
                ],
              ),
              ),
            ),
        ],
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _pickDate({required bool expected}) {
    final today = dateOnly(ref.read(mockStoreProvider).today());
    final current = expected ? _expectedDate : _receivedDate;
    showDatePicker(
      context: context,
      initialDate: current ?? today,
      firstDate: DateTime(today.year - 5),
      lastDate: DateTime(today.year + 2),
    ).then((picked) {
      if (picked == null) return;
      setState(() {
        if (expected) {
          _expectedDate = dateOnly(picked);
        } else {
          _receivedDate = dateOnly(picked);
        }
      });
    });
  }

  void _editDate(AppSession actor, OtherIncome income, {required bool expected}) {
    final today = dateOnly(ref.read(mockStoreProvider).today());
    final current = expected ? income.expectedDate : income.receivedDate;
    showDatePicker(
      context: context,
      initialDate: current ?? income.expectedDate ?? today,
      firstDate: DateTime(today.year - 5),
      lastDate: DateTime(today.year + 2),
    ).then((picked) {
      if (picked == null) return;
      ref.read(independentSalaryRepositoryProvider).editOtherIncome(
            actor: actor,
            incomeId: income.id,
            amount: income.amount,
            status: income.status,
            expectedDate: expected ? dateOnly(picked) : null,
            receivedDate: expected ? null : dateOnly(picked),
          ).then((_) {
        ref.read(householdEpochProvider.notifier).bump();
      }).catchError((Object error) {
        final message = error is AppException
            ? error.message
            : 'That income date could not be saved.';
        _showMessage(message);
      });
    });
  }

  void _markReceived(AppSession actor, OtherIncome income) {
    final today = dateOnly(ref.read(mockStoreProvider).today());
    final preserved = income.receivedDate ?? income.expectedDate;
    showDatePicker(
      context: context,
      initialDate: preserved ?? today,
      firstDate: DateTime(today.year - 5),
      lastDate: DateTime(today.year + 2),
    ).then((picked) {
      if (picked == null) return;
      ref.read(independentSalaryRepositoryProvider).editOtherIncome(
            actor: actor,
            incomeId: income.id,
            amount: income.amount,
            status: OtherIncomeStatus.received,
            receivedDate: dateOnly(picked),
          ).then((_) {
        ref.read(householdEpochProvider.notifier).bump();
      }).catchError((Object error) {
        final message = error is AppException
            ? error.message
            : 'That income could not be marked received.';
        _showMessage(message);
      });
    });
  }
}
