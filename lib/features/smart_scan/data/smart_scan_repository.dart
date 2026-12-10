import 'dart:convert';
import 'dart:typed_data';

import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/network/api_client.dart';
import 'package:day_one_budget/core/network/api_endpoints.dart';
import 'package:day_one_budget/features/ai_assistant/domain/ai_language.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/household_requests/data/requests_repository.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/smart_scan/domain/ai_product_result.dart';
import 'package:day_one_budget/features/smart_scan/domain/smart_scan_models.dart';

abstract class SmartScanRepository {
  Future<AiProductResult> identifySample(AiLanguage language);

  Future<AiProductResult> identifyDetected({
    required List<DetectedProduct> products,
    required AiLanguage language,
  });

  /// Identifies the single product in an already compressed image.
  ///
  /// [RemoteSmartScanRepository] posts these bytes to the backend.
  /// The mock returns one household product and does not call a network API.
  Future<AiProductResult> identifyImage({
    required Uint8List imageBytes,
    required AiLanguage language,
  });

  Future<PurchaseRequest> submitReviewed({
    required AppSession actor,
    required PurchaseRequestDraft draft,
  });
}

class MockSmartScanRepository implements SmartScanRepository {
  MockSmartScanRepository(
    MockHouseholdStore store, {
    this.delay = const Duration(milliseconds: 400),
  }) : _requests = MockRequestsRepository(store);

  final Duration delay;
  final MockRequestsRepository _requests;

  @override
  Future<AiProductResult> identifySample(AiLanguage language) {
    return identifyDetected(
      products: const [DetectedProduct.sampleMilk],
      language: language,
    );
  }

  @override
  Future<AiProductResult> identifyDetected({
    required List<DetectedProduct> products,
    required AiLanguage language,
  }) async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    SmartScanPolicy.assertSingleProduct(products.length);
    return products.single.toResult(language);
  }

  @override
  Future<AiProductResult> identifyImage({
    required Uint8List imageBytes,
    required AiLanguage language,
  }) {
    if (imageBytes.isEmpty) {
      throw const ValidationException('Choose a photo of one product.');
    }
    return identifyDetected(
      products: const [DetectedProduct.sampleMilk],
      language: language,
    );
  }

  @override
  Future<PurchaseRequest> submitReviewed({
    required AppSession actor,
    required PurchaseRequestDraft draft,
  }) {
    PermissionPolicy.assertCanScan(actor);
    if (!draft.fromSmartScan) {
      throw const ValidationException('Review the scan before submitting it.');
    }
    return _requests.submit(actor: actor, draft: draft);
  }
}

class RemoteSmartScanRepository implements SmartScanRepository {
  RemoteSmartScanRepository(this._client, this._requests);

  final ApiClient _client;
  final RequestsRepository _requests;

  @override
  Future<AiProductResult> identifySample(AiLanguage language) {
    return _client.post(
      ApiEndpoints.smartScan,
      {
        'language': language.toJson(),
        'maxProducts': SmartScanPolicy.maxProductsPerImage,
      },
      (json) => AiProductResult.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<AiProductResult> identifyDetected({
    required List<DetectedProduct> products,
    required AiLanguage language,
  }) async {
    SmartScanPolicy.assertSingleProduct(products.length);
    return products.single.toResult(language);
  }

  @override
  Future<AiProductResult> identifyImage({
    required Uint8List imageBytes,
    required AiLanguage language,
  }) {
    if (imageBytes.isEmpty) {
      throw const ValidationException('Choose a photo of one product.');
    }
    return _client.post(
      ApiEndpoints.smartScan,
      {
        'language': language.toJson(),
        'maxProducts': SmartScanPolicy.maxProductsPerImage,
        'imageBase64': base64Encode(imageBytes),
      },
      (json) => AiProductResult.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<PurchaseRequest> submitReviewed({
    required AppSession actor,
    required PurchaseRequestDraft draft,
  }) {
    return _requests.submit(actor: actor, draft: draft);
  }
}
