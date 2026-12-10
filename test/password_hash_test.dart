import 'dart:io';

import 'package:day_one_budget/app/persistent_store.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/household_backup.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/data/auth_repository.dart';
import 'package:day_one_budget/features/auth/domain/auth_models.dart';
import 'package:day_one_budget/features/auth/domain/password_hash.dart';
import 'package:day_one_budget/features/auth/domain/pin_hash.dart';
import 'package:day_one_budget/features/auth/domain/secret_hash.dart';
import 'package:day_one_budget/features/session/data/session_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a new password hash stores Argon2id parameters and a unique salt',
      () async {
    const password = 'House1234';
    final first = await PasswordHasher.hash(password);
    final second = await PasswordHasher.hash(password);
    expect(first, isNot(second));
    expect(first, startsWith('argon2id\$v=19\$m=19456,t=2,p=1\$'));
    expect(first.contains(password), isFalse);
    expect(second.contains(password), isFalse);

    final store = MockHouseholdStore(clock: _clock);
    final auth = MockAuthRepository(store, MemoryTokenStore());
    final created = await auth.register(const RegisterRequest(
      fullName: 'Sana Khan',
      email: 'sana@example.com',
      password: password,
      acceptedTerms: true,
    ));
    final saved = _digest(store, 'sana@example.com');
    expect(saved, startsWith('argon2id\$'));
    expect(saved.contains(password), isFalse);
    expect(created.user.id, isNotEmpty);

    final check = await PasswordHasher.verify(
      password: password,
      legacySalt: 'sana@example.com',
      stored: saved,
    );
    expect(check.matches, isTrue);
    expect(check.legacy, isFalse);
    final wrong = await PasswordHasher.verify(
      password: 'House9999',
      legacySalt: 'sana@example.com',
      stored: saved,
    );
    expect(wrong.matches, isFalse);

    final damaged = await PasswordHasher.verify(
      password: password,
      legacySalt: 'sana@example.com',
      stored: 'argon2id\$v=19\$m=19456,t=2,p=1\$***\$***',
    );
    expect(damaged.matches, isFalse);
    expect(damaged.legacy, isFalse);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('the wrong password and an unknown email share one error', () async {
    final store = MockHouseholdStore(clock: _clock);
    final auth = MockAuthRepository(store, MemoryTokenStore());
    await auth.register(const RegisterRequest(
      fullName: 'Sana Khan',
      email: 'sana@example.com',
      password: 'House1234',
      acceptedTerms: true,
    ));
    await _expectAuthError(
      auth.signIn(const LoginRequest(
        email: 'sana@example.com',
        password: 'House9999',
      )),
    );
    await _expectAuthError(
      auth.signIn(const LoginRequest(
        email: 'missing@example.com',
        password: 'House1234',
      )),
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('a legacy digest signs in, migrates, and survives a restart', () async {
    const email = 'legacy@example.com';
    const password = 'House1234';
    final legacy = SecretHash.of(password, salt: email);
    final desk = await _desk();
    desk.store.localAccounts = {
      'accounts': [
        {
          'user': {
            'id': 'user-legacy',
            'fullName': 'Legacy User',
            'email': email,
            'emailVerified': true,
          },
          'passwordDigest': legacy,
        },
      ],
      'invites': <String, String>{},
    };
    await desk.store.persist();
    await desk.store.closeBooks!.call();

    final opened = await openHouseholdBooks(filePath: desk.path, clock: _clock);
    addTearDown(opened.store.closeBooks!);
    final auth = MockAuthRepository(opened.store, MemoryTokenStore());
    final signedIn = await auth.signIn(
      const LoginRequest(email: email, password: password),
    );
    expect(signedIn.user.id, 'user-legacy');
    final migrated = _digest(opened.store, email);
    expect(migrated, startsWith('argon2id\$'));
    expect(migrated, isNot(legacy));
    final tokenDigest = _field(opened.store, email, 'tokenDigest') as String;
    expect(tokenDigest, isNot(startsWith('argon2id\$')));
    expect(
      SecretHash.matches(signedIn.token, salt: 'user-legacy', digest: tokenDigest),
      isTrue,
    );
    await opened.store.closeBooks!.call();

    final restarted =
        await openHouseholdBooks(filePath: desk.path, clock: _clock);
    addTearDown(restarted.store.closeBooks!);
    expect(_digest(restarted.store, email), migrated);
    final again = MockAuthRepository(restarted.store, MemoryTokenStore());
    final second = await again.signIn(
      const LoginRequest(email: email, password: password),
    );
    expect(second.user.id, 'user-legacy');
    expect(_digest(restarted.store, email), migrated);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('a failed migration leaves the legacy digest in place', () async {
    const email = 'legacy@example.com';
    const password = 'House1234';
    final legacy = SecretHash.of(password, salt: email);
    final store = MockHouseholdStore(clock: _clock);
    store.localAccounts = {
      'accounts': [
        {
          'user': {
            'id': 'user-legacy',
            'fullName': 'Legacy User',
            'email': email,
            'emailVerified': true,
          },
          'passwordDigest': legacy,
        },
      ],
      'invites': <String, String>{},
    };
    final auth = MockAuthRepository(store, MemoryTokenStore());
    store.writeBooks = () async {
      throw StateError('disk');
    };
    await expectLater(
      auth.signIn(const LoginRequest(email: email, password: password)),
      throwsA(isA<StateError>()),
    );
    expect(_digest(store, email), legacy);

    store.writeBooks = null;
    final signedIn = await auth.signIn(
      const LoginRequest(email: email, password: password),
    );
    expect(signedIn.user.id, 'user-legacy');
    expect(_digest(store, email), startsWith('argon2id\$'));
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('password reset stores a new Argon2id hash', () async {
    final store = MockHouseholdStore(clock: _clock);
    final auth = MockAuthRepository(store, MemoryTokenStore());
    await auth.register(const RegisterRequest(
      fullName: 'Sana Khan',
      email: 'sana@example.com',
      password: 'House1234',
      acceptedTerms: true,
    ));
    final before = _digest(store, 'sana@example.com');
    final code = await auth.requestPasswordReset('sana@example.com');
    await auth.resetPassword(
      email: 'sana@example.com',
      code: code!,
      newPassword: 'House2468',
    );
    final after = _digest(store, 'sana@example.com');
    expect(after, startsWith('argon2id\$'));
    expect(after, isNot(before));
    expect(after.contains('House2468'), isFalse);
    await _expectAuthError(
      auth.signIn(const LoginRequest(
        email: 'sana@example.com',
        password: 'House1234',
      )),
    );
    final signedIn = await auth.signIn(
      const LoginRequest(email: 'sana@example.com', password: 'House2468'),
    );
    expect(signedIn.user.id, isNotEmpty);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('backup restore keeps the migrated password and the account id', () async {
    const email = 'legacy@example.com';
    const password = 'House1234';
    final desk = await _desk();
    desk.store.localAccounts = {
      'accounts': [
        {
          'user': {
            'id': 'user-legacy',
            'fullName': 'Legacy User',
            'email': email,
            'emailVerified': true,
          },
          'passwordDigest': SecretHash.of(password, salt: email),
        },
      ],
      'invites': <String, String>{},
    };
    await desk.store.persist();
    final auth = MockAuthRepository(desk.store, MemoryTokenStore());
    await auth.signIn(const LoginRequest(email: email, password: password));
    final migrated = _digest(desk.store, email);
    final destination =
        '${desk.directory.path}${Platform.pathSeparator}household.backup';
    await exportHouseholdBackup(store: desk.store, destination: destination);
    final backupText = String.fromCharCodes(await File(destination).readAsBytes());
    expect(backupText.contains(password), isFalse);

    final accounts = desk.store.localAccounts['accounts'] as List;
    for (final item in accounts) {
      final record = item as Map;
      if (record['user'] is Map &&
          (record['user'] as Map)['email'] == email) {
        record['passwordDigest'] = 'tampered';
      }
    }
    await desk.store.persist();
    expect(_digest(desk.store, email), 'tampered');

    await restoreHouseholdBackup(store: desk.store, backupPath: destination);
    final restored =
        await openHouseholdBooks(filePath: desk.path, clock: _clock);
    addTearDown(restored.store.closeBooks!);
    expect(_digest(restored.store, email), migrated);
    final revived = MockAuthRepository(restored.store, MemoryTokenStore());
    final signedIn = await revived.signIn(
      const LoginRequest(email: email, password: password),
    );
    expect(signedIn.user.id, 'user-legacy');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('a legacy PIN migrates to pin1 and a failed save rolls back', () async {
    final first = await PinHasher.hash('2580');
    final second = await PinHasher.hash('2580');
    expect(first, isNot(second));
    expect(first, startsWith('pin1\$'));
    expect(
      (await PinHasher.verify(pin: '2580', memberId: 'amina', stored: first))
          .matches,
      isTrue,
    );
    expect(
      (await PinHasher.verify(pin: '0000', memberId: 'amina', stored: first))
          .matches,
      isFalse,
    );

    final store = MockHouseholdStore(clock: _clock);
    final legacy = store.findMember('amina')!.pinDigest;
    expect(legacy, SecretHash.of('2580', salt: 'amina'));
    final session = MockSessionRepository(store, MemoryTokenStore());
    store.writeBooks = () async {
      throw StateError('disk');
    };
    await expectLater(
      session.signIn('amina', pin: '2580'),
      throwsA(isA<StateError>()),
    );
    expect(store.findMember('amina')!.pinDigest, legacy);
    expect(store.currentMemberId, isNull);

    store.writeBooks = null;
    final signedIn = await session.signIn('amina', pin: '2580');
    expect(signedIn.member.id, 'amina');
    expect(store.findMember('amina')!.pinDigest, startsWith('pin1\$'));
    expect(store.currentMemberId, 'amina');

    final desk = await _desk();
    final pinned = MockSessionRepository(desk.store, MemoryTokenStore());
    await pinned.signIn('amina', pin: '2580');
    final migrated = desk.store.findMember('amina')!.pinDigest;
    expect(migrated, startsWith('pin1\$'));
    await desk.store.closeBooks!.call();
    final reopened = await openHouseholdBooks(filePath: desk.path, clock: _clock);
    addTearDown(reopened.store.closeBooks!);
    expect(reopened.store.findMember('amina')!.pinDigest, migrated);
    final again = MockSessionRepository(reopened.store, MemoryTokenStore());
    final secondSignIn = await again.signIn('amina', pin: '2580');
    expect(secondSignIn.member.id, 'amina');
    expect(reopened.store.findMember('amina')!.pinDigest, migrated);
  });
}

Future<void> _expectAuthError(Future<Object?> future) async {
  try {
    await future;
    fail('expected ValidationException');
  } on ValidationException catch (error) {
    expect(error.message, 'Email or password is incorrect.');
  }
}

String _digest(MockHouseholdStore store, String email) =>
    _field(store, email, 'passwordDigest') as String;

Object? _field(MockHouseholdStore store, String email, String field) {
  final accounts = store.localAccounts['accounts'] as List;
  for (final item in accounts) {
    final record = Map<String, dynamic>.from(item as Map);
    final user = Map<String, dynamic>.from(record['user'] as Map);
    if (user['email'] == email) return record[field];
  }
  fail('missing $email');
}

DateTime _clock() => DateTime(2026, 12, 8);

class _Desk {
  _Desk(this.store, this.path, this.directory);

  final MockHouseholdStore store;
  final String path;
  final Directory directory;
}

Future<_Desk> _desk() async {
  final directory = await Directory.systemTemp.createTemp('salary_password_');
  final path = '${directory.path}${Platform.pathSeparator}household.db';
  final books = await openHouseholdBooks(filePath: path, clock: _clock);
  final desk = _Desk(books.store, path, directory);
  addTearDown(() async {
    try {
      await desk.store.closeBooks?.call();
    } catch (_) {}
    if (directory.existsSync()) {
      try {
        directory.deleteSync(recursive: true);
      } catch (_) {}
    }
  });
  return desk;
}
