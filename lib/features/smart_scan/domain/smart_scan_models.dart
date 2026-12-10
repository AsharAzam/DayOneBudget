import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/features/ai_assistant/domain/ai_language.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/smart_scan/domain/ai_product_result.dart';
import 'package:day_one_budget/features/smart_scan/domain/scan_priority.dart';

class DetectedProduct {
  const DetectedProduct({
    required this.names,
    required this.category,
    required this.estimatedPrice,
    required this.priority,
    required this.rationales,
    this.brands = const {},
    this.packageSizes = const {},
    this.units = const {},
    this.quantities = const {},
    this.stockEstimates = const {},
    this.confidence = 0.94,
    this.uncertainFields = const {
      AiField.estimatedPrice,
      AiField.stockEstimate,
    },
  });

  final Map<AiLanguage, String> names;
  final ExpenseCategory category;
  final double estimatedPrice;
  final RequestPriority priority;
  final Map<AiLanguage, String> rationales;
  final Map<AiLanguage, String> brands;
  final Map<AiLanguage, String> packageSizes;
  final Map<AiLanguage, String> units;
  final Map<AiLanguage, double> quantities;
  final Map<AiLanguage, String> stockEstimates;
  final double confidence;
  final Set<AiField> uncertainFields;

  AiProductResult toResult(AiLanguage language) {
    return AiProductResult(
      productName: _text(names, language),
      brand: _text(brands, language),
      category: category,
      packageSize: _text(packageSizes, language),
      suggestedQuantity:
          quantities[language] ?? quantities[AiLanguage.english] ?? 1,
      unit: _text(units, language),
      stockEstimate: _text(stockEstimates, language),
      priority: ScanPriorities.normalize(priority),
      estimatedPrice: estimatedPrice,
      confidence: confidence,
      uncertainFields: uncertainFields,
      rationale: _text(rationales, language),
    );
  }

  static const sampleMilk = DetectedProduct(
    names: {
      AiLanguage.english: 'Full cream milk 1L',
      AiLanguage.urdu: 'فُل کریم دودھ 1 لیٹر',
      AiLanguage.romanUrdu: 'Full cream doodh 1 liter',
    },
    brands: {
      AiLanguage.english: 'Olpers',
      AiLanguage.urdu: 'اولپرز',
      AiLanguage.romanUrdu: 'Olpers',
    },
    packageSizes: {
      AiLanguage.english: '1 L',
      AiLanguage.urdu: '1 لیٹر',
      AiLanguage.romanUrdu: '1 liter',
    },
    units: {
      AiLanguage.english: 'carton',
      AiLanguage.urdu: 'ڈبہ',
      AiLanguage.romanUrdu: 'carton',
    },
    quantities: {
      AiLanguage.english: 1,
      AiLanguage.urdu: 1,
      AiLanguage.romanUrdu: 1,
    },
    stockEstimates: {
      AiLanguage.english: 'Possibly one carton left',
      AiLanguage.urdu: 'ممکن ہے ایک ڈبہ باقی ہو',
      AiLanguage.romanUrdu: 'Shayad ek carton bacha hai',
    },
    category: ExpenseCategory.groceries,
    estimatedPrice: 280,
    priority: RequestPriority.normal,
    rationales: {
      AiLanguage.english:
          'The photo shows one carton of full cream milk. Review every field before submitting.',
      AiLanguage.urdu:
          'تصویر میں ایک فُل کریم دودھ کا ڈبہ ہے۔ بھیجنے سے پہلے ہر خانہ دیکھ لیں۔',
      AiLanguage.romanUrdu:
          'Photo mein ek full cream doodh ka carton hai. Bhejne se pehle har field check karein.',
    },
  );
}

String _text(Map<AiLanguage, String> values, AiLanguage language) {
  return values[language] ?? values[AiLanguage.english] ?? '';
}

abstract final class SmartScanPolicy {
  static const maxProductsPerImage = 1;

  static void assertSingleProduct(int detectedCount) {
    if (detectedCount != maxProductsPerImage) {
      throw const ScanPolicyException(
        'Smart Scan supports one product per image.',
      );
    }
  }
}
