import 'dart:typed_data';

import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/ai_assistant/domain/ai_language.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:day_one_budget/features/smart_scan/data/image_compressor.dart';
import 'package:day_one_budget/features/smart_scan/data/scan_image_picker.dart';
import 'package:day_one_budget/features/smart_scan/data/smart_scan_repository.dart';
import 'package:day_one_budget/features/smart_scan/domain/ai_product_result.dart';
import 'package:day_one_budget/features/smart_scan/domain/product_request_rules.dart';
import 'package:day_one_budget/features/smart_scan/domain/scan_capture.dart';
import 'package:day_one_budget/features/smart_scan/domain/smart_scan_models.dart';
import 'package:day_one_budget/features/smart_scan/presentation/ai_result_screen.dart';
import 'package:day_one_budget/features/smart_scan/presentation/product_request_form_screen.dart';
import 'package:day_one_budget/features/smart_scan/presentation/scan_preview_screen.dart';
import 'package:day_one_budget/features/smart_scan/presentation/scan_processing_screen.dart';
import 'package:day_one_budget/features/smart_scan/presentation/scan_success_screen.dart';
import 'package:day_one_budget/features/smart_scan/presentation/smart_scan_providers.dart';
import 'package:day_one_budget/features/smart_scan/presentation/smart_scan_screen.dart';
import 'package:day_one_budget/features/smart_scan/presentation/widgets/product_request_form.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

