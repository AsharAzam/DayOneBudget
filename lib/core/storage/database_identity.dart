import 'dart:convert';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Household, member, and account ids used to prove a copy is complete.
class DatabaseIdentity {
  const DatabaseIdentity({
    required this.households,
    required this.members,
    required this.accounts,
  });

  final Set<String> households;
  final Set<String> members;
  final Set<String> accounts;

  bool sameAs(DatabaseIdentity other) {
    return _same(households, other.households) &&
        _same(members, other.members) &&
        _same(accounts, other.accounts);
  }
}

Future<DatabaseIdentity> readDatabaseIdentity(DatabaseExecutor database) async {
  final households = await database.query('households', columns: ['id']);
  final members = await database.query('household_members', columns: ['id']);
  final accounts = await _accountIds(database);
  return DatabaseIdentity(
    households: households.map((row) => '${row['id']}').toSet(),
    members: members.map((row) => '${row['id']}').toSet(),
    accounts: accounts,
  );
}

Future<Set<String>> _accountIds(DatabaseExecutor database) async {
  final rows = await database.query(
    'meta',
    columns: ['value'],
    where: 'key = ?',
    whereArgs: ['local_accounts'],
  );
  if (rows.isEmpty) return {};
  final decoded = jsonDecode(rows.first['value'] as String);
  if (decoded is! Map) return {};
  final list = decoded['accounts'];
  if (list is! List) return {};
  final ids = <String>{};
  for (final item in list) {
    if (item is! Map) continue;
    final user = item['user'];
    if (user is Map && user['id'] is String) {
      ids.add(user['id'] as String);
    }
  }
  return ids;
}

bool _same(Set<String> left, Set<String> right) {
  if (left.length != right.length) return false;
  for (final value in left) {
    if (!right.contains(value)) return false;
  }
  return true;
}
