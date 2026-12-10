import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/features/ai_assistant/domain/ai_language.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/language_settings/domain/app_language.dart';
import 'package:day_one_budget/features/smart_scan/domain/ai_product_result.dart';
import 'package:day_one_budget/features/smart_scan/domain/product_request_rules.dart';

enum ScanCopy { english, urdu, romanUrdu }

class ScanStrings {
  const ScanStrings(this.kind);

  final ScanCopy kind;

  factory ScanStrings.resolve({
    required AppLanguage appLanguage,
    required AiLanguage aiLanguage,
  }) {
    if (appLanguage == AppLanguage.urdu) {
      return const ScanStrings(ScanCopy.urdu);
    }
    if (aiLanguage == AiLanguage.romanUrdu) {
      return const ScanStrings(ScanCopy.romanUrdu);
    }
    if (aiLanguage == AiLanguage.urdu) {
      return const ScanStrings(ScanCopy.urdu);
    }
    return const ScanStrings(ScanCopy.english);
  }

  String pick(String english, String urdu, String roman) {
    return switch (kind) {
      ScanCopy.english => english,
      ScanCopy.urdu => urdu,
      ScanCopy.romanUrdu => roman,
    };
  }

  String get camera => pick('Take a photo', 'تصویر لیں', 'Photo lein');
  String get gallery =>
      pick('Choose from gallery', 'گیلری سے چنیں', 'Gallery se chunein');
  String get oneProductShort => pick('One product', 'ایک چیز', 'Ek cheez');
  String get oneProduct => pick(
        'Smart Scan reads one product in each photo. Review the suggestion before submitting.',
        'اسمارٹ اسکین ہر تصویر میں ایک چیز پڑھتا ہے۔ بھیجنے سے پہلے تجویز دیکھیں۔',
        'Smart Scan har photo mein ek cheez parhta hai. Bhejne se pehle suggestion dekhein.',
      );
  String get previewTitle => pick('Check the photo', 'تصویر دیکھیں', 'Photo dekhein');
  String get retake => pick('Retake', 'دوبارہ لیں', 'Dobara lein');
  String get cancel => pick('Cancel', 'منسوخ', 'Cancel');
  String get confirmPhoto =>
      pick('Use this photo', 'یہ تصویر استعمال کریں', 'Yeh photo use karein');
  String get scanning =>
      pick('Reading one product', 'ایک چیز پڑھی جا رہی ہے', 'Ek cheez parhi ja rahi hai');
  String get scanFailed =>
      pick('The scan needs another try', 'اسکین دوبارہ چاہیے', 'Scan dobara chahiye');
  String get tryAgain => pick('Try again', 'دوبارہ کوشش', 'Dobara koshish');
  String get resultTitle =>
      pick('What Smart Scan saw', 'اسمارٹ اسکین نے کیا دیکھا', 'Smart Scan ne kya dekha');
  String confidenceLine(int percent) =>
      pick('$percent% confidence', '$percent% اعتماد', '$percent% confidence');
  String get brand => pick('Brand', 'برانڈ', 'Brand');
  String get packageSize =>
      pick('Package size', 'پیکج سائز', 'Package size');
  String get suggestedQuantity =>
      pick('Suggested quantity', 'تجویز کردہ مقدار', 'Suggested quantity');
  String get unit => pick('Unit', 'اکائی', 'Unit');
  String get stockEstimate =>
      pick('Stock estimate', 'اسٹاک کا اندازہ', 'Stock ka andaaza');
  String get priority => pick('Priority', 'ترجیح', 'Priority');
  String get category => pick('Category', 'قسم', 'Category');
  String get suggestedPrice =>
      pick('Suggested price', 'تجویز کردہ قیمت', 'Suggested price');
  String get estimatedPrice =>
      pick('Estimated price', 'تخمینی قیمت', 'Estimated price');
  String get priceUncertainNote => pick(
        'Suggested estimate. This is not a confirmed price.',
        'تجویز کردہ اندازہ۔ یہ تصدیق شدہ قیمت نہیں۔',
        'Suggested andaaza. Yeh confirmed price nahi hai.',
      );
  String get stockUncertainNote => pick(
        'Stock guess only. This is not a counted stock level.',
        'صرف اندازہ۔ یہ گنی ہوئی مقدار نہیں۔',
        'Sirf andaaza. Yeh counted stock nahi hai.',
      );
  String get stockDisclaimer => pick(
        'This stays on the request. Household inventory is not changed.',
        'یہ درخواست کے ساتھ رہے گا۔ گھریلو اسٹاک نہیں بدلے گا۔',
        'Yeh request ke sath rahega. Ghar ka stock nahi badlega.',
      );
  String get priceFormNote => pick(
        'The scanned price is an estimate until you confirm it.',
        'اسکین کی قیمت اس وقت تک اندازہ ہے جب تک آپ تصدیق نہ کریں۔',
        'Scan ki price tab tak andaaza hai jab tak aap confirm na karein.',
      );
  String get needsReview =>
      pick('Needs your review', 'آپ کا جائزہ چاہیے', 'Aap ka review chahiye');
  String get continueToRequest =>
      pick('Edit request', 'درخواست میں ترمیم', 'Request edit karein');
  String get formTitle =>
      pick('Request this product', 'یہ چیز مانگیں', 'Yeh cheez mangein');
  String get productName => pick('Product name', 'چیز کا نام', 'Product ka naam');
  String get note => pick('Note', 'نوٹ', 'Note');
  String get neededBy => pick('Needed by', 'کب تک چاہیے', 'Kab tak chahiye');
  String get confirmDate => pick(
        'I confirm the needed-by date',
        'میں ضروری تاریخ کی تصدیق کرتا ہوں',
        'Main needed-by date confirm karta hoon',
      );
  String get confirmQuantity => pick(
        'I confirm the quantity',
        'میں مقدار کی تصدیق کرتا ہوں',
        'Main quantity confirm karta hoon',
      );
  String get confirmPrice => pick(
        'I confirm the estimated price',
        'میں تخمینی قیمت کی تصدیق کرتا ہوں',
        'Main estimated price confirm karta hoon',
      );
  String get submitRequest =>
      pick('Submit for approval', 'منظوری کے لیے بھیجیں', 'Approval ke liye bhejein');
  String get submitConfirmTitle =>
      pick('Submit this request?', 'درخواست بھیجیں؟', 'Request bhejein?');
  String get submitConfirmBody => pick(
        'This does not buy anything. An authorized earner can approve, defer, or reject it.',
        'یہ خریداری نہیں۔ ایک مجاز کمانے والا منظور، مؤخر، یا مسترد کرے گا۔',
        'Yeh khareedari nahi. Sirf authorized earner approve, defer, ya reject karega.',
      );
  String get successTitle =>
      pick('Request submitted', 'درخواست بھیج دی گئی', 'Request bhej di gai');
  String get pendingApproval =>
      pick('Pending approval', 'منظوری باقی ہے', 'Pending approval');
  String get waitingForEarner => pick(
        'An authorized earner needs to approve this before anything is bought.',
        'خریداری سے پہلے ایک مجاز کمانے والے کی منظوری چاہیے۔',
        'Khareedari se pehle authorized earner ki approval chahiye.',
      );
  String get viewRequests =>
      pick('View requests', 'درخواستیں دیکھیں', 'Requests dekhein');
  String get scanAnother =>
      pick('Scan another product', 'دوسری چیز اسکین کریں', 'Doosri cheez scan karein');
  String get backToScan =>
      pick('Back to scan', 'اسکین پر واپس', 'Scan par wapas');
  String get noPhotoTitle =>
      pick('Choose one product photo', 'ایک چیز کی تصویر چنیں', 'Ek cheez ki photo chunein');
  String get noPhotoBody => pick(
        'Camera and gallery each send one product to Smart Scan.',
        'کیمرہ اور گیلری دونوں اسمارٹ اسکین کو ایک چیز بھیجتے ہیں۔',
        'Camera aur gallery dono Smart Scan ko ek cheez bhejte hain.',
      );
  String get noResultTitle =>
      pick('No scan result yet', 'ابھی کوئی نتیجہ نہیں', 'Abhi koi result nahi');
  String get noResultBody => pick(
        'Confirm a photo of one product to see what Smart Scan found.',
        'نتیجہ دیکھنے کے لیے ایک چیز کی تصویر کی تصدیق کریں۔',
        'Result dekhne ke liye ek cheez ki photo confirm karein.',
      );
  String get urgent => pick('Urgent', 'فوری', 'Fori');
  String get normal => pick('Normal', 'عام', 'Normal');
  String get canWait =>
      pick('Can Wait', 'انتظار ہو سکتا ہے', 'Intezar ho sakta hai');
  String get previewLabel =>
      pick('Selected product photo', 'منتخب تصویر', 'Selected product photo');