void main() {
  test('image compression keeps a single readable jpeg', () async {
    final compressor = const JpegImageCompressor();
    final wide = _solidJpeg(width: 2000, height: 20);
    final compressed = await compressor.compress(wide);
    expect(compressed.first, 0xFF);
    expect(compressed[1], 0xD8);
    final decoded = img.decodeImage(compressed);
    expect(decoded, isNotNull);
    expect(decoded!.width <= 1280, isTrue);
    expect(decoded.height <= 1280, isTrue);

    try {
      await compressor.compress(Uint8List.fromList(const [1, 2, 3, 4]));
      fail('Expected ValidationException');
    } on ValidationException {
      return;
    }
  });

  test('request form requires date, quantity, and price confirmation', () {
    final missing = validateProductRequest(
      const ProductRequestCheck(
        productName: 'Milk',
        quantityText: '1',
        priceText: '280',
        neededBy: null,
        dateConfirmed: false,
        quantityConfirmed: false,
        priceConfirmed: false,
      ),
    );
    expect(missing, contains(ProductRequestIssue.missingDate));
    expect(missing, contains(ProductRequestIssue.confirmDate));
    expect(missing, contains(ProductRequestIssue.confirmQuantity));
    expect(missing, contains(ProductRequestIssue.confirmPrice));

    final invalid = validateProductRequest(
      ProductRequestCheck(
        productName: 'Milk',
        quantityText: '0',
        priceText: '280',
        neededBy: DateTime(2026, 12, 10),
        dateConfirmed: true,
        quantityConfirmed: true,
        priceConfirmed: true,
      ),
    );
    expect(invalid, [ProductRequestIssue.invalidQuantity]);

    final ready = validateProductRequest(
      ProductRequestCheck(
        productName: 'Milk',
        quantityText: '2',
        priceText: '300',
        neededBy: DateTime(2026, 12, 10),
        dateConfirmed: true,
        quantityConfirmed: true,
        priceConfirmed: true,
      ),
    );
    expect(ready, isEmpty);
  });

  testWidgets('camera and gallery each open one photo for review', (tester) async {
    final harness = await _pumpScan(tester);
    await tester.tap(find.byKey(SmartScanScreen.cameraKey));
    await _until(tester, find.byKey(ScanPreviewScreen.confirmKey));
    expect(find.byKey(ScanPreviewScreen.retakeKey), findsOneWidget);
    expect(find.byKey(ScanPreviewScreen.cancelKey), findsOneWidget);
    expect(harness.picker.last, ScanImageSource.camera);

    await tester.tap(find.byKey(ScanPreviewScreen.cancelKey));
    await _until(tester, find.byKey(SmartScanScreen.galleryKey));

    await tester.tap(find.byKey(SmartScanScreen.galleryKey));
    await _until(tester, find.byKey(ScanPreviewScreen.confirmKey));
    expect(harness.picker.last, ScanImageSource.gallery);
    await harness.close(tester);
  });

  testWidgets('a confirmed photo becomes a pending approval request', (tester) async {
    final harness = await _pumpScan(tester);
    final before = harness.store.requests.length;
    await tester.tap(find.byKey(SmartScanScreen.galleryKey));
    await _until(tester, find.byKey(ScanPreviewScreen.confirmKey));
    await tester.tap(find.byKey(ScanPreviewScreen.confirmKey));
    await _until(tester, find.text('Full cream milk 1L'));
    expect(
      find.text('Suggested estimate. This is not a confirmed price.'),
      findsOneWidget,
    );
    expect(
      find.text('Stock guess only. This is not a counted stock level.'),
      findsOneWidget,
    );
    expect(harness.uploaded.isNotEmpty, isTrue);
    expect(harness.uploaded.first.first, 0xFF);
    final sent = img.decodeImage(harness.uploaded.first);
    expect(sent, isNotNull);
    expect(sent!.width <= 1280, isTrue);

    await tester.tap(find.byKey(AiResultScreen.continueKey));
    await _until(tester, find.byKey(ProductRequestForm.submitKey));
    await _confirmRequest(tester);
    await _until(tester, find.text('Pending approval'));
    expect(find.text('Request submitted'), findsOneWidget);
    expect(harness.store.requests, hasLength(before + 1));
    expect(harness.store.requests.first.status, RequestStatus.pending);
    expect(harness.store.requests.first.fromSmartScan, isTrue);
    expect(harness.store.requests.first.productName, 'Full cream milk 1L');
    await harness.close(tester);
  });

  testWidgets('the request form blocks submission until required fields are confirmed',
      (tester) async {
    final harness = await _pumpScan(tester);
    final before = harness.store.requests.length;
    await _openForm(tester);
    await _tapVisible(tester, find.byKey(ProductRequestForm.submitKey));
    expect(find.text('Confirm the needed-by date.'), findsOneWidget);
    expect(find.text('Confirm the quantity.'), findsOneWidget);
    expect(find.text('Confirm the estimated price.'), findsOneWidget);
    expect(harness.store.requests, hasLength(before));

    await _reveal(tester, find.byKey(ProductRequestForm.quantityKey));
    await tester.enterText(find.byKey(ProductRequestForm.quantityKey), '0');
    await _tapVisible(tester, find.byKey(ProductRequestForm.confirmDateKey));
    await _tapVisible(tester, find.byKey(ProductRequestForm.confirmQuantityKey));
    await _tapVisible(tester, find.byKey(ProductRequestForm.confirmPriceKey));
    await _tapVisible(tester, find.byKey(ProductRequestForm.submitKey));
    expect(find.text('Enter a quantity greater than zero.'), findsOneWidget);
    expect(harness.store.requests, hasLength(before));
    await harness.close(tester);
  });

  testWidgets('a failed scan can be retried', (tester) async {
    final harness = await _pumpScan(tester, failOnce: true);
    await tester.tap(find.byKey(SmartScanScreen.galleryKey));
    await _until(tester, find.byKey(ScanPreviewScreen.confirmKey));
    await tester.tap(find.byKey(ScanPreviewScreen.confirmKey));
    await _until(tester, find.text('Try again'));
    expect(find.text('The photo was unclear.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await _until(tester, find.text('Full cream milk 1L'));
    await harness.close(tester);
  });
}

Future<void> _openForm(WidgetTester tester) async {
  await tester.tap(find.byKey(SmartScanScreen.galleryKey));
  await _until(tester, find.byKey(ScanPreviewScreen.confirmKey));
  await tester.tap(find.byKey(ScanPreviewScreen.confirmKey));
  await _until(tester, find.byKey(AiResultScreen.continueKey));
  await tester.tap(find.byKey(AiResultScreen.continueKey));
  await _until(tester, find.byKey(ProductRequestForm.submitKey));
}

Future<void> _confirmRequest(WidgetTester tester) async {
  await _tapVisible(tester, find.byKey(ProductRequestForm.confirmDateKey));
  await _tapVisible(tester, find.byKey(ProductRequestForm.confirmQuantityKey));
  await _tapVisible(tester, find.byKey(ProductRequestForm.confirmPriceKey));
  await _tapVisible(tester, find.byKey(ProductRequestForm.submitKey));
  await _until(tester, find.text('Submit this request?'));
  await tester.tap(find.text('Submit for approval').last);
}

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  final element = tester.element(finder);
  final position = Scrollable.of(element).position;
  final box = tester.renderObject<RenderBox>(finder);
  final viewport = tester.renderObject<RenderBox>(
    find.byKey(ProductRequestFormScreen.scrollKey),
  );
  final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
  final target = (position.pixels + top - 120).clamp(0, position.maxScrollExtent);
  position.jumpTo(target.toDouble());
  await tester.pump();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await _reveal(tester, finder);
  await tester.tap(finder);
  await tester.pump();
}

Future<void> _until(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 30; attempt++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) return;
  }
  fail('Could not find $finder');
}

