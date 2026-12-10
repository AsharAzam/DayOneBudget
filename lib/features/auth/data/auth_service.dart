import 'dart:math';

import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/features/auth/domain/auth_models.dart';

/// Validation and token creation shared by the mock and the future API client.
abstract final class AuthService {
  static final _random = Random.secure();

  static String normalizeEmail(String email) => email.trim().toLowerCase();

  static void validateLogin(LoginRequest request) {
    if (!_emailOk(request.email)) {
      throw const ValidationException('Enter a valid email.');
    }
    if (request.password.isEmpty) {
      throw const ValidationException('Enter your password.');
    }
  }

  static void validateRegister(RegisterRequest request) {
    if (request.fullName.trim().length < 2) {
      throw const ValidationException('Enter your full name.');
    }
    if (!_emailOk(request.email)) {
      throw const ValidationException('Enter a valid email.');
    }
    if (!_passwordOk(request.password)) {
      throw const ValidationException(
        'Use at least 8 characters with a letter and a number.',
      );
    }
    if (!request.acceptedTerms) {
      throw const ValidationException('Accept the terms to continue.');
    }
  }

  static void validatePassword(String password) {
    if (!_passwordOk(password)) {
      throw const ValidationException(
        'Use at least 8 characters with a letter and a number.',
      );
    }
  }

  static void validatePin(String pin) {
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      throw const ValidationException('Enter a 4-digit PIN.');
    }
  }

  static String newToken() {
    final bytes = List<int>.generate(24, (_) => _random.nextInt(256));
    return 'fbai.${bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join()}';
  }

  static String numericCode(int length) {
    final buffer = StringBuffer();
    for (var index = 0; index < length; index++) {
      buffer.write(_random.nextInt(10));
    }
    return buffer.toString();
  }

  static bool _emailOk(String email) {
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(normalizeEmail(email));
  }

  static bool _passwordOk(String password) {
    return password.length >= 8 &&
        RegExp(r'[A-Za-z]').hasMatch(password) &&
        RegExp(r'\d').hasMatch(password);
  }
}
