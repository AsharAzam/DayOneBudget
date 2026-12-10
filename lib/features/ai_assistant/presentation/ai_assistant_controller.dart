import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AiMessage {
  const AiMessage({required this.text, required this.fromUser});

  final String text;
  final bool fromUser;
}

class AiAssistantState {
  const AiAssistantState({this.messages = const [], this.sending = false});

  final List<AiMessage> messages;
  final bool sending;

  AiAssistantState copyWith({List<AiMessage>? messages, bool? sending}) {
    return AiAssistantState(
      messages: messages ?? this.messages,
      sending: sending ?? this.sending,
    );
  }
}

class AiAssistantController extends Notifier<AiAssistantState> {
  @override
  AiAssistantState build() => const AiAssistantState();

  Future<void> send(String prompt) async {
    final text = prompt.trim();
    if (text.isEmpty || state.sending) return;
    final language = ref.read(languageControllerProvider).aiLanguage;
    state = state.copyWith(
      sending: true,
      messages: [...state.messages, AiMessage(text: text, fromUser: true)],
    );
    final session = ref.read(sessionControllerProvider);
    final plan = session != null && session.permissions.canViewSalaryPlan
        ? await ref.read(salaryPlannerRepositoryProvider).currentPlan()
        : null;
    final reply = await ref.read(aiRepositoryProvider).reply(
          prompt: text,
          language: language,
          plan: plan,
        );
    state = state.copyWith(
      sending: false,
      messages: [...state.messages, AiMessage(text: reply, fromUser: false)],
    );
  }
}

final aiAssistantControllerProvider =
    NotifierProvider<AiAssistantController, AiAssistantState>(
        AiAssistantController.new);