class _Harness {
  _Harness({
    required this.container,
    required this.router,
    required this.store,
    required this.picker,
    required this.uploaded,
  });

  final ProviderContainer container;
  final GoRouter router;
  final MockHouseholdStore store;
  final _FakePicker picker;
  final List<Uint8List> uploaded;

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    router.dispose();
    container.dispose();
  }
}

Future<_Harness> _pumpScan(
  WidgetTester tester, {
  bool failOnce = false,
}) async {
  tester.view.physicalSize = const Size(430, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
  final picker = _FakePicker(_solidJpeg(width: 1400, height: 40));
  final uploaded = <Uint8List>[];
  final mock = MockSmartScanRepository(store, delay: Duration.zero);
  final SmartScanRepository repository = failOnce
      ? _FailOnceScan(mock)
      : _RecordingScan(mock, uploaded);
  final container = ProviderContainer(
    overrides: [
      tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
      mockStoreProvider.overrideWithValue(store),
      scanImagePickerProvider.overrideWithValue(picker),
      smartScanRepositoryProvider.overrideWithValue(repository),
    ],
  );
  await container.read(sessionControllerProvider.notifier).signIn(
        'hira',
        pin: MockAccess.hiraPin,
      );
  final router = GoRouter(
    initialLocation: RoutePaths.scan,
    routes: [
      GoRoute(
        path: RoutePaths.scan,
        builder: (context, state) => const SmartScanScreen(),
        routes: [
          GoRoute(
            path: 'preview',
            builder: (context, state) => const ScanPreviewScreen(),
          ),
          GoRoute(
            path: 'processing',
            builder: (context, state) => const ScanProcessingScreen(),
          ),
          GoRoute(
            path: 'result',
            builder: (context, state) => const AiResultScreen(),
          ),
          GoRoute(
            path: 'request',
            builder: (context, state) => const ProductRequestFormScreen(),
          ),
          GoRoute(
            path: 'submitted',
            builder: (context, state) => const ScanSuccessScreen(),
          ),
        ],
      ),
    ],
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump();
  return _Harness(
    container: container,
    router: router,
    store: store,
    picker: picker,
    uploaded: uploaded,
  );
}

class _FakePicker implements ScanImagePicker {
  _FakePicker(this.bytes);

  final Uint8List bytes;
  ScanImageSource? last;

  @override
  Future<PickedScanImage?> pick(ScanImageSource source) async {
    last = source;
    return PickedScanImage(bytes);
  }
}

class _RecordingScan implements SmartScanRepository {
  _RecordingScan(this._inner, this.uploaded);

  final SmartScanRepository _inner;
  final List<Uint8List> uploaded;

  @override
  Future<AiProductResult> identifyImage({
    required Uint8List imageBytes,
    required AiLanguage language,
  }) {
    uploaded.add(imageBytes);
    return _inner.identifyImage(imageBytes: imageBytes, language: language);
  }

  @override
  Future<AiProductResult> identifySample(AiLanguage language) {
    return _inner.identifySample(language);
  }

  @override
  Future<AiProductResult> identifyDetected({
    required List<DetectedProduct> products,
    required AiLanguage language,
  }) {
    return _inner.identifyDetected(products: products, language: language);
  }

  @override
  Future<PurchaseRequest> submitReviewed({
    required AppSession actor,
    required PurchaseRequestDraft draft,
  }) {
    return _inner.submitReviewed(actor: actor, draft: draft);
  }
}

class _FailOnceScan implements SmartScanRepository {
  _FailOnceScan(this._inner);

  final SmartScanRepository _inner;
  var _remaining = 1;

  @override
  Future<AiProductResult> identifyImage({
    required Uint8List imageBytes,
    required AiLanguage language,
  }) {
    if (_remaining > 0) {
      _remaining--;
      throw const ValidationException('The photo was unclear.');
    }
    return _inner.identifyImage(imageBytes: imageBytes, language: language);
  }

  @override
  Future<AiProductResult> identifySample(AiLanguage language) {
    return _inner.identifySample(language);
  }

  @override
  Future<AiProductResult> identifyDetected({
    required List<DetectedProduct> products,
    required AiLanguage language,
  }) {
    return _inner.identifyDetected(products: products, language: language);
  }

  @override
  Future<PurchaseRequest> submitReviewed({
    required AppSession actor,
    required PurchaseRequestDraft draft,
  }) {
    return _inner.submitReviewed(actor: actor, draft: draft);
  }
}

Uint8List _solidJpeg({required int width, required int height}) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(20, 36, 58));
  return img.encodeJpg(image, quality: 90);
}