  String scanPriority(RequestPriority priority) {
    return switch (priority) {
      RequestPriority.urgent || RequestPriority.high => urgent,
      RequestPriority.normal => normal,
      RequestPriority.low => canWait,
    };
  }

  String categoryLabel(ExpenseCategory category) {
    return switch (category) {
      ExpenseCategory.groceries => pick('Groceries', 'راشن', 'Rashan'),
      ExpenseCategory.household => pick('Household', 'گھر', 'Ghar'),
      ExpenseCategory.utilities => pick('Utilities', 'بل', 'Bills'),
      ExpenseCategory.education => pick('Education', 'تعلیم', 'Taleem'),
      ExpenseCategory.health => pick('Health', 'صحت', 'Sehat'),
      ExpenseCategory.transport => pick('Transport', 'سفر', 'Safar'),
      ExpenseCategory.rent => pick('Rent', 'کرایہ', 'Kiraya'),
      ExpenseCategory.shopping => pick('Shopping', 'خریداری', 'Shopping'),
      ExpenseCategory.entertainment => pick('Entertainment', 'تفریح', 'Entertainment'),
      ExpenseCategory.other => pick('Other', 'دیگر', 'Doosra'),
    };
  }

  String fieldLabel(AiField field) {
    return switch (field) {
      AiField.productName => productName,
      AiField.brand => brand,
      AiField.category => category,
      AiField.packageSize => packageSize,
      AiField.quantity => suggestedQuantity,
      AiField.unit => unit,
      AiField.stockEstimate => stockEstimate,
      AiField.priority => priority,
      AiField.estimatedPrice => estimatedPrice,
    };
  }

