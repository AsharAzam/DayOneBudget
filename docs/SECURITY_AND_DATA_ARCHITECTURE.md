# Security and data architecture

Last documentation update: 9 December 2026.

Application version: `1.0.0+1`. Schema version: 7. Encryption is not a schema version.

Related money rules: [FINANCIAL_BUSINESS_RULES.md](FINANCIAL_BUSINESS_RULES.md).

## What is implemented

### Local database

`HouseholdDatabase` opens `family_budget.db` under the platform database directory. Schema creation and upgrades are `createHouseholdSchema` and `upgradeHouseholdSchema`. The current version constant is 7.

`sqlcipher_export` copies tables into a plaintext backup snapshot and does not copy `PRAGMA user_version`. `exportPlainSnapshot` writes the live `user_version` onto that snapshot before detach. Without that stamp, encrypted backups were rejected as schema 0.

On Android, iOS, and macOS, `sqlCipherSupported` is true. When the user turns encryption on, the file is opened with SQLCipher and the device key. Windows and Linux always use plaintext `sqflite_common_ffi`. Unit tests on Windows do not prove SQLCipher.

The running app passes `SecureDbKeyStore` from `AppBootstrap`. Keys:

| Secret | Store | Name |
|---|---|---|
| Device key | `flutter_secure_storage` via `SecureDbKeyStore` | `db_device_key` |
| Encryption flag | same | `db_encryption_enabled` |
| Session token | `SecureTokenStore` | `auth_token` |
| Remembered email | `SecureTokenStore` | `remembered_email` |

The device key is separate from the session token. Migration and recovery tests assert those names stay distinct.

`dbKeyStoreProvider` defaults to `MemoryDbKeyStore` so tests do not touch the keystore. `AppBootstrap` overrides it for the real process.

### Password hashing

New account passwords use Argon2id from `cryptography` 2.9.0 (`lib/features/auth/domain/password_hash.dart`). No extra package was added. `cryptography_flutter` does not provide Argon2, so `PasswordHasher` calls `DartArgon2id` directly, with `maxIsolates` 0 and no timer yield. The derivation stays on the calling isolate and can finish inside a widget test. The result is still RFC 9106 Argon2id version 19.

Parameters, stored with every new hash:

| Parameter | Value |
|---|---|
| Algorithm | Argon2id, version 19 |
| Memory | 19456 KiB (19 MiB) |
| Iterations | 2 |
| Parallelism | 1 |
| Hash length | 32 bytes |
| Salt | 16 random bytes, unique per hash |

The stored string looks like `argon2id$v=19$m=19456,t=2,p=1$<salt>$<hash>`. Verification reads those parameters. A damaged encoding, or parameters outside memory 8–65536 KiB, 1–4 iterations, and parallelism 1–2, is treated as a mismatch. The password, salt, and hash are not logged, and the password is not written to SQLite. Sign-in still accepts a non-empty legacy password that would not pass the new 8-character rule, so an existing account is not locked out. Registration and password reset use that rule.

`SecretHash` remains only for two cases. A password or PIN saved before this change still verifies. A session token still uses it, because the token is 24 random bytes in `SecureTokenStore`, not a password. `auth_token` and `remembered_email` are unchanged.

A correct legacy password is replaced with Argon2id in the same save. If that save throws, the in-memory digest and the stored account map go back to the legacy value. The person is not signed in and is not asked to reset. The next successful sign-in tries the migration again. Schema version stays 7 because `passwordDigest` is already an opaque string inside the account JSON.

A missing account and a wrong password both return `Email or password is incorrect.` The check spends one Argon2id derivation on those failures so the response time does not show whether the email exists. Registration still says when an email is already registered.

### PIN verification

A household PIN is a separate 4-digit member unlock. It is not the account password. The same Argon2id settings are not used: 10,000 values do not become a strong password by spending 19 MiB, and member unlock has to stay quick.

New PINs use HMAC-SHA256 (`pin1`) with a unique 16-byte salt stored beside the MAC in `household_members.pin_digest`. The salt travels with the backup, so a restore on this device still unlocks the member. A correct legacy PIN is rewritten to `pin1` after it matches. A failed save puts the old digest back.

Someone who copies the database can still try every PIN for that member. That is the limit of a 4-digit PIN. There is no attempt counter yet.

### Encrypted backups (FBA1)

`lib/core/storage/backup_envelope.dart`:

- Magic bytes `FBA1`, envelope version 1.
- PBKDF2-HMAC-SHA256, 600,000 iterations, 256-bit key.
- AES-256-GCM. Salt 16 bytes, nonce 12, tag 16. Ciphertext follows.
- The passphrase is not stored.
- Writers and readers reject iteration counts below 600,000 before key derivation.
- A wrong passphrase, a damaged tag, a truncated file, an unsupported envelope version, or a missing backup file raises `BackupException` and does not replace the live database.
- Legacy plaintext schema 7 files are still recognized by the SQLite header and can be restored.

When the live database is encrypted, a backup snapshots to a private staging file, then wraps that snapshot. Restore decrypts to `restore.fbai-staging` beside the database, validates, then installs. Staging is deleted in a `finally` block.

`restoreHouseholdBackup` copies a safety file before replacing the live database. Failure copies the safety file back. The reopen used to verify a restore does not delete `.safety` early (`cleanupLeftovers: false`).

### Migration and recovery

