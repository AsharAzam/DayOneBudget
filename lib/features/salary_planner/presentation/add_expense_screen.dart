import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/core/widgets/secondary_button.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/salary_planner/data/actual_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AddExpenseScreen extends ConsumerStatefulWidget {
  const AddExpenseScreen({this.expenseId, this.occurrenceId, super.key});

  final String? expenseId;
  final String? occurrenceId;

  static const titleKey = Key('expense-title');
  static const amountKey = Key('expense-amount');
  static const categoryKey = Key('expense-category');
  static const dateKey = Key('expense-date');
  static const methodKey = Key('expense-method');
  static const descriptionKey = Key('expense-description');
  static const saveKey = Key('expense-save');
  static const cancelKey = Key('expense-cancel');
  static const deleteKey = Key('expense-delete');
  static const allocationKey = Key('expense-allocation');
  static const installmentKey = Key('expense-installment');

  @override
  ConsumerState<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends ConsumerState<AddExpenseScreen> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _description = TextEditingController();
  ExpenseCategory _category = ExpenseCategory.groceries;
  ExpensePaymentMethod _method = ExpensePaymentMethod.cash;
  DateTime? _date;
  String? _error;
  var _saving = false;
  var _loading = false;
  var _started = false;
  var _optionsStarted = false;
  ActualExpense? _existing;
  String? _allocationId;
  String? _scheduledId;
  List<ExpenseLinkChoice> _allocations = const [];
  List<ExpenseLinkChoice> _installments = const [];

  bool get _editing => widget.expenseId != null;

  ExpenseLinkChoice? get _selectedLink {
    for (final choice in _allocations) {
      if (choice.id == _allocationId) return choice;
    }
    for (final choice in _installments) {
      if (choice.id == _scheduledId) return choice;
    }
    return null;
  }

  int get _remaining {
    final reserved = _selectedLink?.reserved ?? 0;
    return reserved - (wholeRupees(_amount.text) ?? 0);
  }

  @override
  void initState() {
    super.initState();
    _amount.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final session = ref.read(sessionControllerProvider);
    final id = widget.expenseId;
    if (session == null || id == null) return;
    setState(() => _loading = true);
    try {
      final expense = await ref.read(actualExpenseRepositoryProvider).get(
            actor: session,
            expenseId: id,
          );
      if (!mounted) return;
      setState(() {
        _existing = expense;
        _title.text = expense.title;
        _amount.text = '${expense.amount}';
        _description.text = expense.description ?? '';
        _category = expense.category;
        _method = expense.paymentMethod;
        _date = expense.expenseDate;
        _allocationId = expense.linkedAllocationId;
        _scheduledId = expense.linkedScheduledPurchaseId;
        _loading = false;
      });
      await _refreshOptions();
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<void> _pickDate() async {
    final store = ref.read(mockStoreProvider);
    final initial = _date ?? dateOnly(store.today());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(initial.year - 5),
      lastDate: DateTime(initial.year + 2),
    );
    if (picked == null) return;
    setState(() => _date = dateOnly(picked));
    await _refreshOptions();
  }

  Future<void> _refreshOptions() async {
    final session = ref.read(sessionControllerProvider);
    if (session == null) return;
    final store = ref.read(mockStoreProvider);
    final date = dateOnly(_date ?? store.today());
    try {
      final options = await ref.read(actualExpenseRepositoryProvider).linkOptions(
            actor: session,
            expenseDate: date,
            exceptExpenseId: _existing?.id,
          );
      if (!mounted) return;
      setState(() {
        _allocations = options.allocations;
        _installments = options.installments;
        if (!_allocations.any((item) => item.id == _allocationId)) {
          _allocationId = null;
        }
        if (!_installments.any((item) => item.id == _scheduledId)) {
          _scheduledId = null;
        }
      });
    } on AppException {
      if (!mounted) return;
      setState(() {
        _allocations = const [];
        _installments = const [];
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final strings = ref.read(stringsProvider);
    final session = ref.read(sessionControllerProvider);
    if (_title.text.trim().isEmpty) {
      setState(() => _error = strings.expenseTitleRequired);
      return;
    }
    final amount = wholeRupees(_amount.text);
    if (amount == null) {
      setState(() => _error = strings.amountInvalid);
      return;
    }
    if (amount <= 0) {
      setState(() => _error = strings.amountRequired);
      return;
    }
    if (session == null) return;
    final store = ref.read(mockStoreProvider);
    final date = dateOnly(_date ?? store.today());
    _saving = true;
    setState(() => _error = null);
    try {
      final repo = ref.read(actualExpenseRepositoryProvider);
      final existing = _existing;
      if (existing == null) {
        final created = await repo.create(
          actor: session,
          title: _title.text,
          amount: amount,
          category: _category,
          expenseDate: date,
          paymentMethod: _method,
          currencyCode: store.activeProfile.currencyCode,
          description: _description.text,
          linkedAllocationId: _allocationId,
          linkedScheduledPurchaseId: _scheduledId,
        );
        final occurrenceId = widget.occurrenceId;
        if (occurrenceId != null && occurrenceId.isNotEmpty) {
          await ref.read(recurringExpenseRepositoryProvider).markPaid(
                actor: session,
                occurrenceId: occurrenceId,
                expenseId: created.id,
              );
        }
      } else {
        final keepRecurring = _allocationId == null && _scheduledId == null
            ? existing.linkedRecurringExpenseId
            : null;
        await repo.update(
          actor: session,
          expenseId: existing.id,
          title: _title.text,
          amount: amount,
          category: _category,
          expenseDate: date,
          paymentMethod: _method,
          description: _description.text,
          updateLinks: true,
          linkedRecurringExpenseId: keepRecurring,
          linkedRequestId:
              _allocationId == null ? null : existing.linkedRequestId,
          linkedAllocationId: _allocationId,
          linkedScheduledPurchaseId: _scheduledId,
        );
      }
      ref.read(householdEpochProvider.notifier).bump();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(existing == null ? strings.expenseSaved : strings.expenseUpdated),
        ),
      );
      context.pop();
    } on AppException catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.message;
        });
      }
    }
  }

  Future<void> _delete() async {
    final existing = _existing;
    final session = ref.read(sessionControllerProvider);
    if (existing == null || session == null || _saving) return;
    final strings = ref.read(stringsProvider);
    final confirmed = await ConfirmationDialog.show(
      context,
      title: strings.deleteExpense,
      message: strings.deleteExpenseConfirm,
      confirmLabel: strings.deleteExpense,
      cancelLabel: strings.cancel,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    _saving = true;
    try {
      await ref.read(actualExpenseRepositoryProvider).delete(
            actor: session,
            expenseId: existing.id,
          );
      ref.read(householdEpochProvider.notifier).bump();
      if (!mounted) return;
      context.pop();
    } on AppException catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final store = ref.watch(mockStoreProvider);
    if (_editing && !_started) {
      _started = true;
      Future.microtask(_load);
    } else if (!_editing && !_optionsStarted) {
      _optionsStarted = true;
      Future.microtask(_refreshOptions);
    }
    final date = _date ?? dateOnly(store.today());
    final currency = store.activeProfile.currencyCode;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(_editing ? strings.editExpense : strings.addActualExpense),
      ),
      body: _loading
          ? Center(child: Text(strings.loading))
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              children: [
                Text(
                  strings.actualSpentCaption,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppTextField(
                        key: AddExpenseScreen.titleKey,
                        controller: _title,
                        label: strings.expenseTitle,
                      ),
                      const SizedBox(height: 14),
                      AppTextField(
                        key: AddExpenseScreen.amountKey,
                        controller: _amount,
                        label: strings.amount,
                        keyboardType: TextInputType.number,
                        prefixText: 'Rs ',
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<ExpenseCategory>(
                        key: AddExpenseScreen.categoryKey,
                        initialValue: _category,
                        decoration: InputDecoration(labelText: strings.category),
                        items: [
                          for (final category in ExpenseCategory.values)
                            DropdownMenuItem(
                              value: category,
                              child: Text(strings.categoryLabel(category)),
                            ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => _category = value);
                        },
                      ),
                      const SizedBox(height: 8),
                      InkWell(
                        key: AddExpenseScreen.dateKey,
                        onTap: _pickDate,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(strings.expenseDate,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall),
                                    const SizedBox(height: 4),
                                    Text(formatDayMonthYear(date),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium),
                                  ],
                                ),
                              ),
                              const Icon(Icons.calendar_today_outlined,
                                  color: AppColors.navy),
                            ],
                          ),
                        ),
                      ),
                      DropdownButtonFormField<ExpensePaymentMethod>(
                        key: ValueKey(_method),
                        initialValue: _method,
                        decoration: InputDecoration(labelText: strings.paymentMethod),
                        items: [
                          for (final method in ExpensePaymentMethod.values)
                            DropdownMenuItem(
                              value: method,
                              child: Text(_methodLabel(strings, method)),
                            ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() => _method = value);
                        },
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String?>(
                        key: AddExpenseScreen.allocationKey,
                        initialValue: _allocationId,
                        decoration:
                            InputDecoration(labelText: strings.linkAllocation),
                        items: [
                          DropdownMenuItem(
                            value: null,
                            child: Text(strings.noLink),
                          ),
                          for (final choice in _allocations)
                            DropdownMenuItem(
                              value: choice.id,
                              child: Text(
                                  '${choice.label} · ${formatPkr(choice.reserved)}'),
                            ),
                        ],
                        onChanged: (value) => setState(() {
                          _allocationId = value;
                          if (value != null) _scheduledId = null;
                        }),
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String?>(
                        key: AddExpenseScreen.installmentKey,
                        initialValue: _scheduledId,
                        decoration:
                            InputDecoration(labelText: strings.linkInstallment),
                        items: [
                          DropdownMenuItem(
                            value: null,
                            child: Text(strings.noLink),
                          ),
                          for (final choice in _installments)
                            DropdownMenuItem(
                              value: choice.id,
                              child: Text(
                                  '${choice.label} · ${formatPkr(choice.reserved)}'),
                            ),
                        ],
                        onChanged: (value) => setState(() {
                          _scheduledId = value;
                          if (value != null) _allocationId = null;
                        }),
                      ),
                      if (_selectedLink != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          strings.reservedAmount(
                              formatPkr(_selectedLink!.reserved)),
                          key: const Key('expense-reserved'),
                        ),
                        Text(
                          _remaining >= 0
                              ? strings.remainingAmount(formatPkr(_remaining))
                              : strings.excessAmount(formatPkr(-_remaining)),
                          key: const Key('expense-remaining'),
                        ),
                      ],
                      const SizedBox(height: 14),
                      AppTextField(
                        key: AddExpenseScreen.descriptionKey,
                        controller: _description,
                        label: strings.expenseDescription,
                        maxLines: 3,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        currency,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: AppColors.emeraldDark,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ],
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: AppColors.danger)),
                ],
                const SizedBox(height: 16),
                PrimaryButton(
                  key: AddExpenseScreen.saveKey,
                  label: strings.saveExpense,
                  loading: _saving,
                  onPressed: _save,
                ),
                const SizedBox(height: 10),
                SecondaryButton(
                  key: AddExpenseScreen.cancelKey,
                  label: strings.cancel,
                  onPressed: _saving ? null : () => context.pop(),
                ),
                if (_existing != null) ...[
                  const SizedBox(height: 10),
                  SecondaryButton(
                    key: AddExpenseScreen.deleteKey,
                    label: strings.deleteExpense,
                    onPressed: _saving ? null : _delete,
                  ),
                ],
              ],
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