  String issue(ProductRequestIssue issue) {
    return switch (issue) {
      ProductRequestIssue.missingName =>
        pick('Enter the product name.', 'چیز کا نام لکھیں۔', 'Product ka naam likhein.'),
      ProductRequestIssue.missingQuantity =>
        pick('Enter the quantity.', 'مقدار لکھیں۔', 'Quantity likhein.'),
      ProductRequestIssue.invalidQuantity => pick(
          'Enter a quantity greater than zero.',
          'صفر سے بڑی مقدار لکھیں۔',
          'Zero se bari quantity likhein.',
        ),
      ProductRequestIssue.missingPrice => pick(
          'Enter the estimated price.',
          'تخمینی قیمت لکھیں۔',
          'Estimated price likhein.',
        ),
      ProductRequestIssue.invalidPrice => pick(
          'Enter an estimated price greater than zero.',
          'صفر سے بڑی تخمینی قیمت لکھیں۔',
          'Zero se bari estimated price likhein.',
        ),
      ProductRequestIssue.missingDate =>
        pick('Choose the needed-by date.', 'ضروری تاریخ چنیں۔', 'Needed-by date chunein.'),
      ProductRequestIssue.confirmDate => pick(
          'Confirm the needed-by date.',
          'ضروری تاریخ کی تصدیق کریں۔',
          'Needed-by date confirm karein.',
        ),
      ProductRequestIssue.confirmQuantity => pick(
          'Confirm the quantity.',
          'مقدار کی تصدیق کریں۔',
          'Quantity confirm karein.',
        ),
      ProductRequestIssue.confirmPrice => pick(
          'Confirm the estimated price.',
          'تخمینی قیمت کی تصدیق کریں۔',
          'Estimated price confirm karein.',
        ),
    };
  }
}
