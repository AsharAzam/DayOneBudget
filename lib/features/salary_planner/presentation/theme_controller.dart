import 'package:day_one_budget/core/storage/theme_preference_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

final themePreferenceStoreProvider = Provider<ThemePreferenceStore>(
  (ref) => SecureThemePreferenceStore(const FlutterSecureStorage()),
);

class ThemeModeController extends AsyncNotifier<ThemeMode> {
  @override
  Future<ThemeMode> build() async {
    final stored = await ref.watch(themePreferenceStoreProvider).read();
    return stored ?? ThemeMode.light;
  }

  Future<void> use(ThemeMode mode) async {
    await ref.read(themePreferenceStoreProvider).write(mode);
    state = AsyncData(mode);
  }
}

final themeModeControllerProvider =
    AsyncNotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);
