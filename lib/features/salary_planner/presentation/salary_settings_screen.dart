import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_schedule_preview.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

final salaryConfiguredProvider = Provider<bool>((ref) {
  ref.watch(householdEpochProvider);
  final config = ref.watch(appConfigProvider);
  if (!config.useMockData) return true;
  final session = ref.watch(sessionControllerProvider);
  final store = ref.watch(mockStoreProvider);
  final id = session?.member.householdId ?? store.household.id;
  return store.profileFor(id).salaryConfigured;
});

class SalarySettingsScreen extends ConsumerStatefulWidget {
  const SalarySettingsScreen({super.key});

  static const amountKey = Key('salary-settings-amount');
  static const dayKey = Key('salary-settings-day');
  static const saveKey = Key('salary-settings-save');
  static const anchorKey = Key('salary-settings-anchor');
  static const effectiveKey = Key('salary-settings-effective');
  static const currencyKey = Key('salary-settings-currency');
  static const errorKey = Key('salary-settings-error');

  static Key frequencyKey(SalaryFrequency frequency) =>
      Key('salary-frequency-${frequency.name}');

  @override
  ConsumerState<SalarySettingsScreen> createState() =>
      _SalarySettingsScreenState();
}

class _SalarySettingsScreenState extends ConsumerState<SalarySettingsScreen> {
  final _amount = TextEditingController();
  final _currency = TextEditingController();
  int? _day;
  String? _memberId;
  SalaryFrequency _frequency = SalaryFrequency.monthly;
  DateTime? _anchor;
  DateTime? _effective;
  var _saving = false;
  var _busy = false;
  String? _error;
  String? _loadedFor;

  @override
  void dispose() {
    _amount.dispose();
    _currency.dispose();
    super.dispose();
  }

  void _load(HouseholdProfile profile, String memberId, DateTime today) {
    final key = '${profile.id}:$memberId';
    if (_loadedFor != null && _loadedFor!.startsWith('${profile.id}:')) return;
    _loadedFor = key;
    _applyEarner(profile, memberId, today);
  }

  void _applyEarner(HouseholdProfile profile, String memberId, DateTime today) {
    _memberId = memberId;
    EarnerSalaryConfig? config;
    for (final earner in profile.earners) {
      if (earner.memberId == memberId) config = earner;
    }
    final amount = config?.expectedAmount;
    _amount.text = amount == null ? '' : '$amount';
    _day = config?.salaryDay;
    _frequency = config?.frequency ?? SalaryFrequency.monthly;
    _anchor = config?.anchorDate == null ? null : dateOnly(config!.anchorDate!);
    _effective = dateOnly(today);
    _currency.text = profile.currencyCode;
  }

  String _issueMessage(SalaryDraftIssue issue, AppStrings strings) {
    switch (issue) {
      case SalaryDraftIssue.amount:
        return strings.amountRequired;
      case SalaryDraftIssue.salaryDay:
        return strings.salaryDayRequired;
      case SalaryDraftIssue.anchor:
        return strings.chooseAnchorDate;
      case SalaryDraftIssue.effective:
        return strings.chooseEffectiveDate;
      case SalaryDraftIssue.currency:
        return strings.currencyMustMatch;
    }
  }

