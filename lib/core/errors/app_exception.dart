import 'package:dio/dio.dart';

/// Failures the UI can show without exposing transport details.
class AppException implements Exception {
  const AppException(this.message);

  final String message;

  @override
  String toString() => message;
}

class PermissionDeniedException extends AppException {
  const PermissionDeniedException(super.message);
}

class ScanPolicyException extends AppException {
  const ScanPolicyException(super.message);
}

class ValidationException extends AppException {
  const ValidationException(super.message);
}

class ApiException extends AppException {
  const ApiException(super.message, {this.statusCode});

  final int? statusCode;

  factory ApiException.fromDio(DioException error) {
    final data = error.response?.data;
    String? serverMessage;
    if (data is Map && data['message'] is String) {
      serverMessage = data['message'] as String;
    }
    return ApiException(
      serverMessage ?? 'The household service could not be reached.',
      statusCode: error.response?.statusCode,
    );
  }
}
