import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/features/ai_assistant/domain/ai_language.dart';
import 'package:day_one_budget/features/language_settings/domain/app_language.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class LanguageSettingsState {
  const LanguageSettingsState({
    this.appLanguage = AppLanguage.english,
    this.aiLanguage = AiLanguage.english,
  });

  final AppLanguage appLanguage;
  final AiLanguage aiLanguage;

  LanguageSettingsState copyWith({
    AppLanguage? appLanguage,
    AiLanguage? aiLanguage,
  }) {
    return LanguageSettingsState(
      appLanguage: appLanguage ?? this.appLanguage,
      aiLanguage: aiLanguage ?? this.aiLanguage,
    );
  }
}

class LanguageController extends Notifier<LanguageSettingsState> {
  @override
  LanguageSettingsState build() => const LanguageSettingsState();

  void setAppLanguage(AppLanguage language) {
    state = state.copyWith(appLanguage: language);
  }

  void setAiLanguage(AiLanguage language) {
    state = state.copyWith(aiLanguage: language);
  }
}

final languageControllerProvider =
    NotifierProvider<LanguageController, LanguageSettingsState>(
        LanguageController.new);

final stringsProvider = Provider<AppStrings>(
  (ref) => AppStrings(ref.watch(languageControllerProvider).appLanguage),
);