  Future<void> _pickDate({required bool anchor}) async {
    final store = ref.read(mockStoreProvider);
    final today = dateOnly(store.today());
    final initial = anchor ? (_anchor ?? today) : (_effective ?? today);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(today.year + 10, today.month, today.day),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (anchor) {
        _anchor = dateOnly(picked);
      } else {
        _effective = dateOnly(picked);
      }
      _error = null;
    });
  }

  Future<SalarySchedulePreview> _preview(
    HouseholdProfile profile,
    AppSession session,
    int amount,
  ) async {
    final memberId = _memberId!;
    final salary = ref.read(independentSalaryRepositoryProvider);
    final salaryDay = _frequency == SalaryFrequency.monthly
        ? _day!
        : _anchor!.day;
    final anchor = _frequency == SalaryFrequency.monthly ? null : _anchor;
    final exists = profile.earners.any((item) => item.memberId == memberId);
    if (exists) {
      return salary.previewSalaryChange(
        actor: session,
        memberId: memberId,
        amount: amount,
        salaryDay: salaryDay,
        effectiveFrom: _effective!,
        frequency: _frequency,
        anchorDate: anchor,
      );
    }
    final store = ref.read(mockStoreProvider);
    final current = await salary.cycleOn(
      actor: session,
      earnerId: memberId,
      date: store.today(),
    );
    final name = store.findMember(memberId)?.name ?? memberId;
    final today = dateOnly(ref.read(mockStoreProvider).today());
    final pending = SalaryRevision(
      id: 'preview',
      householdId: profile.id,
      memberId: memberId,
      amount: amount,
      salaryDay: salaryDay,
      currencyCode: profile.currencyCode,
      frequency: _frequency,
      effectiveFrom: dateOnly(_effective!),
      createdAt: today,
      anchorDate: anchor,
    );
    return projectSalarySchedule(
      householdId: profile.id,
      profile: EarnerSalaryConfig(
        memberId: memberId,
        earnerName: name,
        currencyCode: profile.currencyCode,
        expectedAmount: amount,
        salaryDay: salaryDay,
        frequency: _frequency,
        anchorDate: anchor,
      ),
      stored: const [],
      revisions: const [],
      pending: pending,
      today: today,
      currentCycle: current,
    );
  }

  Future<void> _save(HouseholdProfile profile, bool canEdit) async {
    if (_saving || _busy || !canEdit) return;
    final strings = ref.read(stringsProvider);
    final session = ref.read(sessionControllerProvider);
    final memberId = _memberId;
    if (session == null || memberId == null) return;
    final today = dateOnly(ref.read(mockStoreProvider).today());
    final issue = salaryDraftIssue(
      amount: wholeRupees(_amount.text),
      frequency: _frequency,
      salaryDay: _day,
      anchor: _anchor,
      effective: _effective,
      currency: _currency.text,
      householdCurrency: profile.currencyCode,
      today: today,
    );
    if (issue != null) {
      setState(() => _error = _issueMessage(issue, strings));
      return;
    }
    final amount = wholeRupees(_amount.text)!;
    _busy = true;
    try {
      final preview = await _preview(profile, session, amount);
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => SalarySchedulePreviewDialog(
          preview: preview,
          strings: strings,
        ),
      );
      if (confirmed != true || !mounted) return;
      setState(() {
        _saving = true;
        _error = null;
      });
      final salaryDay = _frequency == SalaryFrequency.monthly
          ? _day!
          : _anchor!.day;
      final exists = profile.earners.any((item) => item.memberId == memberId);
      if (!exists) {
        await ref.read(salarySettingsRepositoryProvider).addEarnerSalary(
              actor: session,
              memberId: memberId,
              amount: amount,
              salaryDay: salaryDay,
            );
      }
      await ref.read(independentSalaryRepositoryProvider).scheduleSalaryChange(
            actor: session,
            memberId: memberId,
            amount: amount,
            salaryDay: salaryDay,
            effectiveFrom: _effective!,
            frequency: _frequency,
            anchorDate: _frequency == SalaryFrequency.monthly ? null : _anchor,
          );
      ref.read(householdEpochProvider.notifier).bump();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.salarySettingsSaved)),
      );
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      _busy = false;
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final session = ref.watch(sessionControllerProvider);
    ref.watch(householdEpochProvider);
    final store = ref.watch(mockStoreProvider);
    final profile = store.profileFor(
      session?.member.householdId ?? store.household.id,
    );
    final canEdit = session != null && PermissionPolicy.canConfirmSalary(session);
    if (session != null) _load(profile, session.member.id, store.today());
    final others = store.members.where((member) {
      return member.householdId == profile.id &&
          member.role == AppRole.earner &&
          !profile.earners.any((item) => item.memberId == member.id);
    }).toList();
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(strings.salarySettings)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        children: [
          Text(
            profile.salaryConfigured
                ? strings.setupComplete
                : strings.setupIncomplete,
            style: TextStyle(
              color: profile.salaryConfigured
                  ? AppColors.emeraldDark
                  : AppColors.warning,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            strings.primaryCycleNote,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          for (final earner in profile.earners) ...[
            Text(
              earner.earnerName,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              _earnerLine(earner, strings),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (canEdit && earner.isConfigured)
              SwitchListTile(
                key: Key('earner-active-${earner.memberId}'),
                contentPadding: EdgeInsets.zero,
                title: Text(strings.activeEarner),
                value: earner.active,
                onChanged: (value) async {
                  final current = ref.read(sessionControllerProvider);
                  if (current == null) return;
                  await ref.read(salarySettingsRepositoryProvider).setEarnerActive(
                        actor: current,
                        memberId: earner.memberId,
                        active: value,
                      );
                  ref.read(householdEpochProvider.notifier).bump();
                },
              ),
            const SizedBox(height: 8),
          ],
          if (canEdit) ...[
            const SizedBox(height: 8),
            if (others.isNotEmpty)
              DropdownButtonFormField<String>(
                initialValue: _memberId,
                decoration: InputDecoration(labelText: strings.earnerName),
                items: [
                  for (final earner in profile.earners)
                    DropdownMenuItem(
                      value: earner.memberId,
                      child: Text(earner.earnerName),
                    ),
                  for (final member in others)
                    DropdownMenuItem(
                      value: member.id,
                      child: Text(member.name),
                    ),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    _applyEarner(profile, value, store.today());
                    _error = null;
                  });
                },
              ),
            const SizedBox(height: 16),
            Text(
              strings.salaryFrequency,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 640;
                final cards = [
                  for (final frequency in SalaryFrequency.values)
                    _FrequencyCard(
                      key: SalarySettingsScreen.frequencyKey(frequency),
                      label: salaryFrequencyLabel(frequency),
                      hint: switch (frequency) {
                        SalaryFrequency.monthly => strings.monthlyFrequencyHint,
                        SalaryFrequency.weekly => strings.weeklyFrequencyHint,
                        SalaryFrequency.biweekly =>
                          strings.biweeklyFrequencyHint,
                      },
                      selected: _frequency == frequency,
                      onTap: () => setState(() {
                        _frequency = frequency;
                        _error = null;
                      }),
                    ),
                ];
                if (!wide) {
                  return Column(children: cards);
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final card in cards)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: card,
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            AppTextField(
              key: SalarySettingsScreen.amountKey,
              controller: _amount,
              label: strings.expectedSalary,
              keyboardType: TextInputType.number,
              prefixText: 'Rs ',
            ),
            const SizedBox(height: 12),
            if (_frequency == SalaryFrequency.monthly)
              KeyedSubtree(
                key: ValueKey('salary-day-$_memberId-$_day'),
                child: DropdownButtonFormField<int>(
                  key: SalarySettingsScreen.dayKey,
                  initialValue: _day,
                  decoration: InputDecoration(
                    labelText: strings.salaryDayLabel,
                    helperText: strings.salaryDayHelp,
                  ),
                  items: [
                    for (var day = 1; day <= 31; day++)
                      DropdownMenuItem(value: day, child: Text('$day')),
                  ],
                  onChanged: (value) => setState(() {
                    _day = value;
                    _error = null;
                  }),
                ),
              )
            else
              _DateField(
                fieldKey: SalarySettingsScreen.anchorKey,
                label: strings.anchorDate,
                help: strings.anchorDateHelp,
                value: _anchor == null
                    ? strings.chooseAnchorDate
                    : formatDayMonthYear(_anchor!),
                onTap: () => _pickDate(anchor: true),
              ),
            const SizedBox(height: 12),
            _DateField(
              fieldKey: SalarySettingsScreen.effectiveKey,
              label: strings.effectiveDate,
              help: strings.effectiveDateHelp,
              value: _effective == null
                  ? strings.chooseEffectiveDate
                  : formatDayMonthYear(_effective!),
              onTap: () => _pickDate(anchor: false),
            ),
            const SizedBox(height: 12),
            AppTextField(
              key: SalarySettingsScreen.currencyKey,
              controller: _currency,
              label: strings.salaryCurrency,
            ),
            const SizedBox(height: 4),
            Text(
              '${strings.householdCurrencyHelp} ${profile.currencyCode}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                key: SalarySettingsScreen.errorKey,
                style: const TextStyle(color: AppColors.danger),
              ),
            ],
            const SizedBox(height: 16),
            PrimaryButton(
              key: SalarySettingsScreen.saveKey,
              label: profile.earners.any((item) => item.memberId == _memberId)
                  ? strings.save
                  : strings.addEarnerSalary,
              loading: _saving,
              onPressed: () => _save(profile, canEdit),
            ),
          ],
        ],
      ),
    );
  }

  String _earnerLine(EarnerSalaryConfig earner, AppStrings strings) {
    if (!earner.isConfigured) return strings.setupIncomplete;
    final amount = formatPkr(earner.expectedAmount!);
    final frequency = salaryFrequencyLabel(earner.frequency);
    final inactive = earner.active ? '' : ' · ${strings.inactiveEarner}';
    if (earner.frequency == SalaryFrequency.monthly) {
      return '$amount · $frequency · ${strings.salaryDayLabel} ${earner.salaryDay}$inactive';
    }
    final anchor = earner.anchorDate == null
        ? ''
        : ' · ${formatDayMonthYear(earner.anchorDate!)}';
    return '$amount · $frequency$anchor$inactive';
  }
}