`migrateToEncrypted` (`lib/core/storage/encryption_migration.dart`) checkpoints, exports, checks integrity and schema 7, renames the plaintext file to `.plain-kept`, and only then sets the encryption flag. A failure before the flag is saved puts the plaintext file back.

`planDatabaseOpen` (`lib/core/storage/database_recovery.dart`) refuses to invent a database when:

- the device key is missing and no plaintext copy remains,
- secure storage cannot be read,
- the flag says encrypted but the file is still SQLite,
- the encrypted file is missing,
- a recovered file has no households (`.recovery-blocked` stops the next launch from seeding).

A missing key while `.plain-kept` is still a SQLite file restores that copy and turns the flag off. It does not create a new key. The code does not disable encryption for an existing encrypted file just because the key is missing.

The first successful encrypted open keeps `.plain-kept`. The next successful open deletes it.

### Temporary files

These sit next to the database file, in the app database directory:

`.fbai-staging`, `.encrypted-new`, `.open-attempt`, `.failed-encrypted`, `.safety`, `.incoming`, `.replaced`, `.plain-kept`, `.defer-plain-delete`, `.recovered-plain`, `.recovery-blocked`.

Startup removes staging, encrypted-new, failed-encrypted, and open-attempt files. WAL and SHM files are left for SQLite except when a plaintext copy is promoted or a migration export starts. Deletion is an ordinary file delete. It does not prove bytes are gone from flash.

### Android backup exclusion

`android/app/src/main/res/xml/backup_rules.xml` excludes the database, file, and sharedpref domains. The manifest points `fullBackupContent` at that resource. A literal `fullBackupContent="false"` is not valid for this build.

### What the Backup screen tells the user

`BackupScreen` states whether this platform can encrypt, whether the live database is encrypted, that new encrypted backups need a passphrase, that a forgotten passphrase cannot be recovered, and that losing the device key can make the file unopenable. English and Urdu strings are in `app_strings.dart`.

## What has been tested

Separate these four labels. A Windows unit test is not a SQLCipher result.

### Implemented

Encryption, the open plan, migration rollback, envelope backups, and restore rollback are in the library code. Schema version remains 7.

### Automated-test verified

Windows unit tests cover the recovery plan, envelope rejection (header, version, iterations, length, missing file), migration rollback with a stand-in export, backup tamper (ciphertext byte and GCM tag), wrong passphrase, legacy and fresh plaintext restore, and the backup screen copy. Those tests do not open SQLCipher. The full `flutter test` count is recorded in [PROJECT_CURRENT_STATUS.md](PROJECT_CURRENT_STATUS.md). `integration_test/` is not part of that count.

### Physical-device verified

On 9 December 2026, `flutter test -d RFCYA096ESK integration_test/sqlcipher_device_test.dart` passed on SM A366B (Android 17, arm64). The probe file was `sqlcipher_probe.db`. The test:

- Turned encryption on with SQLCipher and confirmed the file no longer starts with the SQLite header.
- Closed and opened the encrypted file twice. Integrity was `ok` and `user_version` stayed 7. The retained plaintext copy survived the first open and was removed after the second successful open.
- Kept the seeded household, four members, Amina's salary config, the Rent recurring template, notification records, a salary payment, an expense, and a savings contribution.
- Wrote another savings row after encryption and read it back after a later open.
- Exported an FBA1 backup. A missing file, a truncated file, an unsupported envelope version, a wrong passphrase, and a corrupted ciphertext each left the live encrypted bytes unchanged. Staging files were removed.
- Restored the correct passphrase into a new SQLCipher file and read the same records back.
- Rejected a wrong device key and a plaintext open without changing the encrypted bytes.

The probe uses `MemoryDbKeyStore`. It does not write `db_device_key` or `db_encryption_enabled`, so it does not encrypt `family_budget.db`. It also does not kill the app process, and it does not tap the Backup screen.

Earlier the same day, a debug `flutter run` installed on this phone. That launch is not the SQLCipher probe. An earlier emulator `assembleDebug` failed on compileSdk before `android/build.gradle.kts` raised library modules to 36.

### Not yet verified

- iOS simulator or device. No iOS target is connected to this Windows host.
- macOS. No macOS target is connected.
- Secure-storage survival of the device key across an operating-system process restart.
- The Backup screen encryption switch on a phone.
- Crash drills on device for every migration interruption point. Windows covers that control flow with a fake export.

## Remaining security work

| Item | Status |
|---|---|
| Real-device SQLCipher verification | Android physical device verified on 9 December 2026. iOS and macOS not verified |
| Crash-recovery drills on device for the migration points | Pending on device. Windows covers the control flow with a fake export |
| Replace `SecretHash` for passwords and PINs | Done for new hashes and for legacy values after a successful sign-in. Session tokens still use `SecretHash`. A copied database can still search a 4-digit PIN |
| Production security review of key storage, backup, and logging | Pending. Milestone 6 |

## Platform matrix

| Platform | Database | Encryption in code | Verified by a SQLCipher test |
|---|---|---|---|
| Android | sqflite / SQLCipher when enabled | Yes | Yes, SM A366B on 9 December 2026 |
| iOS | sqflite / SQLCipher when enabled | Yes | No |
| macOS | sqflite / SQLCipher when enabled | Yes | No |
| Windows | sqflite_common_ffi plaintext | No | Not applicable. Plaintext unit tests pass on this host |
| Linux | sqflite_common_ffi plaintext | No | Not applicable. Not executed on this host |
