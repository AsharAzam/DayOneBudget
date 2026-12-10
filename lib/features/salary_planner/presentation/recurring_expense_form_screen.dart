import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class RecurringExpenseFormScreen extends ConsumerStatefulWidget {
  const RecurringExpenseFormScreen({this.templateId, super.key});

  final String? templateId;

  static const titleKey = Key('recurring-title');
  static const amountKey = Key('recurring-amount');
  static const categoryKey = Key('recurring-category');
  static const startKey = Key('recurring-start');
  static const anchorKey = Key('recurring-anchor');
  static const dueDayKey = Key('recurring-due-day');
  static const endKey = Key('recurring-end');
  static const noteKey = Key('recurring-note');
  static const saveKey = Key('recurring-save');
  static const errorKey = Key('recurring-form-error');

  @override
  ConsumerState<RecurringExpenseFormScreen> createState() =>
      _RecurringExpenseFormScreenState();
}

class _RecurringExpenseFormScreenState
    extends ConsumerState<RecurringExpenseFormScreen> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  ExpenseCategory _category = ExpenseCategory.groceries;
  RecurrenceFrequency _frequency = RecurrenceFrequency.monthly;
  DateTime? _start;
  DateTime? _anchor;
  DateTime? _end;
  int _dueDay = 1;
  String? _error;
  var _saving = false;
  var _loaded = false;

  bool get _editing => widget.templateId != null;

  @override
  void initState() {
    super.initState();
    final today = dateOnly(DateTime.now());
    _start = today;
    _anchor = today;
    _dueDay = today.day;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded || widget.templateId == null) return;
    _loaded = true;
    final template = _stored();
    if (template == null) {
      _error = 'That recurring expense was not found.';
      return;
    }
    _title.text = template.name;
    _amount.text = template.defaultAmount.round().toString();
    _note.text = template.note;
    _category = template.category;
    _frequency = template.frequency;
    _start = template.effectiveFrom ?? _start;
    _anchor = template.anchorDate ?? _start;
    _end = template.effectiveUntil;
    _dueDay = template.dueDay ?? _start!.day;
  }

  RecurringExpenseTemplate? _stored() {
    final id = widget.templateId;
    if (id == null) return null;
    for (final template in ref.read(mockStoreProvider).activeLedger.templates) {
      if (template.id == id && !template.archived) return template;
    }
    return null;
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final currency =
        ref.watch(mockStoreProvider).activeProfile.currencyCode;
    final monthly = _frequency == RecurrenceFrequency.monthly;
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Edit recurring expense' : 'Add recurring expense'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Text('Amount stays in $currency. No conversion is applied.',
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          AppTextField(
            key: RecurringExpenseFormScreen.titleKey,
            controller: _title,
            label: 'Expense title',
          ),
          const SizedBox(height: 12),
          AppTextField(
            key: RecurringExpenseFormScreen.amountKey,
            controller: _amount,
            label: strings.amount,
            keyboardType: TextInputType.number,
            prefixText: currency.toUpperCase() == 'PKR' ? 'Rs ' : '$currency ',
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<ExpenseCategory>(
            key: ValueKey('recurring-category-$_category'),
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
          const SizedBox(height: 16),
          Text('Frequency', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final frequency in RecurrenceFrequency.values)
                ChoiceChip(
                  key: Key('recurring-frequency-${frequency.name}'),
                  label: Text(recurrenceFrequencyLabel(frequency)),
                  selected: _frequency == frequency,
                  onSelected: (_) => setState(() => _frequency = frequency),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _DateField(
            fieldKey: RecurringExpenseFormScreen.startKey,
            label: 'Start date',
            value: _start,
            onPick: (value) => setState(() {
              _start = value;
              _anchor ??= value;
              _dueDay = value.day;
            }),
          ),
          if (monthly) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              key: ValueKey('recurring-due-$_dueDay'),
              initialValue: _dueDay,
              decoration: const InputDecoration(
                labelText: 'Due day',
                helperText: 'The day each month this bill is due.',
              ),
              items: [
                for (var day = 1; day <= 31; day++)
                  DropdownMenuItem(value: day, child: Text('$day')),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() => _dueDay = value);
              },
            ),
          ] else ...[
            const SizedBox(height: 12),
            _DateField(
              fieldKey: RecurringExpenseFormScreen.anchorKey,
              label: 'Anchor date',
              value: _anchor,
              help: 'The first due date. Later bills repeat from here.',
              onPick: (value) => setState(() => _anchor = value),
            ),
          ],
          const SizedBox(height: 12),
          _DateField(
            fieldKey: RecurringExpenseFormScreen.endKey,
            label: 'End date',
            value: _end,
            help: 'Optional. No occurrence is created on or after this date.',
            onPick: (value) => setState(() => _end = value),
            onClear: _end == null ? null : () => setState(() => _end = null),
          ),
          const SizedBox(height: 12),
          AppTextField(
            key: RecurringExpenseFormScreen.noteKey,
            controller: _note,
            label: 'Notes',
            maxLines: 3,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!,
                key: RecurringExpenseFormScreen.errorKey,
                style: const TextStyle(color: AppColors.danger)),
          ],
          const SizedBox(height: 20),
          PrimaryButton(
            key: RecurringExpenseFormScreen.saveKey,
            label: _editing ? 'Save changes' : 'Add Expense',
            loading: _saving,
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }

  void _save() {
    if (_saving) return;
    final issue = _issue();
    if (issue != null) {
      setState(() => _error = issue);
      return;
    }
    final session = ref.read(sessionControllerProvider);
    if (session == null) return;
    final amount = wholeRupees(_amount.text)!;
    final start = _start!;
    setState(() {
      _saving = true;
      _error = null;
    });
    final repo = ref.read(recurringExpenseRepositoryProvider);
    final future = _editing
        ? repo.update(
            actor: session,
            templateId: widget.templateId!,
            name: _title.text,
            amount: amount,
            category: _category,
            frequency: _frequency,
            startDate: start,
            dueDay: _dueDay,
            anchorDate: _anchor,
            endDate: _end,
            note: _note.text,
          )
        : repo.create(
            actor: session,
            name: _title.text,
            amount: amount,
            category: _category,
            frequency: _frequency,
            startDate: start,
            dueDay: _dueDay,
            anchorDate: _anchor,
            endDate: _end,
            note: _note.text,
          );
    future.then<void>((_) {
      if (!mounted) return;
      ref.read(householdEpochProvider.notifier).bump();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_editing
              ? 'Recurring expense updated.'
              : 'Recurring expense saved.'),
        ),
      );
      context.pop();
    }).catchError((Object error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error is AppException
            ? error.message
            : 'The recurring expense could not be saved.';
      });
    });
  }

  String? _issue() {
    if (_title.text.trim().isEmpty) return 'Enter an expense title.';
    final amount = wholeRupees(_amount.text);
    if (amount == null || amount <= 0) {
      return 'Enter an amount greater than zero.';
    }
    if (_start == null) return 'Choose a start date.';
    if (_end != null && _end!.isBefore(dateOnly(_start!))) {
      return 'The end date cannot be earlier than the start date.';
    }
    return null;
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.onPick,
    this.help,
    this.onClear,
  });

  final Key fieldKey;
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onPick;
  final String? help;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton(
          key: fieldKey,
          onPressed: () {
            final today = dateOnly(DateTime.now());
            showDatePicker(
              context: context,
              initialDate: value ?? today,
              firstDate: DateTime(2000),
              lastDate: DateTime(today.year + 10, today.month, today.day),
            ).then((picked) {
              if (picked == null) return;
              onPick(dateOnly(picked));
            });
          },
          child: Text(
            value == null ? label : '$label · ${formatDayMonthYear(value!)}',
          ),
        ),
        if (help != null)
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Text(help!, style: Theme.of(context).textTheme.bodySmall),
          ),
        if (onClear != null)
          TextButton(onPressed: onClear, child: const Text('Clear end date')),
      ],
    );
  }
}
