import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/features/ai_assistant/domain/ai_language.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';

/// Deterministic stand-in for the Spring AI endpoint.
abstract final class AiReplyComposer {
  static String reply({
    required String prompt,
    required AiLanguage language,
    SalaryPlan? plan,
  }) {
    final normalized = prompt.toLowerCase();
    final asksRemaining = normalized.contains('left') ||
        normalized.contains('remaining') ||
        normalized.contains('baqi') ||
        normalized.contains('باقی');
    final asksScan =
        normalized.contains('scan') || normalized.contains('اسکین');
    final asksDefer =
        normalized.contains('defer') || normalized.contains('delay');

    if (asksRemaining && plan != null) {
      if (plan.confirmedIncome != null && plan.confirmedIncome! <= 0) {
        return switch (language) {
          AiLanguage.english =>
            'Salary has not been confirmed for this cycle, so it is not available to spend. Nothing is purchased automatically.',
          AiLanguage.urdu =>
            'اس دور کی تنخواہ کی تصدیق نہیں ہوئی، اس لیے یہ خرچ کے لیے دستیاب نہیں۔ کوئی خریداری خود بخود نہیں ہوتی۔',
          AiLanguage.romanUrdu =>
            'Is cycle ki salary confirm nahi hui, is liye yeh spend ke liye available nahi. Koi payment automatic nahi hoti.',
        };
      }
      final money = formatPkr(plan.remaining);
      return switch (language) {
        AiLanguage.english =>
          'This salary cycle still has $money uncommitted. Nothing is purchased automatically.',
        AiLanguage.urdu =>
          'اس تنخواہ کے دور میں $money ابھی باقی ہے۔ کوئی خریداری خود بخود نہیں ہوتی۔',
        AiLanguage.romanUrdu =>
          'Is salary cycle mein abhi $money baqi hai. Koi payment automatic nahi hoti.',
      };
    }
    if (asksScan) {
      return switch (language) {
        AiLanguage.english =>
          'Smart Scan reads one product in a photo, then you review the request before anyone submits it.',
        AiLanguage.urdu =>
          'اسمارٹ اسکین تصویر میں ایک چیز پہچانتا ہے۔ درخواست بھیجنے سے پہلے آپ اسے دیکھتے ہیں۔',
        AiLanguage.romanUrdu =>
          'Smart Scan aik photo mein aik cheez pehchanta hai. Request bhejne se pehle aap review karte hain.',
      };
    }
    if (asksDefer) {
      return switch (language) {
        AiLanguage.english =>
          'An authorized earner can defer a request. Deferring keeps it in the household queue and does not move money.',
        AiLanguage.urdu =>
          'مجاز کمانے والا درخواست مؤخر کر سکتا ہے۔ اس سے رقم نہیں نکلتی۔',
        AiLanguage.romanUrdu =>
          'Sirf authorized earner request defer kar sakta hai. Is se paise nahi nikalte.',
      };
    }
    return switch (language) {
      AiLanguage.english =>
        'I can explain the salary cycle, requests, and Smart Scan. I cannot pay, order, or file taxes.',
      AiLanguage.urdu =>
        'میں تنخواہ کا دور، درخواستیں، اور اسمارٹ اسکین سمجھا سکتا ہوں۔ میں ادائیگی یا آرڈر نہیں کر سکتا۔',
      AiLanguage.romanUrdu =>
        'Main salary cycle, requests, aur Smart Scan samjha sakta hoon. Main payment ya order nahi kar sakta.',
    };
  }
}
