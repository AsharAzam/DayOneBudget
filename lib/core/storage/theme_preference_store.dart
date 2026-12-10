import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

abstract class ThemePreferenceStore {
  Future<ThemeMode?> read();
  Future<void> write(ThemeMode mode);
}

class MemoryThemePreferenceStore implements ThemePreferenceStore {
  ThemeMode? mode;

  @override
  Future<ThemeMode?> read() async => mode;

  @override
  Future<void> write(ThemeMode mode) async {
    this.mode = mode;
  }
}

class SecureThemePreferenceStore implements ThemePreferenceStore {
  SecureThemePreferenceStore(this._storage);

  final FlutterSecureStorage _storage;
  static const _key = 'theme_mode';

  @override
  Future<ThemeMode?> read() async {
    final raw = await _storage.read(key: _key);
    return switch (raw) {
      'dark' => ThemeMode.dark,
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => null,
    };
  }

  @override
  Future<void> write(ThemeMode mode) {
    return _storage.write(key: _key, value: mode.name);
  }
}
