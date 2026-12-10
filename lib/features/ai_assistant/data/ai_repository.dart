import 'package:day_one_budget/core/network/api_client.dart';
import 'package:day_one_budget/core/network/api_endpoints.dart';
import 'package:day_one_budget/features/ai_assistant/domain/ai_language.dart';
import 'package:day_one_budget/features/ai_assistant/domain/ai_reply_composer.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';

abstract class AiRepository {
  Future<String> reply({
    required String prompt,
    required AiLanguage language,
    SalaryPlan? plan,
  });
}

class MockAiRepository implements AiRepository {
  MockAiRepository({this.delay = const Duration(milliseconds: 250)});

  final Duration delay;

  @override
  Future<String> reply({
    required String prompt,
    required AiLanguage language,
    SalaryPlan? plan,
  }) async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    return AiReplyComposer.reply(
        prompt: prompt, language: language, plan: plan);
  }
}

class RemoteAiRepository implements AiRepository {
  RemoteAiRepository(this._client);

  final ApiClient _client;

  @override
  Future<String> reply({
    required String prompt,
    required AiLanguage language,
    SalaryPlan? plan,
  }) {
    return _client.post(
      ApiEndpoints.aiAssist,
      {
        'prompt': prompt,
        'language': language.toJson(),
        'salaryCycleId': plan?.cycle.id,
      },
      (json) => (json as Map<String, dynamic>)['reply'] as String,
    );
  }
}
