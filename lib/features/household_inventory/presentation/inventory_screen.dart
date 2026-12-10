import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/household_inventory/presentation/inventory_controller.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class InventoryScreen extends ConsumerWidget {
  const InventoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final canManage =
        ref.watch(sessionControllerProvider)?.permissions.canManageInventory ??
            false;
    final inventory = ref.watch(inventoryControllerProvider);
    return Scaffold(
      appBar: AppBar(title: Text(strings.inventory)),
      body: inventory.when(
        loading: () => LoadingView(message: strings.loading),
        error: (error, _) => ErrorState(
          title: strings.errorTitle,
          message: error.toString(),
          retryLabel: strings.retry,
          onRetry: () => ref.invalidate(inventoryControllerProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return EmptyState(
                title: strings.emptyInventory,
                message: strings.emptyInventoryBody);
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              for (final item in items) ...[
                AppCard(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.name,
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 4),
                            Text(
                              '${item.quantity} ${item.unit} · ${strings.categoryLabel(item.category)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (item.lowStock)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: AppColors.warningTint,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            strings.lowStock,
                            style: const TextStyle(
                                color: AppColors.warning,
                                fontWeight: FontWeight.w600,
                                fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (canManage) ...[
                const SizedBox(height: 8),
                PrimaryButton(
                  label: strings.addItem,
                  icon: Icons.add_rounded,
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    useRootNavigator: true,
                    isScrollControlled: true,
                    backgroundColor: Colors.white,
                    shape: const RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(24)),
                    ),
                    builder: (context) => const _AddItemSheet(),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _AddItemSheet extends ConsumerStatefulWidget {
  const _AddItemSheet();

  @override
  ConsumerState<_AddItemSheet> createState() => _AddItemSheetState();
}

class _AddItemSheetState extends ConsumerState<_AddItemSheet> {
  final _name = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  final _unit = TextEditingController();
  final ExpenseCategory _category = ExpenseCategory.groceries;
  bool _lowStock = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _unit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final strings = ref.read(stringsProvider);
    final quantity = parseAmount(_quantity.text);
    if (_name.text.trim().isEmpty ||
        _unit.text.trim().isEmpty ||
        quantity == null) {
      setState(() => _error = strings.requiredField);
      return;
    }
    try {
      await ref.read(inventoryControllerProvider.notifier).add(
            name: _name.text,
            quantity: quantity,
            unit: _unit.text,
            category: _category,
            lowStock: _lowStock,
          );
      if (mounted) Navigator.of(context).pop();
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    return Padding(
      padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTextField(controller: _name, label: strings.itemName),
          const SizedBox(height: 12),
          AppTextField(
              controller: _quantity,
              label: strings.quantity,
              keyboardType: TextInputType.number),
          const SizedBox(height: 12),
          AppTextField(controller: _unit, label: strings.unit),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _lowStock,
            title: Text(strings.lowStock),
            onChanged: (value) => setState(() => _lowStock = value),
          ),
          if (_error != null)
            Text(_error!, style: const TextStyle(color: AppColors.danger)),
          PrimaryButton(label: strings.save, onPressed: _save),
        ],
      ),
    );
  }
}