class _FrequencyCard extends StatelessWidget {
  const _FrequencyCard({
    required this.label,
    required this.hint,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final String hint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? scheme.primaryContainer : scheme.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? scheme.primary : scheme.outlineVariant,
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: Theme.of(context).textTheme.titleSmall),
                      const SizedBox(height: 2),
                      Text(hint, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.fieldKey,
    required this.label,
    required this.help,
    required this.value,
    required this.onTap,
  });

  final Key fieldKey;
  final String label;
  final String help;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: fieldKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(Icons.calendar_month_outlined, color: scheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 2),
                    Text(value, style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(help, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SalarySchedulePreviewDialog extends StatelessWidget {
  const SalarySchedulePreviewDialog({
    required this.preview,
    required this.strings,
    super.key,
  });

  final SalarySchedulePreview preview;
  final AppStrings strings;

  static const previewKey = Key('salary-preview');
  static const confirmKey = Key('salary-preview-confirm');
  static const cancelKey = Key('salary-preview-cancel');
  static const noteKey = Key('salary-preview-note');
  static const nextKey = Key('salary-preview-next');
  static const currentKey = Key('salary-preview-current');
  static const focusKey = Key('salary-preview-focus');

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final currentDates = preview.currentUnrecorded
        ? strings.salaryCycleNotRecorded
        : strings.cycleRange(
            formatDayMonthYear(preview.currentStart),
            formatDayMonthYear(preview.currentEnd),
          );
    final currentAmount = preview.currentExpected == null
        ? strings.salaryCycleNotRecorded
        : formatPkr(preview.currentExpected!);
    final nextDates = strings.cycleRange(
      formatDayMonthYear(preview.nextStart),
      formatDayMonthYear(preview.nextEnd),
    );
    final anchorOrDay = preview.newFrequency == SalaryFrequency.monthly
        ? '${strings.salaryDayLabel} ${preview.salaryDay}'
        : '${strings.anchorDate} ${formatDayMonthYear(preview.anchorDate!)}';
    return AlertDialog(
      key: previewKey,
      backgroundColor: scheme.surface,
      title: Text(strings.confirmSalaryChangeTitle),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              strings.currentSchedule,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            _PreviewLine(
              lineKey: currentKey,
              label: salaryFrequencyLabel(preview.currentFrequency),
              value: '$currentDates · $currentAmount',
            ),
            const SizedBox(height: 12),
            Text(
              strings.newSchedule,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            _PreviewLine(
              label: strings.salaryFrequency,
              value: salaryFrequencyLabel(preview.newFrequency),
            ),
            _PreviewLine(label: anchorOrDay, value: formatPkr(preview.newAmount)),
            _PreviewLine(
              label: strings.effectiveDate,
              value: formatDayMonthYear(preview.effectiveFrom),
            ),
            if (preview.focusDiffersFromNext)
              _PreviewLine(
                lineKey: focusKey,
                label: strings.salaryOnEffectiveDate,
                value: strings.cycleRange(
                  formatDayMonthYear(preview.focusStart),
                  formatDayMonthYear(preview.focusEnd),
                ),
              ),
            _PreviewLine(
              lineKey: nextKey,
              label: strings.nextCycleLabel,
              value: nextDates,
            ),
            const SizedBox(height: 8),
            Text(
              describeSalarySchedule(strings, preview),
              key: noteKey,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface,
                  ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: cancelKey,
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(strings.cancel),
        ),
        FilledButton(
          key: confirmKey,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(strings.confirm),
        ),
      ],
    );
  }
}

class _PreviewLine extends StatelessWidget {
  const _PreviewLine({
    required this.label,
    required this.value,
    this.lineKey,
  });

  final String label;
  final String value;
  final Key? lineKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      key: lineKey,
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
          ),
          Text(value, style: Theme.of(context).textTheme.titleSmall),
        ],
      ),
    );
  }
}

