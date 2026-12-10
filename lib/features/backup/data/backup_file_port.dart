import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lets the user choose a backup file. Tests substitute their own port.
abstract class BackupFilePort {
  /// A writable path for a new backup, or null if the user cancels.
  Future<String?> chooseDestination();

  /// An existing backup path, or null if the user cancels.
  Future<String?> chooseSource();
}

class FilePickerBackupPort implements BackupFilePort {
  const FilePickerBackupPort();

  @override
  Future<String?> chooseDestination() {
    return FilePicker.platform.saveFile(
      dialogTitle: 'Save household backup',
      fileName: 'day-one-budget-backup.db',
      type: FileType.custom,
      allowedExtensions: const ['db'],
    );
  }

  @override
  Future<String?> chooseSource() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Choose a household backup',
      type: FileType.custom,
      allowedExtensions: const ['db'],
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return null;
    return result.files.single.path;
  }
}

final backupFilePortProvider = Provider<BackupFilePort>(
  (ref) => const FilePickerBackupPort(),
);
