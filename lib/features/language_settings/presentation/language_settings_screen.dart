import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/features/ai_assistant/domain/ai_language.dart';
import 'package:day_one_budget/features/language_settings/domain/app_language.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class LanguageSettingsScreen extends ConsumerWidget {
  const LanguageSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final settings = ref.watch(languageControllerProvider);
    return Scaffold(
      appBar: AppBar(title: Text(strings.languageTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Text(strings.appLanguage,
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          AppCard(
            child: RadioGroup<AppLanguage>(
              groupValue: settings.appLanguage,
              onChanged: (value) {
                if (value != null) {
                  ref
                      .read(languageControllerProvider.notifier)
                      .setAppLanguage(value);
                }
              },
              child: Column(
                children: [
                  RadioListTile<AppLanguage>(
                    value: AppLanguage.english,
                    title: Text(strings.english),
                  ),
                  RadioListTile<AppLanguage>(
                    value: AppLanguage.urdu,
                    title: Text(strings.urdu),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(strings.aiLanguage,
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          AppCard(
            child: RadioGroup<AiLanguage>(
              groupValue: settings.aiLanguage,
              onChanged: (value) {
                if (value != null) {
                  ref
                      .read(languageControllerProvider.notifier)
                      .setAiLanguage(value);
                }
              },
              child: Column(
                children: [
                  for (final language in AiLanguage.values)
                    RadioListTile<AiLanguage>(
                      value: language,
                      title: Text(_aiLabel(strings, language)),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(strings.romanUrduHelp,
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  String _aiLabel(AppStrings strings, AiLanguage language) {
    return switch (language) {
      AiLanguage.english => strings.english,
      AiLanguage.urdu => strings.urdu,
      AiLanguage.romanUrdu => strings.romanUrdu,
    };
  }
}
