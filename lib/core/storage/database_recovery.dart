/// How [HouseholdDatabase.open] should treat the files it found.
enum DatabaseOpenAction {
  openPlain,
  openEncrypted,
  restorePlaintextCopy,
}

class DatabaseOpenPlan {
  const DatabaseOpenPlan.open(this.action) : error = null;

  const DatabaseOpenPlan.refuse(this.error) : action = null;

  final DatabaseOpenAction? action;
  final String? error;
}

const deviceKeyMissingMessage =
    'The device encryption key is missing. The household file was not replaced. '
    'Restore a backup if you still have its passphrase.';

const deviceKeyUnreadableMessage =
    'The device encryption key could not be read. The household file was not replaced.';

const encryptionMismatchMessage =
    'The encryption setting does not match the household file. The file was not replaced.';

const encryptedFileMissingMessage =
    'The encrypted household file is missing. A new empty household was not created.';

const encryptedOpenFailedMessage =
    'The encrypted household could not be opened. The file was not replaced.';

const emptyRecoveryMessage =
    'The household file could not be recovered. A new empty household was not created.';

/// Chooses an open or a refusal. It does not create a key or a database file.
DatabaseOpenPlan planDatabaseOpen({
  required bool storageReadFailed,
  required bool encryptionEnabled,
  required bool deviceKeyPresent,
  required bool liveFileExists,
  required bool liveFileIsSqlite,
  required bool plainKeptExists,
}) {
  if (storageReadFailed) {
    return const DatabaseOpenPlan.refuse(deviceKeyUnreadableMessage);
  }
  if (!encryptionEnabled) {
    if (liveFileExists && !liveFileIsSqlite) {
      if (plainKeptExists) {
        return const DatabaseOpenPlan.open(
          DatabaseOpenAction.restorePlaintextCopy,
        );
      }
      return const DatabaseOpenPlan.refuse(encryptionMismatchMessage);
    }
    return const DatabaseOpenPlan.open(DatabaseOpenAction.openPlain);
  }
  if (!deviceKeyPresent) {
    if (plainKeptExists) {
      return const DatabaseOpenPlan.open(
        DatabaseOpenAction.restorePlaintextCopy,
      );
    }
    return const DatabaseOpenPlan.refuse(deviceKeyMissingMessage);
  }
  if (!liveFileExists) {
    if (plainKeptExists) {
      return const DatabaseOpenPlan.open(
        DatabaseOpenAction.restorePlaintextCopy,
      );
    }
    return const DatabaseOpenPlan.refuse(encryptedFileMissingMessage);
  }
  if (liveFileIsSqlite) {
    return const DatabaseOpenPlan.refuse(encryptionMismatchMessage);
  }
  return const DatabaseOpenPlan.open(DatabaseOpenAction.openEncrypted);
}
