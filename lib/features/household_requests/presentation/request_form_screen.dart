import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/household_requests/presentation/request_fields.dart';
import 'package:day_one_budget/features/household_requests/presentation/requests_controller.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class RequestFormScreen extends ConsumerStatefulWidget {
  const RequestFormScreen({super.key});

  @override
  ConsumerState<RequestFormScreen> createState() => _RequestFormScreenState();
}

class _RequestFormScreenState extends ConsumerState<RequestFormScreen> {
  final _name = TextEditingController();
  final _price = TextEditingController();
  final _note = TextEditingController();
  ExpenseCategory _category = ExpenseCategory.groceries;
  RequestPriority _priority = RequestPriority.normal;
  DateTime _neededBy = DateTime.now().add(const Duration(days: 3));
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _neededBy,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 180)),
    );
    if (picked != null) setState(() => _neededBy = picked);
  }

  Future<void> _submit() async {
    final strings = ref.read(stringsProvider);
    final price = parseAmount(_price.text);
    if (_name.text.trim().isEmpty || price == null) {
      setState(() => _error = strings.requiredField);
      return;
    }
    final confirmed = await ConfirmationDialog.show(
      context,
      title: strings.submitConfirmTitle,
      message: strings.submitConfirmBody,
      confirmLabel: strings.submitRequest,
      cancelLabel: strings.cancel,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(requestsControllerProvider.notifier).submit(
            PurchaseRequestDraft(
              productName: _name.text,
              category: _category,
              estimatedPrice: price,
              priority: _priority,
              neededBy: _neededBy,
              note: _note.text,
              fromSmartScan: false,
            ),
          );
      if (mounted) context.go(RoutePaths.requests);
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(strings.newRequest)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          InfoBanner(message: strings.noAutomaticPayments),
          const SizedBox(height: 16),
          RequestFormFields(
            strings: strings,
            name: _name,
            price: _price,
            note: _note,
            category: _category,
            priority: _priority,
            neededByLabel: '${strings.neededBy}: ${formatDayMonth(_neededBy)}',
            onCategory: (value) => setState(() => _category = value),
            onPriority: (value) => setState(() => _priority = value),
            onPickDate: _pickDate,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppColors.danger)),
          ],
          const SizedBox(height: 16),
          PrimaryButton(
              label: strings.submitRequest,
              loading: _saving,
              onPressed: _submit),
        ],
      ),
    );
  }
}
