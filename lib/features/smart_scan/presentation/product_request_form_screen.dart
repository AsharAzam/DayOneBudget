import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/smart_scan/domain/product_request_rules.dart';
import 'package:day_one_budget/features/smart_scan/domain/scan_priority.dart';
import 'package:day_one_budget/features/smart_scan/presentation/smart_scan_controller.dart';
import 'package:day_one_budget/features/smart_scan/presentation/smart_scan_providers.dart';
import 'package:day_one_budget/features/smart_scan/presentation/widgets/product_request_form.dart';
import 'package:day_one_budget/features/smart_scan/presentation/widgets/scan_image_frame.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class ProductRequestFormScreen extends ConsumerStatefulWidget {
  const ProductRequestFormScreen({super.key});

  static const scrollKey = Key('scan-request-scroll');

  @override
  ConsumerState<ProductRequestFormScreen> createState() =>
      _ProductRequestFormScreenState();
}

class _ProductRequestFormScreenState
    extends ConsumerState<ProductRequestFormScreen> {
  late final TextEditingController _name;
  late final TextEditingController _brand;
  late final TextEditingController _packageSize;
  late final TextEditingController _quantity;
  late final TextEditingController _unit;
  late final TextEditingController _stock;
  late final TextEditingController _price;
  late final TextEditingController _note;
  late ExpenseCategory _category;
  late RequestPriority _priority;
  late DateTime _neededBy;
  var _dateConfirmed = false;
  var _quantityConfirmed = false;
  var _priceConfirmed = false;
  var _saving = false;
  var _ready = false;
  List<ProductRequestIssue> _issues = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    final result = ref.read(smartScanControllerProvider).result;
    _ready = result != null;
    _name = TextEditingController(text: result?.productName ?? '');
    _brand = TextEditingController(text: result?.brand ?? '');
    _packageSize = TextEditingController(text: result?.packageSize ?? '');
    _quantity = TextEditingController(
      text: result == null ? '' : formatScanQuantity(result.suggestedQuantity),
    );
    _unit = TextEditingController(text: result?.unit ?? '');
    _stock = TextEditingController(text: result?.stockEstimate ?? '');
    _price = TextEditingController(
      text: result == null ? '' : result.estimatedPrice.round().toString(),
    );
    _note = TextEditingController();
    _category = result?.category ?? ExpenseCategory.groceries;
    _priority = ScanPriorities.normalize(
      result?.priority ?? RequestPriority.normal,
    );
    _neededBy = DateTime.now().add(const Duration(days: 2));
    _quantity.addListener(() => _dropConfirmation(() => _quantityConfirmed = false, _quantityConfirmed));
    _price.addListener(() => _dropConfirmation(() => _priceConfirmed = false, _priceConfirmed));
  }

  void _dropConfirmation(VoidCallback clear, bool current) {
    if (!mounted || !current) return;
    setState(clear);
  }

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    _packageSize.dispose();
    _quantity.dispose();
    _unit.dispose();
    _stock.dispose();
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _neededBy,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      _neededBy = picked;
      _dateConfirmed = false;
    });
  }

  Future<void> _submit() async {
    final strings = ref.read(scanStringsProvider);
    final issues = validateProductRequest(
      ProductRequestCheck(
        productName: _name.text,
        quantityText: _quantity.text,
        priceText: _price.text,
        neededBy: _neededBy,
        dateConfirmed: _dateConfirmed,
        quantityConfirmed: _quantityConfirmed,
        priceConfirmed: _priceConfirmed,
      ),
    );
    if (issues.isNotEmpty) {
      setState(() {
        _issues = issues;
        _error = null;
      });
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
    final quantity = parseAmount(_quantity.text);
    final price = parseAmount(_price.text);
    final explanation =
        ref.read(smartScanControllerProvider).result?.rationale ?? '';
    if (quantity == null || price == null) return;
    setState(() {
      _saving = true;
      _issues = const [];
      _error = null;
    });
    try {
      await ref.read(smartScanControllerProvider.notifier).submitReviewed(
            PurchaseRequestDraft(
              productName: _name.text.trim(),
              category: _category,
              estimatedPrice: price,
              priority: _priority,
              neededBy: _neededBy,
              note: _note.text.trim(),
              fromSmartScan: true,
              brand: _brand.text.trim(),
              packageSize: _packageSize.text.trim(),
              quantity: quantity,
              unit: _unit.text.trim(),
              stockEstimate: _stock.text.trim(),
              aiExplanation: explanation,
            ),
          );
      if (mounted) context.go(RoutePaths.scanSuccess);
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(scanStringsProvider);
    final scan = ref.watch(smartScanControllerProvider);
    final result = scan.result;
    if (!_ready || result == null) {
      return Scaffold(
        appBar: AppBar(title: Text(strings.formTitle)),
        body: EmptyState(
          title: strings.noResultTitle,
          message: strings.noResultBody,
          actionLabel: strings.backToScan,
          onAction: () => context.go(RoutePaths.scan),
        ),
      );
    }
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Scaffold(
      appBar: AppBar(title: Text(strings.formTitle)),
      resizeToAvoidBottomInset: true,
      body: ListView(
        key: ProductRequestFormScreen.scrollKey,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(20, 8, 20, 28 + bottom),
        children: [
          if (scan.imageBytes != null) ...[
            ScanImageFrame(
              bytes: scan.imageBytes!,
              semanticLabel: strings.previewLabel,
              height: 180,
            ),
            const SizedBox(height: 16),
          ],
          ProductRequestForm(
            strings: strings,
            name: _name,
            brand: _brand,
            packageSize: _packageSize,
            quantity: _quantity,
            unit: _unit,
            stock: _stock,
            price: _price,
            note: _note,
            category: _category,
            priority: _priority,
            neededByLabel: formatScanDate(_neededBy, strings.neededBy),
            dateConfirmed: _dateConfirmed,
            quantityConfirmed: _quantityConfirmed,
            priceConfirmed: _priceConfirmed,
            priceWasUncertain: result.priceUncertain,
            stockWasUncertain: result.stockUncertain,
            issues: _issues,
            submitting: _saving,
            onCategory: (value) => setState(() => _category = value),
            onPriority: (value) => setState(() => _priority = value),
            onPickDate: _pickDate,
            onDateConfirmed: (value) => setState(() => _dateConfirmed = value),
            onQuantityConfirmed: (value) =>
                setState(() => _quantityConfirmed = value),
            onPriceConfirmed: (value) => setState(() => _priceConfirmed = value),
            onSubmit: _submit,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppColors.danger)),
          ],
        ],
      ),
    );
  }
}
