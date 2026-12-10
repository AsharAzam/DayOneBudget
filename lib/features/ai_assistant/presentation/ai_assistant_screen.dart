import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/features/ai_assistant/domain/ai_language.dart';
import 'package:day_one_budget/features/ai_assistant/presentation/ai_assistant_controller.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AiAssistantScreen extends ConsumerStatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  ConsumerState<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends ConsumerState<AiAssistantScreen> {
  final _prompt = TextEditingController();

  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    _prompt.clear();
    await ref.read(aiAssistantControllerProvider.notifier).send(text);
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final settings = ref.watch(languageControllerProvider);
    final assistant = ref.watch(aiAssistantControllerProvider);
    final languageName = switch (settings.aiLanguage) {
      AiLanguage.english => strings.english,
      AiLanguage.urdu => strings.urdu,
      AiLanguage.romanUrdu => strings.romanUrdu,
    };
    return Scaffold(
      appBar: AppBar(title: Text(strings.assistant)),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              children: [
                InfoBanner(message: strings.assistantEmpty),
                const SizedBox(height: 8),
                Text(languageName,
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 12),
                if (assistant.messages.isEmpty)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final prompt in [
                        strings.suggestionLeft,
                        strings.suggestionDefer,
                        strings.suggestionScan
                      ])
                        ActionChip(
                            label: Text(prompt),
                            onPressed: () => _send(prompt)),
                    ],
                  ),
                for (final message in assistant.messages) ...[
                  Align(
                    alignment: message.fromUser
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      constraints: const BoxConstraints(maxWidth: 320),
                      decoration: BoxDecoration(
                        color: message.fromUser ? AppColors.navy : Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: message.fromUser
                            ? null
                            : Border.all(color: AppColors.line),
                      ),
                      child: Text(
                        message.text,
                        style: TextStyle(
                            color: message.fromUser
                                ? Colors.white
                                : AppColors.navy),
                      ),
                    ),
                  ),
                ],
                if (assistant.sending)
                  const LinearProgressIndicator(color: AppColors.emerald),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Row(
              children: [
                Expanded(
                    child: AppTextField(
                        controller: _prompt, label: strings.assistantHint)),
                const SizedBox(width: 8),
                SizedBox(
                  width: 96,
                  child: PrimaryButton(
                    label: strings.ask,
                    expand: true,
                    onPressed:
                        assistant.sending ? null : () => _send(_prompt.text),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
