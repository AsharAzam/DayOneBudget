import 'dart:typed_data';

import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:day_one_budget/features/smart_scan/domain/ai_product_result.dart';
import 'package:day_one_budget/features/smart_scan/domain/scan_capture.dart';
import 'package:day_one_budget/features/smart_scan/presentation/smart_scan_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SmartScanState {
  const SmartScanState({
    this.source,
    this.imageBytes,
    this.result,
    this.submitted,
    this.processing = false,
    this.error,
  });

  final ScanImageSource? source;
  final Uint8List? imageBytes;
  final AiProductResult? result;
  final PurchaseRequest? submitted;
  final bool processing;
  final String? error;
}

class SmartScanController extends Notifier<SmartScanState> {
  @override
  SmartScanState build() => const SmartScanState();

  Future<bool> capture(ScanImageSource source) async {
    try {
      final session = ref.read(sessionControllerProvider);
      if (session == null) {
        throw const ValidationException('Sign in before scanning a product.');
      }
      PermissionPolicy.assertCanScan(session);
      final picked = await ref.read(scanImagePickerProvider).pick(source);
      if (picked == null) {
        state = const SmartScanState();
        return false;
      }
      final compressed =
          await ref.read(imageCompressorProvider).compress(picked.bytes);
      state = SmartScanState(source: source, imageBytes: compressed);
      return true;
    } catch (error) {
      state = SmartScanState(error: _message(error));
      return false;
    }
  }

  Future<void> analyzePreview() async {
    final current = state;
    final bytes = current.imageBytes;
    if (bytes == null || bytes.isEmpty) {
      state = SmartScanState(
        source: current.source,
        error: 'Choose one product photo first.',
      );
      return;
    }
    if (current.processing) return;
    state = SmartScanState(
      source: current.source,
      imageBytes: bytes,
      processing: true,
    );
    try {
      final session = ref.read(sessionControllerProvider);
      if (session == null) {
        throw const ValidationException('Sign in before scanning a product.');
      }
      PermissionPolicy.assertCanScan(session);
      final language = ref.read(languageControllerProvider).aiLanguage;
      final result = await ref.read(smartScanRepositoryProvider).identifyImage(
            imageBytes: bytes,
            language: language,
          );
      state = SmartScanState(
        source: current.source,
        imageBytes: bytes,
        result: result,
      );
    } catch (error) {
      state = SmartScanState(
        source: current.source,
        imageBytes: bytes,
        error: _message(error),
      );
    }
  }

  Future<void> submitReviewed(PurchaseRequestDraft draft) async {
    final session = ref.read(sessionControllerProvider);
    if (session == null) {
      throw const ValidationException('Sign in before submitting a request.');
    }
    final created = await ref.read(smartScanRepositoryProvider).submitReviewed(
          actor: session,
          draft: draft,
        );
    final current = state;
    state = SmartScanState(
      source: current.source,
      imageBytes: current.imageBytes,
      result: current.result,
      submitted: created,
    );
    ref.read(householdEpochProvider.notifier).bump();
  }

  void reset() => state = const SmartScanState();

  String _message(Object error) {
    if (error is AppException) return error.message;
    return 'The scan could not be completed.';
  }
}

final smartScanControllerProvider =
    NotifierProvider<SmartScanController, SmartScanState>(
  SmartScanController.new,
);