String describeSalarySchedule(AppStrings strings, SalarySchedulePreview preview) {
  final notes = <String>[strings.frozenCyclesStay];
  final next = strings.cycleRange(
    formatDayMonthYear(preview.nextStart),
    formatDayMonthYear(preview.nextEnd),
  );
  final sameCycle = dateOnly(preview.currentStart) == dateOnly(preview.focusStart) &&
      dateOnly(preview.currentEnd) == dateOnly(preview.focusEnd);
  if (preview.appliesOnFollowingCycle &&
      !preview.currentUnrecorded &&
      (preview.focusRecorded || sameCycle)) {
    notes.add(
      strings.salaryChangeInsideCycle(
        formatDayMonthYear(preview.focusStart),
        formatDayMonthYear(preview.nextStart),
      ),
    );
  }
  if (preview.newFrequency == SalaryFrequency.monthly) {
    if (preview.recordedFixesBoundary) {
      notes.add(
        strings.salaryDayContinues(
          preview.salaryDay,
          formatDayMonthYear(preview.nextStart),
          formatDayMonthYear(preview.nextEnd),
        ),
      );
    } else {
      notes.add(strings.salaryDaySetsCycle(preview.salaryDay, next));
    }
  } else {
    final anchor = formatDayMonthYear(preview.anchorDate!);
    final days = preview.newFrequency == SalaryFrequency.weekly ? 7 : 14;
    if (preview.recordedFixesBoundary && !preview.anchorCanApplyNow) {
      notes.add(strings.salaryAnchorDeferred(
        anchor,
        formatDayMonthYear(preview.nextStart),
        days,
      ));
    } else if (preview.recordedFixesBoundary) {
      notes.add(strings.salaryAnchorMatchesRecorded(anchor, days));
    } else {
      notes.add(strings.salaryAnchorApplies(anchor, days, next));
    }
  }
  return notes.join(' ');
}
