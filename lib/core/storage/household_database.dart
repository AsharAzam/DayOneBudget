import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/features/approvals/domain/approval_record.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/household_inventory/domain/inventory_item.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';
import 'package:day_one_budget/features/purchase_scheduler/domain/scheduled_purchase.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:day_one_budget/core/storage/backup_exception.dart';
import 'package:day_one_budget/core/storage/database_identity.dart';
import 'package:day_one_budget/core/storage/database_recovery.dart';
import 'package:day_one_budget/core/storage/db_key_store.dart';
import 'package:day_one_budget/core/storage/encryption_files.dart';
import 'package:day_one_budget/core/storage/sqlcipher_io.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> createHouseholdSchema(Database db, int version) async {
  for (final statement in _statements) {
    await db.execute(statement);
  }
}

Future<void> upgradeHouseholdSchema(
  Database db,
  int oldVersion,
  int newVersion,
) async {
  if (oldVersion < 2) {
    for (final statement in _v2Statements) {
      await db.execute(statement);
    }
  }
  if (oldVersion < 3) {
    await db.execute(
      'ALTER TABLE recurring_templates ADD COLUMN archived INTEGER NOT NULL DEFAULT 0',
    );
    await db.execute(
      "ALTER TABLE recurring_templates ADD COLUMN note TEXT NOT NULL DEFAULT ''",
    );
  }
  if (oldVersion < 4) {
    await db.execute(
      "ALTER TABLE recurring_occurrences ADD COLUMN status TEXT NOT NULL DEFAULT 'scheduled'",
    );
  }
  if (oldVersion < 5) {
    await db.execute(
      'ALTER TABLE recurring_occurrences ADD COLUMN needs_review INTEGER NOT NULL DEFAULT 0',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS recurring_template_revisions (
        id TEXT PRIMARY KEY,
        household_id TEXT NOT NULL,
        position INTEGER NOT NULL,
        template_id TEXT NOT NULL,
        effective_from TEXT NOT NULL,
        effective_until TEXT,
        name TEXT NOT NULL,
        amount REAL NOT NULL,
        category TEXT NOT NULL,
        frequency TEXT NOT NULL,
        due_day INTEGER,
        anchor_date TEXT,
        window_start TEXT,
        window_end TEXT
      )
    ''');
  }
  if (oldVersion < 6) {
    await db.execute(
      "ALTER TABLE recurring_template_revisions ADD COLUMN note TEXT NOT NULL DEFAULT ''",
    );
    await db.execute(
      'ALTER TABLE recurring_template_revisions ADD COLUMN preferred_earner_id TEXT',
    );
    await db.execute(
      'ALTER TABLE recurring_occurrences ADD COLUMN review_from TEXT',
    );
    await db.execute(
      'ALTER TABLE recurring_occurrences ADD COLUMN review_until TEXT',
    );
  }
  if (oldVersion < 7) {
    for (final statement in _v7Statements) {
      await db.execute(statement);
    }
  }
}

Future<String> _integrity(Database database) async {
  final rows = await database.rawQuery('PRAGMA integrity_check');
  return rows
      .map((row) => '${row.values.first}')
      .where((value) => value.isNotEmpty)
      .join('\n');
}

Future<int> _userVersion(Database database) async {
  final rows = await database.rawQuery('PRAGMA user_version');
  if (rows.isEmpty) return 0;
  return int.tryParse('${rows.first.values.first}') ?? 0;
}

/// SQLite copy of the salary books.
///
/// Cycle ids are stored exactly as the ledger created them. Monthly ids stay
/// `household:earner:yyyy-MM-dd` and household ids stay `yyyy-MM-dd`. This
/// file does not recalculate cycles.
class HouseholdDatabase {
  HouseholdDatabase._(this._db, {this.encrypted = false});

  final Database _db;

  /// True when this connection was opened with the device SQLCipher key.
  final bool encrypted;

  /// Test hook. When set, encrypted opens use this instead of SQLCipher.
  static Future<Database> Function(String path, String deviceKey)?
      debugEncryptedOpener;

  static const schemaVersion = 7;

  /// When set, the next [saveStore] throws inside its transaction after the
  /// first write. The transaction rolls back, so the previous file remains.
  bool failNextSave = false;

  /// Backup copies record these keys. They are not part of the schema.
  static const backupFormat = 'family-budget-sqlite';
  static const backupFormatKey = 'backup_format';
  static const backupCreatedKey = 'backup_created_at';
  static const backupVersionKey = 'backup_app_version';

  Future<void> _chain = Future<void>.value();

  /// Runs [action] only after any in-flight save or snapshot has finished.
  ///
  /// Backup and restore use this so a ledger write cannot land in the middle
  /// of `VACUUM INTO`.
  Future<T> _exclusive<T>(Future<T> Function() action) {
    final previous = _chain;
    final gate = Completer<void>();
    _chain = gate.future;
    return previous.then((_) => action()).whenComplete(gate.complete);
  }

  static Future<HouseholdDatabase> open(
    String filePath, {
    DbKeyStore? keys,
    bool? encryptionCapable,
    bool cleanupLeftovers = true,
  }) async {
    _useDesktopFactory();
    final capable = encryptionCapable ?? sqlCipherSupported;
    final recovered = await recoverMissingLiveFile(filePath);
    if (recovered != null && await fileStartsWithSqliteHeader(filePath)) {
      await File('$filePath$recoveredPlainSuffix')
          .writeAsString('1', flush: true);
    }
    final marker = File('$filePath$recoveredPlainSuffix');
    if (await marker.exists() && await fileStartsWithSqliteHeader(filePath)) {
      await _disableEncryption(keys);
      if (await marker.exists()) await marker.delete();
      final database = await _openPlain(filePath);
      return _acceptRecovered(filePath, database);
    }
    await deleteStagingFiles(File(filePath).parent.path);
    if (keys == null) {
      await _refuseNonSqlite(filePath);
      final database = await _openPlain(filePath);
      if (cleanupLeftovers) await _dropRestoreLeftovers(filePath, database);
      return database;
    }
    final flag = await _readFlag(keys);
    final deviceKey = await _readDeviceKey(keys);
    final liveExists = await File(filePath).exists();
    final sqlite = liveExists && await fileStartsWithSqliteHeader(filePath);
    final plainKept = await File('$filePath$plainKeptSuffix').exists();
    final plan = planDatabaseOpen(
      storageReadFailed: false,
      encryptionEnabled: flag,
      deviceKeyPresent: deviceKey != null && deviceKey.isNotEmpty,
      liveFileExists: liveExists,
      liveFileIsSqlite: sqlite,
      plainKeptExists: plainKept,
    );
    final refusal = plan.error;
    if (refusal != null) throw BackupException(refusal);
    switch (plan.action) {
      case DatabaseOpenAction.restorePlaintextCopy:
        await _restorePlainKept(filePath, keys);
        final database = await _openPlain(filePath);
        return _acceptRecovered(filePath, database);
      case DatabaseOpenAction.openPlain:
        await _refuseNonSqlite(filePath);
        final database = await _openPlain(filePath);
        if (cleanupLeftovers) await _dropRestoreLeftovers(filePath, database);
        return database;
      case DatabaseOpenAction.openEncrypted:
        if (!capable) {
          throw BackupException(
            'Database encryption is available on Android, iOS, and macOS.',
          );
        }
        final encrypted = await _openEncrypted(filePath, keys, deviceKey!);
        if (cleanupLeftovers) await _dropRestoreLeftovers(filePath, encrypted);
        return encrypted;
      case null:
        throw BackupException(encryptionMismatchMessage);
    }
  }

  static Future<HouseholdDatabase> _openPlain(String filePath) async {
    final database = await openDatabase(
      filePath,
      version: schemaVersion,
      onCreate: createHouseholdSchema,
      onUpgrade: upgradeHouseholdSchema,
    );
    return HouseholdDatabase._(database);
  }

  static Future<HouseholdDatabase> _openEncrypted(
    String filePath,
    DbKeyStore keys,
    String deviceKey,
  ) async {
    if (!await File(filePath).exists()) {
      throw BackupException(encryptedFileMissingMessage);
    }
    final attempt = File('$filePath$openAttemptSuffix');
    if (await attempt.exists()) await attempt.delete();
    await File(filePath).copy(attempt.path);
    Database? database;
    try {
      final opener = debugEncryptedOpener;
      database = opener != null
          ? await opener(filePath, deviceKey)
          : await openEncryptedDatabase(
              path: filePath,
              deviceKey: deviceKey,
              version: schemaVersion,
              onCreate: createHouseholdSchema,
              onUpgrade: upgradeHouseholdSchema,
            );
      final integrity = await _integrity(database);
      final version = await _userVersion(database);
      final households = await database.query(
        'households',
        columns: ['id'],
        limit: 1,
      );
      if (integrity != 'ok' || version != schemaVersion || households.isEmpty) {
        throw BackupException(encryptedOpenFailedMessage);
      }
      await retirePlainKeptAfterSuccessfulOpen(filePath);
      if (await attempt.exists()) await attempt.delete();
      return HouseholdDatabase._(database, encrypted: true);
    } catch (error) {
      try {
        await database?.close();
      } catch (_) {}
      await _restoreOpenAttempt(filePath, attempt);
      if (await _plainKeptIsSqlite(filePath)) {
        await _restorePlainKept(filePath, keys);
        final restored = await _openPlain(filePath);
        return _acceptRecovered(filePath, restored);
      }
      if (error is BackupException) rethrow;
      throw BackupException(encryptedOpenFailedMessage);
    }
  }

  static Future<void> _restoreOpenAttempt(String filePath, File attempt) async {
    if (!await attempt.exists()) return;
    final live = File(filePath);
    final current = await live.exists() ? await live.readAsBytes() : <int>[];
    final previous = await attempt.readAsBytes();
    if (!_sameBytes(current, previous)) {
      await live.writeAsBytes(previous, flush: true);
    }
    await attempt.delete();
  }

  static bool _sameBytes(List<int> left, List<int> right) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) return false;
    }
    return true;
  }

  static Future<bool> _plainKeptIsSqlite(String filePath) {
    return fileStartsWithSqliteHeader('$filePath$plainKeptSuffix');
  }

  static Future<void> _restorePlainKept(
    String filePath,
    DbKeyStore? keys,
  ) async {
    try {
      await promotePlainKept(filePath);
    } on FileSystemException {
      throw BackupException(encryptedOpenFailedMessage);
    }
    await _disableEncryption(keys);
    deleteWalSidecars(filePath);
  }

  static Future<void> _refuseNonSqlite(String filePath) async {
    final file = File(filePath);
    if (!await file.exists() || await file.length() == 0) return;
    if (await fileStartsWithSqliteHeader(filePath)) return;
    throw BackupException(encryptionMismatchMessage);
  }

  static Future<bool> _readFlag(DbKeyStore keys) async {
    try {
      return await keys.isEncryptionEnabled();
    } catch (error) {
      if (error is BackupException) rethrow;
      throw BackupException(deviceKeyUnreadableMessage);
    }
  }

  static Future<String?> _readDeviceKey(DbKeyStore keys) async {
    try {
      return await keys.readDeviceKey();
    } catch (error) {
      if (error is BackupException) rethrow;
      throw BackupException(deviceKeyUnreadableMessage);
    }
  }

  static Future<void> _disableEncryption(DbKeyStore? keys) async {
    if (keys == null) return;
    try {
      await keys.setEncryptionEnabled(false);
    } catch (error) {
      if (error is BackupException) rethrow;
      throw BackupException(deviceKeyUnreadableMessage);
    }
  }

  static Future<HouseholdDatabase> _acceptRecovered(
    String filePath,
    HouseholdDatabase database,
  ) async {
    if (!await database.hasHouseholds()) {
      await database.close();
      await File('$filePath$recoveryBlockedSuffix')
          .writeAsString('1', flush: true);
      throw BackupException(emptyRecoveryMessage);
    }
    final marker = File('$filePath$recoveredPlainSuffix');
    if (await marker.exists()) await marker.delete();
    await deleteRestoreLeftovers(filePath);
    return database;
  }

  static Future<void> _dropRestoreLeftovers(
    String filePath,
    HouseholdDatabase database,
  ) async {
    if (await database.hasHouseholds()) {
      await deleteRestoreLeftovers(filePath);
    }
  }

  Future<bool> hasHouseholds() async {
    final rows = await _db.query('households', columns: ['id'], limit: 1);
    return rows.isNotEmpty;
  }

  /// Reads rows for encryption checks. Household writes stay on [saveStore].
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) {
    return _db.rawQuery(sql, arguments);
  }

  Future<void> close() => _db.close();

  /// Moves every committed page into the main file so a later WAL file can be
  /// removed without dropping a transaction.
  Future<void> checkpoint() {
    return _exclusive(() async {
      await _db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    });
  }

  /// Checkpoint used before encryption so the plaintext file holds every page.
  Future<void> checkpointFull() {
    return _exclusive(() async {
      await _db.rawQuery('PRAGMA wal_checkpoint(FULL)');
    });
  }

  Future<DatabaseIdentity> readIdentity() {
    return _exclusive(() => readDatabaseIdentity(_db));
  }

  /// Writes a plaintext copy of an encrypted database for a backup envelope.
  Future<void> exportPlainSnapshot(String destination) {
    return _exclusive(() async {
      final live = _db.path;
      if (_samePath(live, destination)) {
        throw StateError('A backup cannot replace the open household file.');
      }
      final file = File(destination);
      if (!file.parent.existsSync()) {
        throw StateError('The backup folder does not exist.');
      }
      if (file.existsSync()) file.deleteSync();
      final escaped = destination.replaceAll("'", "''");
      await _db.execute("ATTACH DATABASE '$escaped' AS plaintext KEY ''");
      try {
        await _db.rawQuery("SELECT sqlcipher_export('plaintext')");
        final versionRows = await _db.rawQuery('PRAGMA user_version');
        final version = versionRows.isEmpty
            ? schemaVersion
            : int.tryParse('${versionRows.first.values.first}') ?? schemaVersion;
        await _db.execute('PRAGMA plaintext.user_version = $version');
      } finally {
        await _db.execute('DETACH DATABASE plaintext');
      }
    });
  }

  /// Writes a consistent single-file copy of the open database.
  ///
  /// `VACUUM INTO` reads a stable snapshot, including pages that still sit in
  /// the WAL. The live file is left unchanged. The destination must not be
  /// the open database.
  Future<void> snapshotTo(String destination) {
    return _exclusive(() async {
      final live = _db.path;
      if (_samePath(live, destination)) {
        throw StateError('A backup cannot replace the open household file.');
      }
      final file = File(destination);
      final parent = file.parent;
      if (!parent.existsSync()) {
        throw StateError('The backup folder does not exist.');
      }
      if (file.existsSync()) {
        file.deleteSync();
      }
      final escaped = destination.replaceAll("'", "''");
      await _db.execute("VACUUM INTO '$escaped'");
    });
  }

  /// Opens [path] on its own connection. Used to stamp or inspect a backup
  /// without touching the live household file.
  static Future<Database> openSecondary(
    String path, {
    required bool readOnly,
  }) async {
    _useDesktopFactory();
    return openDatabase(
      path,
      readOnly: readOnly,
      singleInstance: false,
    );
  }

  /// Replaces the saved salary books with [store]'s current records.
  Future<void> saveStore(MockHouseholdStore store) {
    return _exclusive(() => _saveStore(store));
  }

  Future<void> _saveStore(MockHouseholdStore store) async {
    final profiles = <HouseholdProfile>[
      store.household,
      ...store.extraHouseholds.values,
    ];
    await _db.transaction((txn) async {
      for (final table in householdTableNames) {
        await txn.delete(table);
      }
      await txn.insert('meta', {
        'key': 'schema_version',
        'value': '$schemaVersion',
      });
      if (failNextSave) {
        failNextSave = false;
        throw StateError('forced persistence rollback');
      }
      await txn.insert('meta', {
        'key': 'id_sequence',
        'value': '${store.ids.issued}',
      });
      await txn.insert('meta', {
        'key': 'current_member_id',
        'value': store.currentMemberId ?? '',
      });
      await txn.insert('meta', {
        'key': 'device_notification_asked',
        'value': store.deviceNotificationAsked ? '1' : '0',
      });
      await txn.insert('meta', {
        'key': 'delivered_device_reminders',
        'value': jsonEncode(store.deliveredDeviceReminders.toList()),
      });
      await txn.insert('meta', {
        'key': 'local_accounts',
        'value': jsonEncode(store.localAccounts),
      });
      if (store.lastBackupAt != null && store.lastBackupAt!.isNotEmpty) {
        await txn.insert('meta', {
          'key': 'last_backup_at',
          'value': store.lastBackupAt,
        });
      }
      if (store.lastBackupLabel != null && store.lastBackupLabel!.isNotEmpty) {
        await txn.insert('meta', {
          'key': 'last_backup_label',
          'value': store.lastBackupLabel,
        });
      }
      for (var index = 0; index < store.members.length; index++) {
        final member = store.members[index];
        await txn.insert('household_members', {
          'id': member.id,
          'household_id': member.householdId,
          'position': index,
          'name': member.name,
          'role': member.role.toJson(),
          'pin_digest': member.pinDigest,
          'permissions_json': jsonEncode(member.permissions.toJson()),
        });
      }
      for (final profile in profiles) {
        await _insertHousehold(txn, profile, store.ledgerFor(profile.id));
      }
    });
  }

  /// Copies the saved books into [store]. Calculation rules are untouched.
  Future<void> loadInto(MockHouseholdStore store) async {
    _active = _db;
    try {
      await _loadInto(store);
    } finally {
      _active = null;
    }
  }

  Future<void> _loadInto(MockHouseholdStore store) async {
    final households = await _db.query('households');
    for (final row in households) {
      final id = row['id'] as String;
      final profile = _profileFor(store, id);
      profile.name = row['name'] as String;
      profile.country = row['country'] as String;
      profile.currencyCode = row['currency_code'] as String;
      profile.salaryDay = _int(row['salary_day']);
      profile.salaryAmount = _double(row['salary_amount']);
      profile.earners
        ..clear()
        ..addAll(await _earners(id));
      final ledger = store.ledgerFor(id);
      _clearFinancials(ledger);
      ledger.openingBalance = _intOrNull(row['opening_balance']);
      ledger.templates.addAll(await _templates(id));
      ledger.templateRevisions.addAll(await _templateRevisions(id));
      for (final cycle in await _householdCycles(id)) {
        ledger.recordedCycles[cycle.id] = cycle;
      }
      ledger.cycleExpenses.addAll(await _cycleExpenses(id));
      ledger.savingsByCycle.addAll(await _savings(id));
      ledger.recurringSnapshots.addAll(await _snapshots(id));
      ledger.salaryRevisions.addAll(await _revisions(id));
      for (final cycle in await _earnerCycles(id)) {
        ledger.earnerCycles[cycle.id] = cycle;
      }
      ledger.salaryPayments.addAll(await _payments(id));
      ledger.otherIncomes.addAll(await _otherIncomes(id));
      ledger.recurringOccurrences.addAll(await _occurrences(id));
      ledger.savingsContributions.addAll(await _savingsContributions(id));
      ledger.actualExpenses.addAll(await _expenses(id));
      ledger.auditLog.addAll(await _audit(id));
      ledger.notificationPreferences.addAll(
        await _notificationPreferences(id),
      );
      await _loadDocuments(ledger, id);
    }
    final members = await _db.query('household_members', orderBy: 'position');
    if (members.isNotEmpty) {
      store.members
        ..clear()
        ..addAll(members.map(_memberFromRow));
    }
    final selected = await _db.query(
      'meta',
      where: 'key = ?',
      whereArgs: ['current_member_id'],
    );
    if (selected.isNotEmpty) {
      final value = selected.first['value'] as String;
      store.currentMemberId = value.isEmpty ? null : value;
    }
    final asked = await _db.query(
      'meta',
      where: 'key = ?',
      whereArgs: ['device_notification_asked'],
    );
    if (asked.isNotEmpty) {
      store.deviceNotificationAsked = asked.first['value'] == '1';
    }
    final delivered = await _db.query(
      'meta',
      where: 'key = ?',
      whereArgs: ['delivered_device_reminders'],
    );
    store.deliveredDeviceReminders.clear();
    if (delivered.isNotEmpty) {
      final decoded = jsonDecode(delivered.first['value'] as String);
      if (decoded is List) {
        store.deliveredDeviceReminders.addAll(decoded.whereType<String>());
      }
    }
    final accounts = await _db.query(
      'meta',
      where: 'key = ?',
      whereArgs: ['local_accounts'],
    );
    if (accounts.isNotEmpty) {
      final decoded = jsonDecode(accounts.first['value'] as String);
      if (decoded is Map) {
        store.localAccounts = Map<String, dynamic>.from(decoded);
      }
    }
    final lastAt = await _db.query(
      'meta',
      where: 'key = ?',
      whereArgs: ['last_backup_at'],
    );
    if (lastAt.isNotEmpty) {
      store.lastBackupAt = lastAt.first['value'] as String;
    }
    final lastLabel = await _db.query(
      'meta',
      where: 'key = ?',
      whereArgs: ['last_backup_label'],
    );
    if (lastLabel.isNotEmpty) {
      store.lastBackupLabel = lastLabel.first['value'] as String;
    }
    if (store.lastBackupAt == null || store.lastBackupAt!.isEmpty) {
      final stamped = await _db.query(
        'meta',
        where: 'key = ?',
        whereArgs: [backupCreatedKey],
      );
      if (stamped.isNotEmpty) {
        store.lastBackupAt = stamped.first['value'] as String;
      }
    }
    final sequence = await _db.query(
      'meta',
      where: 'key = ?',
      whereArgs: ['id_sequence'],
    );
    if (sequence.isNotEmpty) {
      store.ids.restore(int.parse(sequence.first['value'] as String));
    }
  }

  static Future<String> defaultFilePath() async {
    _useDesktopFactory();
    final directory = await getDatabasesPath();
    return '$directory${Platform.pathSeparator}family_budget.db';
  }

  static void _useDesktopFactory() {
    if (Platform.isWindows || Platform.isLinux) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
  }
}

bool _samePath(String left, String right) {
  final a = File(left).absolute.path.replaceAll('\\', '/');
  final b = File(right).absolute.path.replaceAll('\\', '/');
  if (Platform.isWindows) return a.toLowerCase() == b.toLowerCase();
  return a == b;
}

const householdTableNames = [
  'notification_preferences',
  'ledger_records',
  'household_members',
  'cycle_recurring_snapshots',
  'cycle_expenses',
  'savings_by_cycle',
  'recurring_occurrences',
  'recurring_template_revisions',
  'recurring_templates',
  'salary_payments',
  'other_incomes',
  'savings_contributions',
  'actual_expenses',
  'financial_audit',
  'earner_salary_cycles',
  'household_salary_cycles',
  'salary_revisions',
  'earner_salary_configs',
  'households',
  'meta',
];

const _statements = [
  '''
  CREATE TABLE meta (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE households (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    country TEXT NOT NULL,
    currency_code TEXT NOT NULL,
    salary_day INTEGER NOT NULL,
    salary_amount REAL NOT NULL,
    opening_balance INTEGER
  )
  ''',
  '''
  CREATE TABLE earner_salary_configs (
    household_id TEXT NOT NULL,
    member_id TEXT NOT NULL,
    position INTEGER NOT NULL,
    earner_name TEXT NOT NULL,
    currency_code TEXT NOT NULL,
    expected_amount INTEGER,
    salary_day INTEGER,
    active INTEGER NOT NULL,
    frequency TEXT NOT NULL,
    anchor_date TEXT,
    effective_from TEXT,
    created_at TEXT,
    updated_at TEXT,
    PRIMARY KEY (household_id, member_id)
  )
  ''',
  '''
  CREATE TABLE salary_revisions (
    id TEXT PRIMARY KEY,
    household_id TEXT NOT NULL,
    member_id TEXT NOT NULL,
    position INTEGER NOT NULL,
    amount INTEGER NOT NULL,
    salary_day INTEGER NOT NULL,
    currency_code TEXT NOT NULL,
    frequency TEXT NOT NULL,
    effective_from TEXT NOT NULL,
    created_at TEXT NOT NULL,
    anchor_date TEXT
  )
  ''',
  '''
  CREATE TABLE earner_salary_cycles (
    id TEXT PRIMARY KEY,
    household_id TEXT NOT NULL,
    earner_id TEXT NOT NULL,
    start_date TEXT NOT NULL,
    end_date TEXT NOT NULL,
    expected_salary INTEGER,
    currency_code TEXT NOT NULL,
    salary_day INTEGER NOT NULL,
    frequency TEXT NOT NULL,
    status TEXT NOT NULL,
    opened_at TEXT,
    frozen_at TEXT
  )
  ''',
  '''
  CREATE TABLE household_salary_cycles (
    household_id TEXT NOT NULL,
    id TEXT NOT NULL,
    start_date TEXT NOT NULL,
    end_date TEXT NOT NULL,
    income REAL NOT NULL,
    PRIMARY KEY (household_id, id)
  )
  ''',
  '''
  CREATE TABLE recurring_templates (
    household_id TEXT NOT NULL,
    id TEXT NOT NULL,
    position INTEGER NOT NULL,
    name TEXT NOT NULL,
    default_amount REAL NOT NULL,
    category TEXT NOT NULL,
    frequency TEXT NOT NULL,
    due_day INTEGER,
    anchor_date TEXT,
    active INTEGER NOT NULL,
    effective_from TEXT,
    effective_until TEXT,
    preferred_earner_id TEXT,
    archived INTEGER NOT NULL DEFAULT 0,
    note TEXT NOT NULL DEFAULT '',
    PRIMARY KEY (household_id, id)
  )
  ''',
  '''
  CREATE TABLE cycle_recurring_snapshots (
    household_id TEXT NOT NULL,
    cycle_id TEXT NOT NULL,
    position INTEGER NOT NULL,
    template_id TEXT NOT NULL,
    name TEXT NOT NULL,
    amount REAL NOT NULL,
    category TEXT NOT NULL,
    PRIMARY KEY (household_id, cycle_id, position)
  )
  ''',
  '''
  CREATE TABLE recurring_occurrences (
    id TEXT PRIMARY KEY,
    household_id TEXT NOT NULL,
    position INTEGER NOT NULL,
    template_id TEXT NOT NULL,
    name TEXT NOT NULL,
    amount INTEGER NOT NULL,
    category_name TEXT NOT NULL,
    due_date TEXT NOT NULL,
    paid_expense_id TEXT,
    preferred_earner_id TEXT,
    status TEXT NOT NULL DEFAULT 'scheduled',
    needs_review INTEGER NOT NULL DEFAULT 0,
    review_from TEXT,
    review_until TEXT
  )
  ''',
  '''
  CREATE TABLE recurring_template_revisions (
    id TEXT PRIMARY KEY,
    household_id TEXT NOT NULL,
    position INTEGER NOT NULL,
    template_id TEXT NOT NULL,
    effective_from TEXT NOT NULL,
    effective_until TEXT,
    name TEXT NOT NULL,
    amount REAL NOT NULL,
    category TEXT NOT NULL,
    frequency TEXT NOT NULL,
    due_day INTEGER,
    anchor_date TEXT,
    window_start TEXT,
    window_end TEXT,
    note TEXT NOT NULL DEFAULT '',
    preferred_earner_id TEXT
  )
  ''',
  '''
  CREATE TABLE cycle_expenses (
    household_id TEXT NOT NULL,
    id TEXT NOT NULL,
    position INTEGER NOT NULL,
    cycle_id TEXT NOT NULL,
    template_id TEXT,
    name TEXT NOT NULL,
    amount REAL NOT NULL,
    category TEXT NOT NULL,
    is_recurring_instance INTEGER NOT NULL,
    PRIMARY KEY (household_id, id)
  )
  ''',
  '''
  CREATE TABLE savings_by_cycle (
    household_id TEXT NOT NULL,
    cycle_id TEXT NOT NULL,
    amount REAL NOT NULL,
    PRIMARY KEY (household_id, cycle_id)
  )
  ''',
  '''
  CREATE TABLE salary_payments (
    id TEXT PRIMARY KEY,
    household_id TEXT,
    position INTEGER NOT NULL,
    salary_cycle_id TEXT NOT NULL,
    earner_cycle_id TEXT,
    earner_member_id TEXT,
    earner_name TEXT,
    amount INTEGER NOT NULL,
    currency_code TEXT NOT NULL,
    received_date TEXT NOT NULL,
    payment_method TEXT,
    notes TEXT,
    status TEXT NOT NULL,
    reference TEXT,
    created_by_member_id TEXT,
    created_at TEXT
  )
  ''',
  '''
  CREATE TABLE other_incomes (
    id TEXT PRIMARY KEY,
    household_id TEXT NOT NULL,
    position INTEGER NOT NULL,
    kind TEXT NOT NULL,
    amount INTEGER NOT NULL,
    currency_code TEXT NOT NULL,
    status TEXT NOT NULL,
    received_date TEXT,
    expected_date TEXT,
    title TEXT,
    description TEXT,
    payment_method TEXT,
    created_by_member_id TEXT NOT NULL,
    created_at TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE savings_contributions (
    id TEXT PRIMARY KEY,
    household_id TEXT NOT NULL,
    position INTEGER NOT NULL,
    amount INTEGER NOT NULL,
    contribution_date TEXT NOT NULL,
    cycle_id TEXT
  )
  ''',
  '''
  CREATE TABLE actual_expenses (
    id TEXT PRIMARY KEY,
    household_id TEXT NOT NULL,
    position INTEGER NOT NULL,
    salary_cycle_id TEXT NOT NULL,
    title TEXT NOT NULL,
    category TEXT NOT NULL,
    amount INTEGER NOT NULL,
    currency_code TEXT NOT NULL,
    expense_date TEXT NOT NULL,
    payment_method TEXT NOT NULL,
    description TEXT,
    created_by_member_id TEXT NOT NULL,
    linked_recurring_expense_id TEXT,
    linked_request_id TEXT,
    linked_allocation_id TEXT,
    linked_scheduled_purchase_id TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE financial_audit (
    id TEXT PRIMARY KEY,
    household_id TEXT NOT NULL,
    position INTEGER NOT NULL,
    actor_id TEXT NOT NULL,
    action TEXT NOT NULL,
    at TEXT NOT NULL,
    detail TEXT
  )
  ''',
  ..._v2Statements,
  ..._v7Statements,
];

const _v7Statements = [
  '''
  CREATE TABLE IF NOT EXISTS notification_preferences (
    household_id TEXT NOT NULL,
    member_id TEXT NOT NULL,
    due_soon INTEGER NOT NULL DEFAULT 1,
    overdue INTEGER NOT NULL DEFAULT 1,
    request_updates INTEGER NOT NULL DEFAULT 1,
    PRIMARY KEY (household_id, member_id)
  )
  ''',
];

const _v2Statements = [
  '''
  CREATE TABLE household_members (
    id TEXT PRIMARY KEY,
    household_id TEXT NOT NULL,
    position INTEGER NOT NULL,
    name TEXT NOT NULL,
    role TEXT NOT NULL,
    pin_digest TEXT NOT NULL,
    permissions_json TEXT NOT NULL
  )
  ''',
  '''
  CREATE TABLE ledger_records (
    household_id TEXT NOT NULL,
    kind TEXT NOT NULL,
    position INTEGER NOT NULL,
    record_id TEXT NOT NULL,
    body TEXT NOT NULL,
    PRIMARY KEY (household_id, kind, record_id)
  )
  ''',
];

Future<void> _insertHousehold(
  DatabaseExecutor txn,
  HouseholdProfile profile,
  HouseholdLedger ledger,
) async {
  await txn.insert('households', {
    'id': profile.id,
    'name': profile.name,
    'country': profile.country,
    'currency_code': profile.currencyCode,
    'salary_day': profile.salaryDay,
    'salary_amount': profile.salaryAmount,
    'opening_balance': ledger.openingBalance,
  });
  for (var index = 0; index < profile.earners.length; index++) {
    final earner = profile.earners[index];
    await txn.insert('earner_salary_configs', {
      'household_id': profile.id,
      'member_id': earner.memberId,
      'position': index,
      'earner_name': earner.earnerName,
      'currency_code': earner.currencyCode,
      'expected_amount': earner.expectedAmount,
      'salary_day': earner.salaryDay,
      'active': earner.active ? 1 : 0,
      'frequency': earner.frequency.name,
      'anchor_date': _day(earner.anchorDate),
      'effective_from': _day(earner.effectiveFrom),
      'created_at': _stamp(earner.createdAt),
      'updated_at': _stamp(earner.updatedAt),
    });
  }
  for (var index = 0; index < ledger.salaryRevisions.length; index++) {
    final revision = ledger.salaryRevisions[index];
    if (revision.householdId != profile.id) continue;
    await txn.insert('salary_revisions', {
      'id': revision.id,
      'household_id': revision.householdId,
      'member_id': revision.memberId,
      'position': index,
      'amount': revision.amount,
      'salary_day': revision.salaryDay,
      'currency_code': revision.currencyCode,
      'frequency': revision.frequency.name,
      'effective_from': _day(revision.effectiveFrom),
      'created_at': _stamp(revision.createdAt),
      'anchor_date': _day(revision.anchorDate),
    });
  }
  for (final cycle in ledger.earnerCycles.values) {
    if (cycle.householdId != profile.id) continue;
    await txn.insert('earner_salary_cycles', {
      'id': cycle.id,
      'household_id': cycle.householdId,
      'earner_id': cycle.earnerId,
      'start_date': _day(cycle.start),
      'end_date': _day(cycle.end),
      'expected_salary': cycle.expectedSalary,
      'currency_code': cycle.currencyCode,
      'salary_day': cycle.salaryDay,
      'frequency': cycle.frequency.name,
      'status': cycle.status.name,
      'opened_at': _day(cycle.openedAt),
      'frozen_at': _day(cycle.frozenAt),
    });
  }
  for (final cycle in ledger.recordedCycles.values) {
    await txn.insert('household_salary_cycles', {
      'household_id': profile.id,
      'id': cycle.id,
      'start_date': _day(cycle.start),
      'end_date': _day(cycle.end),
      'income': cycle.income,
    });
  }
  for (var index = 0; index < ledger.templates.length; index++) {
    final template = ledger.templates[index];
    await txn.insert('recurring_templates', {
      'household_id': profile.id,
      'id': template.id,
      'position': index,
      'name': template.name,
      'default_amount': template.defaultAmount,
      'category': template.category.name,
      'frequency': template.frequency.name,
      'due_day': template.dueDay,
      'anchor_date': _day(template.anchorDate),
      'active': template.active ? 1 : 0,
      'effective_from': _day(template.effectiveFrom),
      'effective_until': _day(template.effectiveUntil),
      'preferred_earner_id': template.preferredEarnerId,
      'archived': template.archived ? 1 : 0,
      'note': template.note,
    });
  }
  for (final entry in ledger.recurringSnapshots.entries) {
    for (var index = 0; index < entry.value.length; index++) {
      final snapshot = entry.value[index];
      await txn.insert('cycle_recurring_snapshots', {
        'household_id': profile.id,
        'cycle_id': entry.key,
        'position': index,
        'template_id': snapshot.templateId,
        'name': snapshot.name,
        'amount': snapshot.amount,
        'category': snapshot.category.name,
      });
    }
  }
  for (var index = 0; index < ledger.recurringOccurrences.length; index++) {
    final item = ledger.recurringOccurrences[index];
    if (item.householdId != profile.id) continue;
    await txn.insert('recurring_occurrences', {
      'id': item.id,
      'household_id': item.householdId,
      'position': index,
      'template_id': item.templateId,
      'name': item.name,
      'amount': item.amount,
      'category_name': item.categoryName,
      'due_date': _day(item.dueDate),
      'paid_expense_id': item.paidExpenseId,
      'preferred_earner_id': item.preferredEarnerId,
      'status': item.status.name,
      'needs_review': item.needsReview ? 1 : 0,
      'review_from': _day(item.reviewFrom),
      'review_until': _day(item.reviewUntil),
    });
  }
  for (var index = 0; index < ledger.templateRevisions.length; index++) {
    final revision = ledger.templateRevisions[index];
    if (revision.householdId != profile.id) continue;
    await txn.insert('recurring_template_revisions', {
      'id': revision.id,
      'household_id': revision.householdId,
      'position': index,
      'template_id': revision.templateId,
      'effective_from': _day(revision.effectiveFrom),
      'effective_until': _day(revision.effectiveUntil),
      'name': revision.name,
      'amount': revision.amount,
      'category': revision.category.name,
      'frequency': revision.frequency.name,
      'due_day': revision.dueDay,
      'anchor_date': _day(revision.anchorDate),
      'window_start': _day(revision.windowStart),
      'window_end': _day(revision.windowEnd),
      'note': revision.note,
      'preferred_earner_id': revision.preferredEarnerId,
    });
  }
  for (var index = 0; index < ledger.cycleExpenses.length; index++) {
    final expense = ledger.cycleExpenses[index];
    await txn.insert('cycle_expenses', {
      'household_id': profile.id,
      'id': expense.id,
      'position': index,
      'cycle_id': expense.cycleId,
      'template_id': expense.templateId,
      'name': expense.name,
      'amount': expense.amount,
      'category': expense.category.name,
      'is_recurring_instance': expense.isRecurringInstance ? 1 : 0,
    });
  }
  for (final entry in ledger.savingsByCycle.entries) {
    await txn.insert('savings_by_cycle', {
      'household_id': profile.id,
      'cycle_id': entry.key,
      'amount': entry.value,
    });
  }
  for (var index = 0; index < ledger.salaryPayments.length; index++) {
    final payment = ledger.salaryPayments[index];
    if (payment.householdId != null && payment.householdId != profile.id) {
      continue;
    }
    await txn.insert('salary_payments', {
      'id': payment.id,
      'household_id': payment.householdId ?? profile.id,
      'position': index,
      'salary_cycle_id': payment.salaryCycleId,
      'earner_cycle_id': payment.earnerCycleId,
      'earner_member_id': payment.earnerMemberId,
      'earner_name': payment.earnerName,
      'amount': payment.amount,
      'currency_code': payment.currencyCode,
      'received_date': _day(payment.receivedDate),
      'payment_method': payment.paymentMethod?.name,
      'notes': payment.notes,
      'status': payment.status.name,
      'reference': payment.reference,
      'created_by_member_id': payment.createdByMemberId,
      'created_at': _stamp(payment.createdAt),
    });
  }
  for (var index = 0; index < ledger.otherIncomes.length; index++) {
    final income = ledger.otherIncomes[index];
    if (income.householdId != profile.id) continue;
    await txn.insert('other_incomes', {
      'id': income.id,
      'household_id': income.householdId,
      'position': index,
      'kind': income.kind.name,
      'amount': income.amount,
      'currency_code': income.currencyCode,
      'status': income.status.name,
      'received_date': _day(income.receivedDate),
      'expected_date': _day(income.expectedDate),
      'title': income.title,
      'description': income.description,
      'payment_method': income.paymentMethod,
      'created_by_member_id': income.createdByMemberId,
      'created_at': _stamp(income.createdAt),
    });
  }
  for (var index = 0; index < ledger.savingsContributions.length; index++) {
    final item = ledger.savingsContributions[index];
    if (item.householdId != profile.id) continue;
    await txn.insert('savings_contributions', {
      'id': item.id,
      'household_id': item.householdId,
      'position': index,
      'amount': item.amount,
      'contribution_date': _day(item.date),
      'cycle_id': item.cycleId,
    });
  }
  for (var index = 0; index < ledger.actualExpenses.length; index++) {
    final expense = ledger.actualExpenses[index];
    if (expense.householdId != profile.id) continue;
    await txn.insert('actual_expenses', {
      'id': expense.id,
      'household_id': expense.householdId,
      'position': index,
      'salary_cycle_id': expense.salaryCycleId,
      'title': expense.title,
      'category': expense.category.name,
      'amount': expense.amount,
      'currency_code': expense.currencyCode,
      'expense_date': _day(expense.expenseDate),
      'payment_method': expense.paymentMethod.name,
      'description': expense.description,
      'created_by_member_id': expense.createdByMemberId,
      'linked_recurring_expense_id': expense.linkedRecurringExpenseId,
      'linked_request_id': expense.linkedRequestId,
      'linked_allocation_id': expense.linkedAllocationId,
      'linked_scheduled_purchase_id': expense.linkedScheduledPurchaseId,
      'created_at': _stamp(expense.createdAt),
      'updated_at': _stamp(expense.updatedAt),
    });
  }
  for (var index = 0; index < ledger.auditLog.length; index++) {
    final entry = ledger.auditLog[index];
    if (entry.householdId != profile.id) continue;
    await txn.insert('financial_audit', {
      'id': entry.id,
      'household_id': entry.householdId,
      'position': index,
      'actor_id': entry.actorId,
      'action': entry.action,
      'at': _stamp(entry.at),
      'detail': entry.detail,
    });
  }
  for (final preference in ledger.notificationPreferences) {
    if (preference.householdId != profile.id) continue;
    await txn.insert('notification_preferences', {
      'household_id': profile.id,
      'member_id': preference.memberId,
      'due_soon': preference.dueSoon ? 1 : 0,
      'overdue': preference.overdue ? 1 : 0,
      'request_updates': preference.requestUpdates ? 1 : 0,
    });
  }
  await _insertDocuments(txn, profile.id, ledger);
}

HouseholdProfile _profileFor(MockHouseholdStore store, String id) {
  return store.adoptHousehold(id);
}

void _clearFinancials(HouseholdLedger ledger) {
  ledger.templates.clear();
  ledger.templateRevisions.clear();
  ledger.cycleExpenses.clear();
  ledger.recordedCycles.clear();
  ledger.savingsByCycle.clear();
  ledger.salaryPayments.clear();
  ledger.recurringSnapshots.clear();
  ledger.actualExpenses.clear();
  ledger.earnerCycles.clear();
  ledger.salaryRevisions.clear();
  ledger.otherIncomes.clear();
  ledger.recurringOccurrences.clear();
  ledger.savingsContributions.clear();
  ledger.auditLog.clear();
  ledger.requests.clear();
  ledger.approvalHistory.clear();
  ledger.carryForward.clear();
  ledger.allocations.clear();
  ledger.scheduled.clear();
  ledger.inventory.clear();
  ledger.notifications.clear();
  ledger.notificationPreferences.clear();
  ledger.openingBalance = null;
}

Future<void> _insertDocuments(
  DatabaseExecutor txn,
  String householdId,
  HouseholdLedger ledger,
) async {
  Future<void> write(String kind, List<Map<String, dynamic>> rows) async {
    for (var index = 0; index < rows.length; index++) {
      final body = rows[index];
      await txn.insert('ledger_records', {
        'household_id': householdId,
        'kind': kind,
        'position': index,
        'record_id': body['id'] as String,
        'body': jsonEncode(body),
      });
    }
  }

  await write('request', [for (final item in ledger.requests) item.toJson()]);
  await write('approval', [
    for (final item in ledger.approvalHistory) item.toJson(),
  ]);
  await write('carry_forward', [
    for (final item in ledger.carryForward) item.toJson(),
  ]);
  await write('allocation', [
    for (final item in ledger.allocations) item.toJson(),
  ]);
  await write('scheduled', [
    for (final item in ledger.scheduled) item.toJson(),
  ]);
  await write('inventory', [
    for (final item in ledger.inventory) item.toJson(),
  ]);
  await write('notification', [
    for (final item in ledger.notifications) item.toJson(),
  ]);
}

Future<void> _loadDocuments(HouseholdLedger ledger, String householdId) async {
  final rows = await _active!.query(
    'ledger_records',
    where: 'household_id = ?',
    whereArgs: [householdId],
    orderBy: 'position',
  );
  for (final row in rows) {
    final body = Map<String, dynamic>.from(
      jsonDecode(row['body'] as String) as Map,
    );
    switch (row['kind'] as String) {
      case 'request':
        ledger.requests.add(PurchaseRequest.fromJson(body));
      case 'approval':
        ledger.approvalHistory.add(ApprovalEvent.fromJson(body));
      case 'carry_forward':
        ledger.carryForward.add(CarryForwardItem.fromJson(body));
      case 'allocation':
        ledger.allocations.add(AllocationHold.fromJson(body));
      case 'scheduled':
        ledger.scheduled.add(ScheduledPurchase.fromJson(body));
      case 'inventory':
        ledger.inventory.add(InventoryItem.fromJson(body));
      case 'notification':
        final parsed = AppNotification.fromJson(body);
        ledger.notifications.add(
          parsed.householdId.isEmpty
              ? parsed.copyWith(householdId: householdId)
              : parsed,
        );
    }
  }
}

HouseholdMember _memberFromRow(Map<String, Object?> row) {
  final permissions = Map<String, dynamic>.from(
    jsonDecode(row['permissions_json'] as String) as Map,
  );
  return HouseholdMember(
    id: row['id'] as String,
    name: row['name'] as String,
    role: AppRole.fromJson(row['role']),
    permissions: FamilyPermissions.fromJson(permissions),
    householdId: row['household_id'] as String,
    pinDigest: row['pin_digest'] as String,
  );
}

Future<List<EarnerSalaryConfig>> _earners(String householdId) async {
  final rows = await _rows(
    'earner_salary_configs',
    householdId,
  );
  return [
    for (final row in rows)
      EarnerSalaryConfig(
        memberId: row['member_id'] as String,
        earnerName: row['earner_name'] as String,
        currencyCode: row['currency_code'] as String,
        expectedAmount: _intOrNull(row['expected_amount']),
        salaryDay: _intOrNull(row['salary_day']),
        active: _flag(row['active']),
        frequency: enumByName(SalaryFrequency.values, row['frequency']),
        anchorDate: _parseDay(row['anchor_date']),
        effectiveFrom: _parseDay(row['effective_from']),
        createdAt: _parseStamp(row['created_at']),
        updatedAt: _parseStamp(row['updated_at']),
      ),
  ];
}

Future<List<SalaryRevision>> _revisions(String householdId) async {
  final rows = await _rows('salary_revisions', householdId);
  return [
    for (final row in rows)
      SalaryRevision(
        id: row['id'] as String,
        householdId: row['household_id'] as String,
        memberId: row['member_id'] as String,
        amount: _int(row['amount']),
        salaryDay: _int(row['salary_day']),
        currencyCode: row['currency_code'] as String,
        frequency: enumByName(SalaryFrequency.values, row['frequency']),
        effectiveFrom: _parseDay(row['effective_from'])!,
        createdAt: _parseStamp(row['created_at'])!,
        anchorDate: _parseDay(row['anchor_date']),
      ),
  ];
}

Future<List<EarnerSalaryCycle>> _earnerCycles(String householdId) async {
  final database = await _database();
  final rows = await database.query(
    'earner_salary_cycles',
    where: 'household_id = ?',
    whereArgs: [householdId],
    orderBy: 'start_date, id',
  );
  return [
    for (final row in rows)
      EarnerSalaryCycle(
        id: row['id'] as String,
        householdId: row['household_id'] as String,
        earnerId: row['earner_id'] as String,
        start: _parseDay(row['start_date'])!,
        end: _parseDay(row['end_date'])!,
        expectedSalary: _intOrNull(row['expected_salary']),
        currencyCode: row['currency_code'] as String,
        salaryDay: _int(row['salary_day']),
        frequency: enumByName(SalaryFrequency.values, row['frequency']),
        status: enumByName(EarnerCycleStatus.values, row['status']),
        openedAt: _parseDay(row['opened_at']),
        frozenAt: _parseDay(row['frozen_at']),
      ),
  ];
}

Future<List<SalaryCycle>> _householdCycles(String householdId) async {
  final database = await _database();
  final rows = await database.query(
    'household_salary_cycles',
    where: 'household_id = ?',
    whereArgs: [householdId],
    orderBy: 'id',
  );
  return [
    for (final row in rows)
      SalaryCycle(
        id: row['id'] as String,
        start: _parseDay(row['start_date'])!,
        end: _parseDay(row['end_date'])!,
        income: _double(row['income']),
      ),
  ];
}

Future<List<RecurringExpenseTemplate>> _templates(String householdId) async {
  final rows = await _rows('recurring_templates', householdId);
  return [
    for (final row in rows)
      RecurringExpenseTemplate(
        id: row['id'] as String,
        name: row['name'] as String,
        defaultAmount: _double(row['default_amount']),
        category: enumByName(ExpenseCategory.values, row['category']),
        frequency: enumByName(RecurrenceFrequency.values, row['frequency']),
        dueDay: _intOrNull(row['due_day']),
        anchorDate: _parseDay(row['anchor_date']),
        active: _flag(row['active']),
        effectiveFrom: _parseDay(row['effective_from']),
        effectiveUntil: _parseDay(row['effective_until']),
        preferredEarnerId: row['preferred_earner_id'] as String?,
        note: row['note'] as String? ?? '',
        archived: _flag(row['archived']),
      ),
  ];
}

Future<List<RecurringTemplateRevision>> _templateRevisions(
  String householdId,
) async {
  final rows = await _rows('recurring_template_revisions', householdId);
  return [
    for (final row in rows)
      RecurringTemplateRevision(
        id: row['id'] as String,
        householdId: row['household_id'] as String,
        templateId: row['template_id'] as String,
        effectiveFrom: _parseDay(row['effective_from'])!,
        effectiveUntil: _parseDay(row['effective_until']),
        name: row['name'] as String,
        amount: _double(row['amount']),
        category: enumByName(ExpenseCategory.values, row['category']),
        frequency: enumByName(RecurrenceFrequency.values, row['frequency']),
        dueDay: _intOrNull(row['due_day']),
        anchorDate: _parseDay(row['anchor_date']),
        windowStart: _parseDay(row['window_start']),
        windowEnd: _parseDay(row['window_end']),
        note: row['note'] as String? ?? '',
        preferredEarnerId: row['preferred_earner_id'] as String?,
      ),
  ];
}

Future<Map<String, List<CycleRecurringSnapshot>>> _snapshots(
  String householdId,
) async {
  final rows = await _rows('cycle_recurring_snapshots', householdId);
  final grouped = <String, List<CycleRecurringSnapshot>>{};
  for (final row in rows) {
    final cycleId = row['cycle_id'] as String;
    grouped.putIfAbsent(cycleId, () => []).add(
          CycleRecurringSnapshot(
            cycleId: cycleId,
            templateId: row['template_id'] as String,
            name: row['name'] as String,
            amount: _double(row['amount']),
            category: enumByName(ExpenseCategory.values, row['category']),
          ),
        );
  }
  return grouped;
}

Future<List<RecurringOccurrence>> _occurrences(String householdId) async {
  final rows = await _rows('recurring_occurrences', householdId);
  return [
    for (final row in rows)
      RecurringOccurrence(
        id: row['id'] as String,
        householdId: row['household_id'] as String,
        templateId: row['template_id'] as String,
        name: row['name'] as String,
        amount: _int(row['amount']),
        categoryName: row['category_name'] as String,
        dueDate: _parseDay(row['due_date'])!,
        paidExpenseId: row['paid_expense_id'] as String?,
        preferredEarnerId: row['preferred_earner_id'] as String?,
        status: _occurrenceStatus(row['status']),
        needsReview: _flag(row['needs_review']),
        reviewFrom: _parseDay(row['review_from']),
        reviewUntil: _parseDay(row['review_until']),
      ),
  ];
}

Future<List<CycleExpense>> _cycleExpenses(String householdId) async {
  final rows = await _rows('cycle_expenses', householdId);
  return [
    for (final row in rows)
      CycleExpense(
        id: row['id'] as String,
        cycleId: row['cycle_id'] as String,
        templateId: row['template_id'] as String?,
        name: row['name'] as String,
        amount: _double(row['amount']),
        category: enumByName(ExpenseCategory.values, row['category']),
        isRecurringInstance: _flag(row['is_recurring_instance']),
      ),
  ];
}

Future<Map<String, double>> _savings(String householdId) async {
  final database = await _database();
  final rows = await database.query(
    'savings_by_cycle',
    where: 'household_id = ?',
    whereArgs: [householdId],
  );
  return {
    for (final row in rows) row['cycle_id'] as String: _double(row['amount']),
  };
}

Future<List<SalaryPayment>> _payments(String householdId) async {
  final rows = await _rows('salary_payments', householdId);
  return [
    for (final row in rows)
      SalaryPayment(
        id: row['id'] as String,
        salaryCycleId: row['salary_cycle_id'] as String,
        amount: _int(row['amount']),
        currencyCode: row['currency_code'] as String,
        receivedDate: _parseDay(row['received_date'])!,
        paymentMethod: row['payment_method'] == null
            ? null
            : enumByName(SalaryPaymentMethod.values, row['payment_method']),
        notes: row['notes'] as String?,
        status: enumByName(SalaryPaymentStatus.values, row['status']),
        earnerMemberId: row['earner_member_id'] as String?,
        earnerName: row['earner_name'] as String?,
        householdId: row['household_id'] as String?,
        earnerCycleId: row['earner_cycle_id'] as String?,
        reference: row['reference'] as String?,
        createdByMemberId: row['created_by_member_id'] as String?,
        createdAt: _parseStamp(row['created_at']),
      ),
  ];
}

Future<List<OtherIncome>> _otherIncomes(String householdId) async {
  final rows = await _rows('other_incomes', householdId);
  return [
    for (final row in rows)
      OtherIncome(
        id: row['id'] as String,
        householdId: row['household_id'] as String,
        kind: enumByName(OtherIncomeKind.values, row['kind']),
        amount: _int(row['amount']),
        currencyCode: row['currency_code'] as String,
        status: enumByName(OtherIncomeStatus.values, row['status']),
        receivedDate: _parseDay(row['received_date']),
        expectedDate: _parseDay(row['expected_date']),
        title: row['title'] as String?,
        description: row['description'] as String?,
        paymentMethod: row['payment_method'] as String?,
        createdByMemberId: row['created_by_member_id'] as String,
        createdAt: _parseStamp(row['created_at'])!,
      ),
  ];
}

Future<List<SavingsContribution>> _savingsContributions(
  String householdId,
) async {
  final rows = await _rows('savings_contributions', householdId);
  return [
    for (final row in rows)
      SavingsContribution(
        id: row['id'] as String,
        householdId: row['household_id'] as String,
        amount: _int(row['amount']),
        date: _parseDay(row['contribution_date'])!,
        cycleId: row['cycle_id'] as String?,
      ),
  ];
}

Future<List<ActualExpense>> _expenses(String householdId) async {
  final rows = await _rows('actual_expenses', householdId);
  return [
    for (final row in rows)
      ActualExpense(
        id: row['id'] as String,
        householdId: row['household_id'] as String,
        salaryCycleId: row['salary_cycle_id'] as String,
        title: row['title'] as String,
        category: enumByName(ExpenseCategory.values, row['category']),
        amount: _int(row['amount']),
        currencyCode: row['currency_code'] as String,
        expenseDate: _parseDay(row['expense_date'])!,
        paymentMethod:
            enumByName(ExpensePaymentMethod.values, row['payment_method']),
        description: row['description'] as String?,
        createdByMemberId: row['created_by_member_id'] as String,
        linkedRecurringExpenseId: row['linked_recurring_expense_id'] as String?,
        linkedRequestId: row['linked_request_id'] as String?,
        linkedAllocationId: row['linked_allocation_id'] as String?,
        linkedScheduledPurchaseId:
            row['linked_scheduled_purchase_id'] as String?,
        createdAt: _parseStamp(row['created_at'])!,
        updatedAt: _parseStamp(row['updated_at'])!,
      ),
  ];
}

Future<List<FinancialAuditEntry>> _audit(String householdId) async {
  final rows = await _rows('financial_audit', householdId);
  return [
    for (final row in rows)
      FinancialAuditEntry(
        id: row['id'] as String,
        householdId: row['household_id'] as String,
        actorId: row['actor_id'] as String,
        action: row['action'] as String,
        at: _parseStamp(row['at'])!,
        detail: row['detail'] as String?,
      ),
  ];
}

Future<List<NotificationPreference>> _notificationPreferences(
  String householdId,
) async {
  final database = await _database();
  final rows = await database.query(
    'notification_preferences',
    where: 'household_id = ?',
    whereArgs: [householdId],
  );
  return [
    for (final row in rows)
      NotificationPreference(
        householdId: row['household_id'] as String,
        memberId: row['member_id'] as String,
        dueSoon: _int(row['due_soon']) == 1,
        overdue: _int(row['overdue']) == 1,
        requestUpdates: _int(row['request_updates']) == 1,
      ),
  ];
}

Future<List<Map<String, Object?>>> _rows(
  String table,
  String householdId,
) async {
  final database = await _database();
  return database.query(
    table,
    where: 'household_id = ?',
    whereArgs: [householdId],
    orderBy: 'position',
  );
}

Future<Database> _database() async {
  final database = _active;
  if (database == null) {
    throw StateError('The household database is not open.');
  }
  return database;
}

Database? _active;

String? _day(DateTime? value) {
  if (value == null) return null;
  final year = value.year.toString().padLeft(4, '0');
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

String? _stamp(DateTime? value) => value?.toIso8601String();

DateTime? _parseDay(Object? raw) {
  if (raw == null) return null;
  final parts = (raw as String).split('-');
  return DateTime(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

DateTime? _parseStamp(Object? raw) {
  if (raw == null) return null;
  return DateTime.parse(raw as String);
}

int _int(Object? value) => (value as num).toInt();

int? _intOrNull(Object? value) => value == null ? null : (value as num).toInt();

double _double(Object? value) => (value as num).toDouble();

bool _flag(Object? value) => value == 1 || value == true;

RecurringOccurrenceStatus _occurrenceStatus(Object? value) {
  if (value == null || value == '') {
    return RecurringOccurrenceStatus.scheduled;
  }
  return enumByName(RecurringOccurrenceStatus.values, value);
}
