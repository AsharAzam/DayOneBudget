import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:day_one_budget/core/storage/backup_exception.dart';

/// Schema 7 snapshot wrapped with AES-256-GCM. The passphrase is not stored.
const backupEnvelopeMagic = [0x46, 0x42, 0x41, 0x31]; // FBA1
const backupEnvelopeVersion = 1;
const backupKdfIterations = 600000;

enum BackupFileKind { legacySqlite, envelope, unknown }

BackupFileKind identifyBackupHeader(List<int> header) {
  const sqlite = [
    0x53,
    0x51,
    0x4c,
    0x69,
    0x74,
    0x65,
    0x20,
    0x66,
    0x6f,
    0x72,
    0x6d,
    0x61,
    0x74,
    0x20,
    0x33,
    0x00,
  ];
  if (header.length >= sqlite.length && _prefix(header, sqlite)) {
    return BackupFileKind.legacySqlite;
  }
  if (header.length >= backupEnvelopeMagic.length &&
      _prefix(header, backupEnvelopeMagic)) {
    return BackupFileKind.envelope;
  }
  return BackupFileKind.unknown;
}

Future<BackupFileKind> identifyBackupFile(String path) async {
  final file = File(path);
  if (!await file.exists()) return BackupFileKind.unknown;
  final opened = await file.open();
  try {
    final header = await opened.read(16);
    return identifyBackupHeader(header);
  } finally {
    await opened.close();
  }
}

Future<void> writeBackupEnvelope({
  required String sourcePath,
  required String destinationPath,
  required String passphrase,
  int iterations = backupKdfIterations,
}) async {
  if (passphrase.isEmpty) {
    throw BackupException('Enter a backup passphrase.');
  }
  if (iterations < backupKdfIterations) {
    throw BackupException(
        'The backup passphrase is not protected strongly enough.');
  }
  final salt = _random(16);
  final secretKey = await _derive(passphrase, salt, iterations);
  final box = await AesGcm.with256bits().encrypt(
    await File(sourcePath).readAsBytes(),
    secretKey: secretKey,
  );
  final bytes = BytesBuilder(copy: false);
  bytes.add(backupEnvelopeMagic);
  bytes.add([backupEnvelopeVersion]);
  bytes.add(_uint32(iterations));
  bytes.add(salt);
  bytes.add(box.nonce);
  bytes.add(box.mac.bytes);
  bytes.add(box.cipherText);
  await File(destinationPath).writeAsBytes(bytes.toBytes(), flush: true);
}

Future<void> readBackupEnvelope({
  required String sourcePath,
  required String destinationPath,
  required String passphrase,
}) async {
  if (passphrase.isEmpty) {
    throw BackupException('Enter the backup passphrase.');
  }
  final source = File(sourcePath);
  if (!await source.exists()) {
    throw BackupException('The backup file is missing.');
  }
  final data = await source.readAsBytes();
  if (data.length < 4 + 1 + 4 + 16 + 12 + 16 ||
      identifyBackupHeader(data) != BackupFileKind.envelope) {
    throw BackupException('This file is not an encrypted household backup.');
  }
  final version = data[4];
  if (version != backupEnvelopeVersion) {
    throw BackupException('This encrypted backup is not supported.');
  }
  final iterations = _readUint32(data, 5);
  if (iterations < backupKdfIterations) {
    throw BackupException('This encrypted backup is not supported.');
  }
  final salt = data.sublist(9, 25);
  final nonce = data.sublist(25, 37);
  final mac = data.sublist(37, 53);
  final cipherText = data.sublist(53);
  final secretKey = await _derive(passphrase, salt, iterations);
  try {
    final clear = await AesGcm.with256bits().decrypt(
      SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
      secretKey: secretKey,
    );
    await File(destinationPath).writeAsBytes(clear, flush: true);
  } on SecretBoxAuthenticationError {
    throw BackupException(
      'The passphrase is wrong, or this backup is damaged.',
    );
  }
}

Future<SecretKey> _derive(String passphrase, List<int> salt, int iterations) {
  final kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: iterations,
    bits: 256,
  );
  return kdf.deriveKeyFromPassword(password: passphrase, nonce: salt);
}

List<int> _random(int length) {
  final random = Random.secure();
  return List<int>.generate(length, (_) => random.nextInt(256));
}

List<int> _uint32(int value) {
  final data = ByteData(4);
  data.setUint32(0, value);
  return data.buffer.asUint8List();
}

int _readUint32(List<int> bytes, int offset) {
  final data =
      ByteData.sublistView(Uint8List.fromList(bytes), offset, offset + 4);
  return data.getUint32(0);
}

bool _prefix(List<int> bytes, List<int> prefix) {
  for (var index = 0; index < prefix.length; index++) {
    if (bytes[index] != prefix[index]) return false;
  }
  return true;
}
