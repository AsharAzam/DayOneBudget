import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/secondary_button.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/salary_planner/data/actual_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class PurchaseDetailScreen extends ConsumerStatefulWidget {
  const PurchaseDetailScreen({required this.expenseId, super.key});

  final String expenseId;

  @override
  ConsumerState<PurchaseDetailScreen> createState() =>
      _PurchaseDetailScreenState();
}

class _PurchaseDetailScreenState extends ConsumerState<PurchaseDetailScreen> {
  PurchaseView? _purchase;
  Object? _error;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_load);
  }

  Future<void> _load() async {
    final session = ref.read(sessionControllerProvider);
    if (session == null) return;
    try {
      final purchase = await ref.read(actualExpenseRepositoryProvider).purchase(
            actor: session,
            expenseId: widget.expenseId,
          );
      if (!mounted) return;
      setState(() {
        _purchase = purchase;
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

  Future<void> _delete(PurchaseView purchase) async {
    final session = ref.read(sessionControllerProvider);
    if (session == null) return;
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
    try {
      await ref.read(actualExpenseRepositoryProvider).delete(
            actor: session,
            expenseId: purchase.expense.id,
          );
      ref.read(householdEpochProvider.notifier).bump();
      if (mounted) context.pop();
    } on AppException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final session = ref.watch(sessionControllerProvider);
    final canEdit = session?.permissions.canManageExpenses ?? false;
    final purchase = _purchase;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(strings.purchaseDetails)),
      body: _loading
          ? LoadingView(message: strings.loading)
          : _error != null || purchase == null
              ? ErrorState(
                  title: strings.errorTitle,
                  message: _error?.toString() ?? strings.errorTitle,
                  retryLabel: strings.retry,
                  onRetry: () {
                    setState(() {
                      _loading = true;
                      _error = null;
                    });
                    _load();
                  },
                )
              : ListView(
                  key: const Key('purchase-detail'),
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                  children: [
                    Text(purchase.expense.title,
                        style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    Text(
                      formatPkr(purchase.expense.amount),
                      key: const Key('purchase-detail-amount'),
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            color: AppColors.emeraldDark,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(purchase.expense.currencyCode,
                        style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: 16),
                    _Line(strings.category, strings.categoryLabel(purchase.expense.category)),
                    _Line(strings.expenseDate, formatDayMonthYear(purchase.expense.expenseDate)),
                    _Line(strings.paymentMethod, _method(strings, purchase.expense.paymentMethod)),
                    _Line(strings.createdBy, purchase.memberName),
                    if (purchase.allocationLabel != null)
                      _Line(strings.linkAllocation, purchase.allocationLabel!),
                    if (purchase.installmentLabel != null)
                      _Line(strings.linkInstallment, purchase.installmentLabel!),
                    if (purchase.requestLabel != null)
                      _Line(strings.linkedRequest, purchase.requestLabel!),
                    if (purchase.settlement.reserved != null)
                      _Line(
                        strings.reconciliationAdjustment,
                        '${strings.reservedAmount(formatPkr(purchase.settlement.reserved!))} · ${purchase.settlement.released > 0 ? strings.releasedAmount(formatPkr(purchase.settlement.released)) : strings.excessAmount(formatPkr(purchase.settlement.excess))}',
                        lineKey: const Key('purchase-detail-adjustment'),
                      ),
                    if (purchase.expense.description != null) ...[
                      const SizedBox(height: 8),
                      Text(purchase.expense.description!),
                    ],
                    if (canEdit) ...[
                      const SizedBox(height: 20),
                      SecondaryButton(
                        key: const Key('purchase-edit'),
                        label: strings.editExpense,
                        onPressed: () => context.push(
                          '${RoutePaths.expenseHistory}/${purchase.expense.id}',
                        ),
                      ),
                      const SizedBox(height: 10),
                      SecondaryButton(
                        key: const Key('purchase-delete'),
                        label: strings.deleteExpense,
                        onPressed: () => _delete(purchase),
                      ),
                    ],
                  ],
                ),
    );
  }

  String _method(AppStrings strings, ExpensePaymentMethod method) {
    return switch (method) {
      ExpensePaymentMethod.cash => strings.cashPayment,
      ExpensePaymentMethod.bank => strings.bankTransfer,
      ExpensePaymentMethod.card => strings.cardPayment,
      ExpensePaymentMethod.other => strings.otherMethod,
    };
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.lineKey});

  final String label;
  final String value;
  final Key? lineKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(label, style: Theme.of(context).textTheme.bodySmall)),
          Text(value, key: lineKey, style: Theme.of(context).textTheme.titleSmall),
        ],
      ),
    );
  }
}
