import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/storage/backup_envelope.dart';
import 'package:day_one_budget/core/storage/encryption_migration.dart';
import 'package:day_one_budget/core/storage/household_backup.dart';
import 'package:day_one_budget/core/storage/sqlcipher_io.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/features/backup/data/backup_file_port.dart';
import 'package:day_one_budget/features/backup/presentation/passphrase_dialog.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key, this.encryptionAvailable});

  /// Overrides platform detection in tests. Production uses SQLCipher support.
  final bool? encryptionAvailable;

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  var _busy = false;
  var _creating = false;
  String? _status;
  var _failed = false;

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final store = ref.watch(mockStoreProvider);
    final encryptionAvailable =
        widget.encryptionAvailable ?? sqlCipherSupported;
    final last =
        _lastBackup(strings, store.lastBackupAt, store.lastBackupLabel);
    return Scaffold(
      appBar: AppBar(title: Text(strings.backupTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Text(strings.backupIntro,
              style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 16),
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.warningTint,
              borderRadius: BorderRadius.circular(16),
              border:
                  Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                strings.backupSensitive,
                key: const Key('backup-sensitive'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.ink,
                    ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(strings.backupLastHeading,
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(last, key: const Key('backup-last')),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            encryptionAvailable
                ? (store.databaseEncrypted
                    ? strings.encryptionOn
                    : strings.encryptionOff)
                : strings.encryptionUnsupported,
            key: Key(
              store.databaseEncrypted ? 'encryption-on' : 'encryption-state',
            ),
          ),
          if (_status != null) ...[
            const SizedBox(height: 16),
            DecoratedBox(
              decoration: BoxDecoration(
                color: _failed ? AppColors.dangerTint : AppColors.emeraldTint,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_status!, key: const Key('backup-status')),
              ),
            ),
          ],
          const SizedBox(height: 20),
          if (encryptionAvailable && !store.databaseEncrypted) ...[
            PrimaryButton(
              key: const Key('backup-enable-encryption'),
              label: strings.enableEncryption,
              icon: Icons.lock_outline,
              onPressed: _busy ? null : () => _enableEncryption(strings),
            ),
            const SizedBox(height: 12),
          ],
          PrimaryButton(
            key: const Key('backup-create'),
            label: strings.createBackup,
            icon: Icons.download_outlined,
            loading: _busy && _creating,
            onPressed: _busy ? null : () => _create(strings),
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            key: const Key('backup-restore'),
            label: strings.restoreBackup,
            icon: Icons.restore_rounded,
            destructive: true,
            loading: _busy && !_creating,
            onPressed: _busy ? null : () => _restore(strings),
          ),
        ],
      ),
    );
  }

  String _lastBackup(AppStrings strings, String? at, String? label) {
    if (at == null || at.isEmpty) return strings.noBackupYet;
    final parsed = DateTime.tryParse(at)?.toLocal();
    final when = parsed == null
        ? at
        : '${parsed.year.toString().padLeft(4, '0')}-'
            '${parsed.month.toString().padLeft(2, '0')}-'
            '${parsed.day.toString().padLeft(2, '0')} '
            '${parsed.hour.toString().padLeft(2, '0')}:'
            '${parsed.minute.toString().padLeft(2, '0')}';
    if (label == null || label.isEmpty) return strings.lastBackup(when);
    return strings.lastBackup('$when · $label');
  }

  Future<void> _create(AppStrings strings) async {
    setState(() {
      _busy = true;
      _creating = true;
      _failed = false;
      _status = null;
    });
    try {
      final destination =
          await ref.read(backupFilePortProvider).chooseDestination();
      if (destination == null || destination.isEmpty || !mounted) return;
      final store = ref.read(mockStoreProvider);
      String? passphrase;
      if (store.databaseEncrypted) {
        passphrase = await _passphrase(strings, creating: true);
        if (passphrase == null || !mounted) return;
      }
      final report = await exportHouseholdBackup(
        store: store,
        destination: destination,
        passphrase: passphrase,
      );
      if (!mounted) return;
      setState(() {
        _failed = false;
        _status =
            strings.backupCreated(report.households, report.schemaVersion);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _status = _message(strings, error);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore(AppStrings strings) async {
    setState(() {
      _busy = true;
      _creating = false;
      _failed = false;
      _status = null;
    });
    final store = ref.read(mockStoreProvider);
    final wasOpen = store.closeBooks != null;
    try {
      final source = await ref.read(backupFilePortProvider).chooseSource();
      if (source == null || source.isEmpty || !mounted) return;
      final kind = await identifyBackupFile(source);
      if (!mounted) return;
      if (kind == BackupFileKind.legacySqlite) {
        final legacy = await ConfirmationDialog.show(
          context,
          title: strings.legacyBackupTitle,
          message: strings.legacyBackupMessage,
          confirmLabel: strings.legacyBackupConfirm,
          cancelLabel: strings.cancel,
          destructive: true,
        );
        if (!legacy || !mounted) return;
        final report = await validateHouseholdBackup(source);
        if (!mounted) return;
        setState(() {
          _status =
              strings.backupChecked(report.households, report.schemaVersion);
        });
        final confirmed = await _confirmReplace(strings);
        if (!confirmed || !mounted) return;
        await installPlaintextBackup(
          store: store,
          plaintextPath: source,
          keys: ref.read(dbKeyStoreProvider),
        );
      } else if (kind == BackupFileKind.envelope) {
        final passphrase = await _passphrase(strings, creating: false);
        if (passphrase == null || !mounted) return;
        final confirmed = await _confirmReplace(strings);
        if (!confirmed || !mounted) return;
        await restoreEnvelopeBackup(
          store: store,
          keys: ref.read(dbKeyStoreProvider),
          backupPath: source,
          passphrase: passphrase,
        );
      } else {
        await validateHouseholdBackup(source);
      }
      await ref.read(appReloadProvider)(strings.restoreSuccess);
    } catch (error) {
      if (wasOpen && store.closeBooks == null) {
        await ref.read(appReloadProvider)(strings.restoreFailed);
        return;
      }
      if (!mounted) return;
      setState(() {
        _failed = true;
        _status = _message(strings, error);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _enableEncryption(AppStrings strings) async {
    final confirmed = await ConfirmationDialog.show(
      context,
      title: strings.enableEncryptionTitle,
      message: strings.enableEncryptionMessage,
      confirmLabel: strings.enableEncryptionConfirm,
      cancelLabel: strings.cancel,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _busy = true;
      _creating = false;
      _failed = false;
      _status = null;
    });
    final store = ref.read(mockStoreProvider);
    final wasOpen = store.closeBooks != null;
    try {
      await migrateToEncrypted(
        store: store,
        keys: ref.read(dbKeyStoreProvider),
      );
      await ref.read(appReloadProvider)(strings.encryptionEnabledNotice);
    } catch (error) {
      if (wasOpen && store.closeBooks == null) {
        await ref.read(appReloadProvider)(_message(strings, error));
        return;
      }
      if (!mounted) return;
      setState(() {
        _failed = true;
        _status = _message(strings, error);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirmReplace(AppStrings strings) {
    return ConfirmationDialog.show(
      context,
      title: strings.restoreWarningTitle,
      message: strings.restoreWarningMessage,
      confirmLabel: strings.restoreConfirm,
      cancelLabel: strings.cancel,
      destructive: true,
    );
  }

  Future<String?> _passphrase(
    AppStrings strings, {
    required bool creating,
  }) {
    return PassphraseDialog.show(
      context,
      title: strings.passphraseTitle,
      message: creating
          ? strings.passphraseCreateMessage
          : strings.passphraseRestoreMessage,
      confirmLabel: strings.confirm,
      cancelLabel: strings.cancel,
      passphraseLabel: strings.passphraseLabel,
      confirmPassphraseLabel: strings.confirmPassphraseLabel,
      mismatchMessage: strings.passphraseMismatch,
      shortMessage: strings.passphraseTooShort,
      requireMatch: creating,
    );
  }

  String _message(AppStrings strings, Object error) {
    if (error is BackupException) return error.message;
    return strings.backupFailed;
  }
}
