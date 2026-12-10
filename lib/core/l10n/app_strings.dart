import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/language_settings/domain/app_language.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';

class AppStrings {
  const AppStrings(this.language);

  final AppLanguage language;

  bool get _ur => language == AppLanguage.urdu;

  String get appName => 'Day One Budget';
  String get tagline => _ur
      ? 'تنخواہ سے اگلی تنخواہ تک، ایک گھر کا منصوبہ۔'
      : 'One household plan, from salary date to salary date.';
  String get continueAs => _ur ? 'اس شخص کے طور پر جاری رکھیں' : 'Continue as';
  String get sharedHouseholdNote => _ur
      ? 'سب ایک ہی گھریلو ڈیٹا دیکھتے ہیں۔ رسائی جنس سے نہیں، اجازت سے طے ہوتی ہے۔'
      : 'Everyone shares one household. Access follows permissions, never gender.';
  String get loading => _ur ? 'لوڈ ہو رہا ہے' : 'Loading';
  String get retry => _ur ? 'دوبارہ کوشش' : 'Try again';
  String get cancel => _ur ? 'منسوخ' : 'Cancel';
  String get confirm => _ur ? 'تصدیق' : 'Confirm';
  String get save => _ur ? 'محفوظ کریں' : 'Save';
  String get errorTitle => _ur ? 'کچھ درست نہیں ہوا' : 'Something went wrong';
  String get home => _ur ? 'ہوم' : 'Home';
  String get plan => _ur ? 'منصوبہ' : 'Plan';
  String get approvals => _ur ? 'منظوریاں' : 'Approvals';
  String get requests => _ur ? 'درخواستیں' : 'Requests';
  String get scan => _ur ? 'اسکین' : 'Scan';
  String get inventory => _ur ? 'اسٹاک' : 'Inventory';
  String get schedule => _ur ? 'شیڈول' : 'Schedule';
  String get notifications => _ur ? 'اطلاعات' : 'Notifications';
  String get assistant => _ur ? 'مددگار' : 'Assistant';
  String get languageTitle => _ur ? 'زبان' : 'Language';
  String get backupTitle => _ur ? 'بیک اپ اور بحالی' : 'Backup & Restore';
  String get backupIntro => _ur
      ? 'گھریلو ریکارڈ اسی فون پر محفوظ ہوتے ہیں۔ بیک اپ آپ کی منتخب جگہ پر رہتا ہے۔'
      : 'Household records stay on this phone. A backup is saved only where you choose.';
  String get backupSensitive => _ur
      ? 'بیک اپ فائل میں حساس مالی ڈیٹا ہوتا ہے۔ اسے نجی جگہ پر رکھیں اور کسی کے ساتھ شیئر نہ کریں۔'
      : 'Backup files contain sensitive financial data. Keep them private and do not share them.';
  String get backupLastHeading => _ur ? 'آخری بیک اپ' : 'Last backup';
  String get noBackupYet =>
      _ur ? 'ابھی کوئی بیک اپ محفوظ نہیں۔' : 'No backup saved yet.';
  String lastBackup(String when) =>
      _ur ? 'آخری بیک اپ: $when' : 'Last backup: $when';
  String get createBackup => _ur ? 'بیک اپ بنائیں' : 'Create Backup';
  String get restoreBackup => _ur ? 'بیک اپ بحال کریں' : 'Restore Backup';
  String backupCreated(int households, int schema) => _ur
      ? 'بیک اپ بن گیا اور جانچ ہو گئی۔ $households گھرانے، اسکیما $schema۔'
      : 'Backup created and checked. $households households, schema $schema.';
  String backupChecked(int households, int schema) => _ur
      ? 'بیک اپ درست ہے۔ $households گھرانے، اسکیما $schema۔'
      : 'Backup checked. $households households, schema $schema.';
  String get backupFailed =>
      _ur ? 'بیک اپ مکمل نہیں ہو سکا۔' : 'The backup could not be completed.';
  String get restoreWarningTitle =>
      _ur ? 'موجودہ ڈیٹا بدل جائے گا' : 'Replace current household data?';
  String get restoreWarningMessage => _ur
      ? 'بحالی اس فون کا موجودہ گھریلو ڈیٹا منتخب بیک اپ سے بدل دے گی۔ پہلے موجودہ ڈیٹا کی حفاظتی نقل بنے گی۔ یہ عمل خود بخود نہیں ہوتا۔'
      : 'Restore replaces the household data on this phone with the selected backup. A safety copy of the current data is saved first. This does not happen automatically.';
  String get restoreConfirm => _ur ? 'ڈیٹا بحال کریں' : 'Restore data';
  String get restoreSuccess =>
      _ur ? 'گھریلو ڈیٹا بحال ہو گیا۔' : 'Household data was restored.';
  String get restoreFailed => _ur
      ? 'بحالی ناکام رہی۔ پچھلا گھریلو ڈیٹا موجود ہے۔'
      : 'Restore failed. Your previous household is unchanged.';
  String get enableEncryption =>
      _ur ? 'ڈیٹا بیس خفیہ کاری چالو کریں' : 'Enable database encryption';
  String get encryptionOn => _ur
      ? 'گھریلو ڈیٹا بیس اس آلے پر خفیہ ہے۔ نئے بیک اپ کے لیے پاس فریز درکار ہے۔ بھولا ہوا پاس فریز واپس نہیں ہو سکتا۔ اگر آلے کی کلید ضائع ہو جائے تو یہ فائل نہیں کھلے گی۔'
      : 'The household database on this device is encrypted. New backups need a passphrase. A forgotten passphrase cannot be recovered. If the device key is lost, this household file cannot be opened.';
  String get encryptionOff => _ur
      ? 'اس آلے پر گھریلو ڈیٹا بیس خفیہ نہیں ہے۔ خفیہ کاری چالو کرنے کے بعد نئے بیک اپ کے لیے پاس فریز درکار ہوگا۔ بھولا ہوا پاس فریز واپس نہیں ہو سکتا، اور آلے کی کلید ضائع ہونے سے خفیہ فائل نہیں کھلے گی۔'
      : 'The household database on this device is not encrypted. After encryption is turned on, new backups need a passphrase. A forgotten passphrase cannot be recovered, and losing the device key can make the encrypted file impossible to open.';
  String get encryptionUnsupported => _ur
      ? 'یہ کمپیوٹر گھریلو ڈیٹا بیس کو خفیہ نہیں کر سکتا۔ خفیہ کاری Android، iOS، اور macOS پر دستیاب ہے۔'
      : 'This computer cannot encrypt the household database. Encryption is available on Android, iOS, and macOS.';
  String get enableEncryptionTitle =>
      _ur ? 'گھریلو فائل خفیہ کریں؟' : 'Encrypt the household file?';
  String get enableEncryptionMessage => _ur
      ? 'خفیہ کاری کی کلید اسی فون کے محفوظ ذخیرے میں رہتی ہے۔ ایپ ہٹانے یا ڈیٹا صاف کرنے سے یہ فائل بغیر بیک اپ کے نہیں کھلے گی۔ بیک اپ کا پاس فریز بعد میں آپ ہی رکھیں گے۔ بھولا ہوا پاس فریز واپس نہیں ہو سکتا۔'
      : 'The encryption key stays in this phone’s secure storage. Uninstalling the app or clearing its data makes this file unreadable unless you have a backup. Backup passphrases cannot be reset or recovered if you forget them.';
  String get enableEncryptionConfirm => _ur ? 'خفیہ کاری چالو کریں' : 'Enable encryption';
  String get encryptionEnabledNotice => _ur
      ? 'گھریلو فائل اب اس فون پر خفیہ ہے۔'
      : 'The household file is now encrypted on this phone.';
  String get passphraseTitle => _ur ? 'بیک اپ پاس فریز' : 'Backup passphrase';
  String get passphraseCreateMessage => _ur
      ? 'یہ پاس فریز بیک اپ فائل کو بند کرتا ہے۔ ایپ اسے محفوظ نہیں کرتی۔ اگر آپ اسے بھول جائیں تو یہ بیک اپ نہیں کھلے گا۔'
      : 'This passphrase locks the backup file. The app does not store it. If you forget it, this backup cannot be opened.';
  String get passphraseRestoreMessage => _ur
      ? 'جس پاس فریز سے یہ بیک اپ بنا تھا وہ درج کریں۔ غلط پاس فریز گھریلو فائل کو نہیں بدلتا۔'
      : 'Enter the passphrase used to create this backup. A wrong passphrase does not change the household file.';
  String get passphraseLabel => _ur ? 'پاس فریز' : 'Passphrase';
  String get confirmPassphraseLabel =>
      _ur ? 'پاس فریز دوبارہ' : 'Confirm passphrase';
  String get passphraseMismatch =>
      _ur ? 'دونوں پاس فریز ایک جیسے ہونے چاہئیں۔' : 'The two passphrases must match.';
  String get passphraseTooShort => _ur
      ? 'کم از کم 8 حروف کا پاس فریز استعمال کریں۔'
      : 'Use a passphrase of at least 8 characters.';
  String get legacyBackupTitle =>
      _ur ? 'یہ بیک اپ خفیہ نہیں' : 'This backup is not encrypted';
  String get legacyBackupMessage => _ur
      ? 'منتخب فائل ایک پرانا غیر خفیہ بیک اپ ہے۔ کوئی بھی فائل پڑھ سکتا ہے۔ جاری رکھنے سے یہ گھریلو ڈیٹا بدل سکتا ہے۔'
      : 'The selected file is an older unencrypted backup. Anyone with the file can read it. Continuing can replace the household data on this phone.';
  String get legacyBackupConfirm =>
      _ur ? 'غیر خفیہ بیک اپ استعمال کریں' : 'Use unencrypted backup';
  String get licensesTitle =>
      _ur ? 'اوپن سورس لائسنس' : 'Open-source licenses';
  String get licensesIntro => _ur
      ? 'یہ ایپ SQLCipher اور cryptography لائبریریاں استعمال کرتی ہے۔ ان کے نوٹس نیچے ہیں۔'
      : 'This app uses SQLCipher and the cryptography libraries. Their notices are below.';
  String get sqlCipherNoticeTitle => _ur ? 'SQLCipher' : 'SQLCipher';
  String get apacheNoticeTitle =>
      _ur ? 'Apache License 2.0' : 'Apache License 2.0';
  String get permissions => _ur ? 'رسائی' : 'Access';
  String get more => _ur ? 'مزید' : 'More';
  String get signOut => _ur ? 'باہر نکلیں' : 'Sign out';
  String get switchMember => _ur ? 'شخص تبدیل کریں' : 'Switch person';
  String get moreSubtitle => _ur
      ? 'اسکین، اسٹاک، منصوبہ بندی، اور گھریلو ترتیبات۔'
      : 'Scan, inventory, planning, and household settings.';
  String get salaryCycle => _ur ? 'تنخواہ کا دور' : 'Salary cycle';
  String get income => _ur ? 'آمدنی' : 'Income';
  String get committed => _ur ? 'مقررہ خرچ' : 'Committed';
  String get remaining => _ur ? 'باقی' : 'Remaining';
  String get salaryReceived => _ur ? 'موصول تنخواہ' : 'Salary received';
  String get fixedExpenses => _ur ? 'مقررہ اخراجات' : 'Fixed expenses';
  String get approvedRequests =>
      _ur ? 'منظور شدہ درخواستیں' : 'Approved requests';
  String get installments => _ur ? 'آئندہ اقساط' : 'Future installments';
  String get savingsAllocation => _ur ? 'بچت' : 'Savings';
  String get flexibleBalance => _ur ? 'لچکدار بیلنس' : 'Flexible balance';
  String get waitingRequests =>
      _ur ? 'مؤخر اور زیر التوا' : 'Deferred and pending';
  String get readyToAllocate => _ur ? 'تقسیم کے لیے تیار' : 'Ready to allocate';
  String get allocate => _ur ? 'اس دور میں رکھیں' : 'Allocate';
  String get deferRequest => _ur ? 'مؤخر کریں' : 'Defer';
  String get allocatedLabel => _ur ? 'رکھی ہوئی' : 'Allocated';
  String get overdue => _ur ? 'تاخیر' : 'Overdue';
  String get carriedForward => _ur ? 'آگے بڑھائی گئی' : 'Carried forward';
  String get allocationIdeas => _ur ? 'تقسیم کی تجاویز' : 'Allocation ideas';
  String get ideaPlaceholder => _ur
      ? 'صرف تجویز۔ جب تک آپ نہ چنیں، نہ رقم رکتی ہے نہ خریداری ہوتی ہے۔'
      : 'Placeholder only. Nothing is allocated or purchased until you choose.';
  String get urgentFirst => _ur ? 'پہلے فوری' : 'Urgent first';
  String get protectSavings => _ur ? 'بچت محفوظ' : 'Protect savings';
  String get holdForNext => _ur ? 'اگلے دور کے لیے' : 'Hold for the next cycle';
  String get pastCycleLocked => _ur
      ? 'یہ تنخواہ کا دور ویسا ہی رکھا گیا ہے۔'
      : 'This salary cycle is kept as it was.';
  String get onlyApproved => _ur
      ? 'صرف منظور شدہ درخواست اس دور میں رکھی جا سکتی ہے۔'
      : 'Only an approved request can be allocated to this cycle.';
  String get alreadyAllocated => _ur
      ? 'یہ درخواست پہلے ہی رکھی جا چکی ہے۔ رقم خود بخود نہیں بدلی۔'
      : 'This request is already allocated. The amount was not changed.';
  String get cyclePreview => _ur
      ? 'یہ دور ابھی شروع نہیں ہوا۔ رقم صرف پیش نظارہ ہے۔'
      : 'This cycle has not started. These amounts are a preview.';
  String ideaUrgentBody(String amount, int count) => _ur
      ? '$count فوری درخواستوں کے لیے $amount تجویز۔'
      : 'Would reserve $amount for $count urgent requests.';
  String ideaSavingsBody(String amount) => _ur
      ? 'بچت $amount رکھیں، پھر صرف فوری درخواستیں جو سما جائیں۔'
      : 'Set savings aside at $amount, then place only urgent requests that still fit.';
  String ideaHoldBody(int count) => _ur
      ? '$count منظور شدہ درخواستیں اگلے دور تک رکھی رہیں۔'
      : 'Leave $count approved requests for the next salary cycle.';
  String waitingCount(int count) =>
      _ur ? '$count زیر انتظار' : '$count waiting';
  String get overBudget =>
      _ur ? 'اس دور کا بجٹ عبور ہو گیا ہے' : 'This cycle is over budget';
  String daysLeft(int days) => _ur ? '$days دن باقی' : '$days days left';
  String cycleRange(String start, String end) =>
      _ur ? '$start سے $end' : '$start to $end';
  String greeting(int hour) {
    if (_ur) {
      if (hour < 12) return 'صبح بخیر';
      if (hour < 17) return 'دوپہر بخیر';
      return 'شام بخیر';
    }
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String roleLabel(AppRole role) => switch (role) {
        AppRole.earner => _ur ? 'کمانے والا' : 'Earner',
        AppRole.householdMember => _ur ? 'گھر کا رکن' : 'Household member',
      };

  String accessSummary(FamilyPermissions permissions) {
    final parts = <String>[];
    if (permissions.canApproveRequests) parts.add(approvals);
    if (permissions.canViewSalaryPlan) parts.add(plan);
    if (permissions.canSubmitRequests) parts.add(requests);
    if (permissions.canUseSmartScan) parts.add(scan);
    if (parts.isEmpty) return _ur ? 'محدود رسائی' : 'Limited access';
    return parts.join(' · ');
  }

  String get pendingApprovals => _ur ? 'زیر التوا فیصلے' : 'Open decisions';
  String get recentRequests => _ur ? 'حالیہ درخواستیں' : 'Recent requests';
  String get upcomingPlans => _ur ? 'آنے والی منصوبہ بندی' : 'Upcoming plans';
  String get memberHomeNote => _ur
      ? 'درخواستیں منظوری کے لیے جاتی ہیں۔ کوئی خریداری خود بخود نہیں ہوتی۔'
      : 'Requests wait for an authorized earner. Nothing is purchased automatically.';
  String get viewAll => _ur ? 'سب دیکھیں' : 'View all';
  String get noAutomaticPayments => _ur
      ? 'یہ ریکارڈ ہے، ادائیگی نہیں۔ کوئی رقم خود بخود نہیں نکلتی۔'
      : 'This is a household record, not a payment. Nothing is sent automatically.';
  String get addExpense => _ur ? 'صرف اس دور کا خرچ' : 'Add this cycle only';
  String get thisCycleOnly => _ur ? 'صرف یہ دور' : 'This cycle only';
  String get recurring => _ur ? 'بار بار' : 'Recurring';
  String get updateFutureAmount =>
      _ur ? 'آئندہ رقم بھی بدلیں' : 'Update Future Amount';
  String get updateFutureHelp => _ur
      ? 'بند رہنے پر صرف یہ تنخواہ کا دور بدلتا ہے۔ آئندہ دور پرانی مقررہ رقم استعمال کریں گے۔'
      : 'Leave this off to change only this salary cycle. Future cycles keep the current default.';
  String get updateFutureLocked => _ur
      ? 'آئندہ مقررہ رقم بدلنے کی اجازت آپ کے پاس نہیں۔'
      : 'You can edit this cycle, but not the recurring default.';
  String get expenseName => _ur ? 'خرچ کا نام' : 'Expense name';
  String get amount => _ur ? 'رقم' : 'Amount';
  String get editExpense => _ur ? 'خرچ میں ترمیم' : 'Edit expense';
  String get futureConfirmTitle =>
      _ur ? 'آئندہ رقم بدلیں؟' : 'Update the future default?';
  String get futureConfirmBody => _ur
      ? 'یہ اس دور کی رقم اور آئندہ نئے دوروں کی مقررہ رقم بدلے گا۔ پرانے دور نہیں بدلیں گے۔'
      : 'This changes the current cycle and the default used when a new cycle is created. Older cycles stay as they are.';
  String categoryLabel(ExpenseCategory category) => _ur
      ? switch (category) {
          ExpenseCategory.groceries => 'راشن',
          ExpenseCategory.household => 'گھر',
          ExpenseCategory.utilities => 'بل',
          ExpenseCategory.education => 'تعلیم',
          ExpenseCategory.health => 'صحت',
          ExpenseCategory.transport => 'سفر',
          ExpenseCategory.rent => 'کرایہ',
          ExpenseCategory.shopping => 'خریداری',
          ExpenseCategory.entertainment => 'تفریح',
          ExpenseCategory.other => 'دیگر',
        }
      : category.englishLabel;
  String categoryShort(ExpenseCategory category) =>
      _ur ? categoryLabel(category) : category.englishShort;
  String get newRequest => _ur ? 'نئی درخواست' : 'New request';
  String get submitRequest =>
      _ur ? 'منظوری کے لیے بھیجیں' : 'Submit for approval';
  String get submitConfirmTitle =>
      _ur ? 'درخواست بھیجیں؟' : 'Submit this request?';
  String get submitConfirmBody => _ur
      ? 'یہ خریداری نہیں۔ ایک مجاز کمانے والا منظور، مؤخر، یا مسترد کرے گا۔'
      : 'This does not buy anything. An authorized earner can approve, defer, or reject it.';
  String get productName => _ur ? 'چیز کا نام' : 'Product name';
  String get estimatedPrice => _ur ? 'تخمینی قیمت' : 'Estimated price';
  String get neededBy => _ur ? 'کب تک چاہیے' : 'Needed by';
  String get noteLabel => _ur ? 'نوٹ' : 'Note';
  String get emptyRequests =>
      _ur ? 'ابھی کوئی درخواست نہیں' : 'No requests yet';
  String get emptyRequestsBody => _ur
      ? 'گھر کا کوئی رکن خریداری کی درخواست بھیج سکتا ہے۔'
      : 'A household member can ask for something the family needs.';
  String get requestSaved =>
      _ur ? 'درخواست قطار میں ہے' : 'Request added to the queue';
  String priorityLabel(RequestPriority priority) => switch (priority) {
        RequestPriority.low => _ur ? 'کم' : 'Low',
        RequestPriority.normal => _ur ? 'عام' : 'Normal',
        RequestPriority.high => _ur ? 'زیادہ' : 'High',
        RequestPriority.urgent => _ur ? 'فوری' : 'Urgent',
      };
  String statusLabel(RequestStatus status) => switch (status) {
        RequestStatus.pending => _ur ? 'زیر التوا' : 'Pending',
        RequestStatus.approved => _ur ? 'منظور' : 'Approved',
        RequestStatus.deferred => _ur ? 'مؤخر' : 'Deferred',
        RequestStatus.rejected => _ur ? 'مسترد' : 'Rejected',
      };
  String get approve => _ur ? 'منظور' : 'Approve';
  String get defer => _ur ? 'مؤخر' : 'Defer';
  String get reject => _ur ? 'مسترد' : 'Reject';
  String get decisionApproveTitle =>
      _ur ? 'درخواست منظور کریں؟' : 'Approve this request?';
  String get decisionApproveBody => _ur
      ? 'منظوری ایک گھریلو فیصلہ محفوظ کرتی ہے۔ کوئی ادائیگی نہیں ہوتی۔'
      : 'Approval records a household decision. No payment is sent.';
  String get decisionDeferTitle =>
      _ur ? 'درخواست مؤخر کریں؟' : 'Defer this request?';
  String get decisionDeferBody => _ur
      ? 'یہ قطار میں رہے گی۔ رقم نہیں ہلے گی۔'
      : 'It stays in the queue. No money moves.';
  String get decisionRejectTitle =>
      _ur ? 'درخواست مسترد کریں؟' : 'Reject this request?';
  String get decisionRejectBody => _ur
      ? 'مسترد درخواست بند ہو جاتی ہے۔ کوئی خریداری نہیں ہوتی۔'
      : 'A rejected request is closed. Nothing is purchased.';
  String get emptyApprovals =>
      _ur ? 'فیصلے کے لیے کچھ نہیں' : 'Nothing to decide';
  String get emptyApprovalsBody => _ur
      ? 'نئی درخواستیں یہاں آئیں گی۔'
      : 'New household requests will show up here.';
  String get filterAll => _ur ? 'سب' : 'All';
  String pendingCount(int count) =>
      _ur ? '$count منظوری باقی' : '$count pending approval';
  String get searchRequests => _ur ? 'درخواست تلاش کریں' : 'Search requests';
  String get noMatchingRequests =>
      _ur ? 'کوئی درخواست نہیں ملی' : 'No matching requests';
  String get noMatchingRequestsBody =>
      _ur ? 'تلاش یا فلٹر بدل کر دیکھیں۔' : 'Try a different search or filter.';
  String get myRequests => _ur ? 'میری درخواستیں' : 'My requests';
  String get inboxTitle => _ur ? 'گھریلو درخواستیں' : 'Household requests';
  String get approvalHistory => _ur ? 'فیصلوں کی تاریخ' : 'Approval history';
  String get historyEmpty => _ur ? 'ابھی کوئی فیصلہ نہیں' : 'No decisions yet';
  String get historyEmptyBody => _ur
      ? 'منظور، مؤخر، اور مسترد فیصلے یہاں رہیں گے۔'
      : 'Approvals, deferrals, and rejections stay here.';
  String get aiExplanation => _ur ? 'اے آئی وضاحت' : 'AI explanation';
  String get noAiExplanation => _ur
      ? 'یہ درخواست ہاتھ سے لکھی گئی۔ اسمارٹ اسکین نے وضاحت نہیں لکھی۔'
      : 'This request was written by hand. Smart Scan did not add an explanation.';
  String get requestedQuantity => _ur ? 'مقدار' : 'Requested quantity';
  String get requestCreator => _ur ? 'درخواست کرنے والا' : 'Requested by';
  String get statusTimeline => _ur ? 'حالت' : 'Status';
  String get submittedStep => _ur ? 'بھیج دی گئی' : 'Submitted';
  String get targetCycle => _ur ? 'تنخواہ کا دور' : 'Salary cycle';
  String get deferReason => _ur ? 'مؤخر کرنے کی وجہ' : 'Defer reason';
  String get rejectionReason => _ur ? 'مسترد کرنے کی وجہ' : 'Rejection reason';
  String get reasonRequired => _ur
      ? 'فیصلے سے پہلے وجہ لکھیں۔'
      : 'Enter a reason before rejecting this request.';
  String get deferReasonRequired => _ur
      ? 'مؤخر کرنے سے پہلے وجہ لکھیں۔'
      : 'Enter a reason before deferring this request.';
  String get cycleRequired => _ur
      ? 'وہ تنخواہ کا دور چنیں جس میں یہ درخواست جائے گی۔'
      : 'Choose the salary cycle that should carry this request.';
  String get confirmDefer => _ur ? 'اس دور کے لیے مؤخر' : 'Defer to this cycle';
  String get confirmReject => _ur ? 'درخواست مسترد کریں' : 'Reject request';
  String get allocationNote => _ur
      ? 'یہ اس تنخواہ کے دور میں رکھنے کے لیے تیار ہے۔ تنخواہ خود بخود نہیں کٹی۔'
      : 'Available for this salary cycle. Salary is not deducted.';
  String get carryForwardNote => _ur
      ? 'یہ اگلے چنے ہوئے دور کی قطار میں ہے۔'
      : 'Saved in the carry-forward queue for the chosen salary cycle.';
  String get rejectedKept => _ur
      ? 'درخواست محفوظ ہے۔ یہ خود بخود اگلے دور میں نہیں جائے گی۔'
      : 'The request stays in history. It is not carried forward.';
  String get viewHistory => _ur ? 'تاریخ دیکھیں' : 'View history';
  String get oneProductNotice => _ur
      ? 'اسمارٹ اسکین ایک تصویر میں ایک چیز پڑھتا ہے۔ بھیجنے سے پہلے تجویز دیکھیں۔'
      : 'Smart Scan reads one product per photo. Review the suggestion before submitting.';
  String get scanSample => _ur ? 'نمونہ تصویر اسکین کریں' : 'Scan sample photo';
  String get reviewSuggestion => _ur ? 'تجویز کا جائزہ' : 'Review suggestion';
  String confidence(int percent) =>
      _ur ? '$percent% مماثلت' : '$percent% match';
  String get scanEmpty =>
      _ur ? 'پہلے ایک چیز اسکین کریں' : 'Scan one product first';
  String get scanEmptyBody => _ur
      ? 'جائزہ اسی وقت کھلتا ہے جب ایک چیز پہچان لی جائے۔'
      : 'The review opens after one product is identified.';
  String get comingFromScan =>
      _ur ? 'اسمارٹ اسکین کی تجویز' : 'Suggested by Smart Scan';
  String get lowStock => _ur ? 'کم مقدار' : 'Low stock';
  String get emptyInventory => _ur ? 'اسٹاک خالی ہے' : 'Inventory is empty';
  String get emptyInventoryBody =>
      _ur ? 'گھر کی چیزیں یہاں دکھائیں۔' : 'Household items will appear here.';
  String get addItem => _ur ? 'چیز شامل کریں' : 'Add item';
  String get quantity => _ur ? 'مقدار' : 'Quantity';
  String get unit => _ur ? 'اکائی' : 'Unit';
  String get itemName => _ur ? 'چیز' : 'Item';
  String get emptySchedule =>
      _ur ? 'کوئی منصوبہ بند خریداری نہیں' : 'No planned purchases';
  String get emptyScheduleBody => _ur
      ? 'تاریخ اسی تنخواہ کے دور کے اندر رکھیں۔'
      : 'Dates stay inside the current salary cycle.';
  String get addPlan => _ur ? 'منصوبہ شامل کریں' : 'Add a plan';
  String get scheduleNotice => _ur
      ? 'شیڈول آرڈر یا ادائیگی نہیں کرتا۔'
      : 'Scheduling does not order or pay for anything.';
  String get plannedDate => _ur ? 'منصوبہ بند تاریخ' : 'Planned date';
  String get removePlan => _ur ? 'ہٹائیں' : 'Remove';
  String get outsideCycle => _ur
      ? 'تاریخ موجودہ تنخواہ کے دور کے اندر ہونی چاہیے۔'
      : 'Choose a date inside the current salary cycle.';
  String get emptyNotifications => _ur ? 'کوئی اطلاع نہیں' : 'No notifications';
  String get emptyNotificationsBody => _ur
      ? 'درخواستیں اور فیصلے یہاں نظر آئیں گے۔'
      : 'Requests and decisions will appear here.';
  String get markAllRead => _ur ? 'سب پڑھی ہوئی' : 'Mark all read';
  String get notificationPreferences => _ur ? 'یاددہانیاں' : 'Reminders';
  String get dueSoonReminders => _ur ? 'جلد واجب' : 'Due soon';
  String get overdueReminders => _ur ? 'تاریخ گزر چکی' : 'Overdue';
  String get requestUpdateReminders =>
      _ur ? 'درخواست کی معلومات' : 'Request updates';
  String get deviceNotificationsOff => _ur
      ? 'فون کی اطلاعات بند ہیں۔ یاددہانیاں اس فہرست میں رہیں گی۔'
      : 'Device notifications are off. Reminders still appear in this list.';
  String notificationText(AppNotification notification) {
    final subject = notification.subject;
    final actor = notification.actorName;
    final base = switch (notification.kind) {
      NotificationKind.requestSubmitted => _ur
          ? '$actor نے $subject کی درخواست بھیجی۔'
          : '$actor submitted a request for $subject.',
      NotificationKind.requestApproved => _ur
          ? '$actor نے $subject منظور کر لی۔ کوئی ادائیگی نہیں ہوئی۔'
          : '$actor approved $subject. No payment was sent.',
      NotificationKind.requestDeferred =>
        _ur ? '$actor نے $subject مؤخر کر دی۔' : '$actor deferred $subject.',
      NotificationKind.requestRejected =>
        _ur ? '$actor نے $subject مسترد کر دی۔' : '$actor rejected $subject.',
      NotificationKind.recurringDueSoon =>
        _ur ? '$subject جلد واجب ہے۔' : '$subject is due soon.',
      NotificationKind.recurringOverdue =>
        _ur ? '$subject کی تاریخ گزر چکی ہے۔' : '$subject is overdue.',
    };
    final detail = notification.detail.trim();
    if (detail.isEmpty) return base;
    return '$base $detail';
  }

  String get permissionsHelp => _ur
      ? 'ہر شخص کی رسائی الگ ہے۔ یہ جنس سے اخذ نہیں ہوتی۔ منظوری صرف مجاز کمانے والے کے پاس ہو سکتی ہے۔'
      : 'Each person has their own access. It is never inferred from gender. Only an authorized earner can approve requests.';
  String get approvalEarnerOnly => _ur
      ? 'منظوری گھریلو رکن کے لیے دستیاب نہیں۔'
      : 'Approval is available only to an earner.';
  String get viewSalary => _ur ? 'تنخواہ کا منصوبہ دیکھیں' : 'View salary plan';
  String get editSalary => _ur ? 'اس دور میں ترمیم' : 'Edit this cycle';
  String get manageRecurring =>
      _ur ? 'آئندہ مقررہ رقم' : 'Update future defaults';
  String get approveRequests => _ur ? 'درخواستوں کا فیصلہ' : 'Decide requests';
  String get viewRequests => _ur ? 'درخواستیں دیکھیں' : 'View requests';
  String get submitRequests => _ur ? 'درخواست بھیجیں' : 'Submit requests';
  String get useScan => _ur ? 'اسمارٹ اسکین' : 'Use Smart Scan';
  String get viewInventory => _ur ? 'اسٹاک دیکھیں' : 'View inventory';
  String get manageInventory => _ur ? 'اسٹاک میں ترمیم' : 'Edit inventory';
  String get schedulePurchases =>
      _ur ? 'خریداری شیڈول کریں' : 'Schedule purchases';
  String get managePermissions => _ur ? 'رسائی بدلیں' : 'Manage access';
  String get manageExpenses => _ur ? 'خرچ درج کریں' : 'Record expenses';
  String get assistantHint => _ur
      ? 'تنخواہ، درخواست، یا اسکین کے بارے میں پوچھیں'
      : 'Ask about the cycle, a request, or Smart Scan';
  String get assistantEmpty => _ur
      ? 'میں منصوبہ سمجھا سکتا ہوں۔ میں ادائیگی یا ٹیکس نہیں سنبھالتا۔'
      : 'I can explain the plan. I cannot pay, order, or handle tax.';
  String get ask => _ur ? 'بھیجیں' : 'Send';
  String get suggestionLeft =>
      _ur ? 'اس دور میں کتنا باقی ہے؟' : 'How much is left this cycle?';
  String get suggestionDefer =>
      _ur ? 'مؤخر کرنے کا کیا مطلب ہے؟' : 'What does defer mean?';
  String get suggestionScan =>
      _ur ? 'اسمارٹ اسکین کیسے کام کرتا ہے؟' : 'How does Smart Scan work?';
  String get appLanguage => _ur ? 'ایپ کی زبان' : 'App language';
  String get aiLanguage => _ur ? 'اے آئی کی زبان' : 'AI language';
  String get english => 'English';
  String get urdu => 'اردو';
  String get romanUrdu => 'Roman Urdu';
  String get romanUrduHelp => _ur
      ? 'رومان اردو صرف اے آئی کے جوابوں کے لیے ہے۔ ایپ کی سمت نہیں بدلتی۔'
      : 'Roman Urdu is for AI replies. It does not change the app layout.';
  String get requiredField =>
      _ur ? 'یہ خانہ درکار ہے' : 'This field is required';
  String get category => _ur ? 'قسم' : 'Category';
  String get priority => _ur ? 'ترجیح' : 'Priority';
  String get backToScan => _ur ? 'اسکین پر واپس' : 'Back to scan';
  String get householdLabel => _ur ? 'گھر' : 'Household';
  String get signIn => _ur ? 'سائن ان' : 'Sign in';
  String get signUp => _ur ? 'اکاؤنٹ بنائیں' : 'Create account';
  String get welcomeTitle =>
      _ur ? 'گھر کا بجٹ، ایک جگہ' : 'One household budget';
  String get welcomeBody => _ur
      ? 'تنخواہ سے تنخواہ تک منصوبہ بنائیں۔ ادائیگی خود بخود نہیں ہوتی۔'
      : 'Plan from salary date to salary date. Nothing is paid automatically.';
  String get fullName => _ur ? 'پورا نام' : 'Full name';
  String get email => _ur ? 'ای میل' : 'Email';
  String get password => _ur ? 'پاس ورڈ' : 'Password';
  String get confirmPassword => _ur ? 'پاس ورڈ دوبارہ' : 'Confirm password';
  String get forgotPassword => _ur ? 'پاس ورڈ بھول گئے؟' : 'Forgot password?';
  String get rememberEmail => _ur ? 'ای میل یاد رکھیں' : 'Remember email';
  String get acceptTerms => _ur
      ? 'میں شرائط اور رازداری کی پالیسی مانتا ہوں۔'
      : 'I accept the terms and privacy policy.';
  String get passwordRule => _ur
      ? 'کم از کم 8 حروف، ایک حرف اور ایک نمبر۔'
      : 'Use at least 8 characters with a letter and a number.';
  String get passwordMismatch =>
      _ur ? 'پاس ورڈ مماثل نہیں۔' : 'Passwords do not match.';
  String get invalidEmail =>
      _ur ? 'درست ای میل لکھیں۔' : 'Enter a valid email.';
  String get termsRequired => _ur
      ? 'جاری رکھنے کے لیے شرائط قبول کریں۔'
      : 'Accept the terms to continue.';
  String get haveAccount =>
      _ur ? 'پہلے سے اکاؤنٹ ہے؟' : 'Already have an account?';
  String get needAccount => _ur ? 'نیا گھر جوڑنا ہے؟' : 'New to the household?';
  String get verifyEmail => _ur ? 'ای میل کی تصدیق' : 'Verify email';
  String get verifyEmailBody =>
      _ur ? 'چھ ہندسوں کا کوڈ لکھیں۔' : 'Enter the 6-digit code.';
  String get verificationCode => _ur ? 'تصدیقی کوڈ' : 'Verification code';
  String get resetPassword =>
      _ur ? 'پاس ورڈ دوبارہ سیٹ کریں' : 'Reset password';
  String get resetSent => _ur
      ? 'اگر اکاؤنٹ موجود ہو تو کوڈ تیار ہو گیا۔'
      : 'If an account exists, a reset code is ready.';
  String get newPassword => _ur ? 'نیا پاس ورڈ' : 'New password';
  String get familySetup => _ur ? 'خاندان سیٹ کریں' : 'Set up your family';
  String get createFamily => _ur ? 'نیا گھر بنائیں' : 'Create a family';
  String get joinFamily => _ur ? 'گھر میں شامل ہوں' : 'Join a family';
  String get familyName => _ur ? 'گھر کا نام' : 'Family name';
  String get inviteCode => _ur ? 'دعوت کا کوڈ' : 'Invitation code';
  String get inviteEmail => _ur ? 'رکن کی ای میل' : 'Member email';
  String get sendInvite => _ur ? 'دعوت بھیجیں' : 'Send invite';
  String get inviteSent => _ur ? 'دعوت محفوظ ہو گئی۔' : 'Invitation saved.';
  String get yourPin => _ur ? 'آپ کا PIN' : 'Your PIN';
  String get memberPin => _ur ? 'رکن کا PIN' : 'Member PIN';
  String get pinHelp => _ur
      ? 'چار ہندسے درج کریں۔ یہ پاس ورڈ نہیں ہے۔'
      : 'Enter 4 digits. This does not replace your password.';
  String get pinMismatch => _ur ? 'PIN درست نہیں۔' : 'That PIN does not match.';
  String get continueLabel => _ur ? 'جاری رکھیں' : 'Continue';
  String get demoAccess => _ur
      ? 'ڈیمو: amina@northhouse.app · Family#2026'
      : 'Demo: amina@northhouse.app · Family#2026';
  String demoPin(String pin) => _ur ? 'ڈیمو PIN: $pin' : 'Demo PIN: $pin';
  String demoCode(String code) => _ur ? 'ڈیمو کوڈ: $code' : 'Demo code: $code';
  String get signOutAccount => _ur ? 'اکاؤنٹ سے باہر' : 'Sign out of account';
  String get pressBackAgain =>
      _ur ? 'باہر نکلنے کے لیے دوبارہ بیک دبائیں' : 'Press back again to exit';
  String get expectedSalary => _ur ? 'متوقع تنخواہ' : 'Expected salary';
  String get confirmedIncome => _ur ? 'تصدیق شدہ آمدنی' : 'Confirmed income';
  String get salaryPending => _ur ? 'باقی تنخواہ' : 'Salary pending';
  String get totalReceived => _ur ? 'کل موصول' : 'Total received';
  String get remainingExpected => _ur ? 'باقی متوقع' : 'Remaining expected';
  String get salaryNotReceived =>
      _ur ? 'تنخواہ موصول نہیں' : 'Salary not received';
  String get notReceivedValue => _ur ? 'موصول نہیں' : 'Not received';
  String get partiallyReceived =>
      _ur ? 'جزوی طور پر موصول' : 'Partially received';
  String get aboveExpected => _ur ? 'متوقع سے زیادہ' : 'Above expected';
  String get confirmSalaryReceived =>
      _ur ? 'تنخواہ موصول کی تصدیق' : 'Confirm salary received';
  String get addAnotherPayment =>
      _ur ? 'ایک اور ادائیگی' : 'Add another payment';
  String get viewPaymentHistory =>
      _ur ? 'ادائیگی کی تاریخ' : 'View payment history';
  String get paymentHistory => _ur ? 'تنخواہ کی ادائیگیاں' : 'Salary payments';
  String get confirmSalary => _ur ? 'تنخواہ کی تصدیق' : 'Confirm salary';
  String get actualAmountReceived =>
      _ur ? 'اصل موصول رقم' : 'Actual amount received';
  String get receivedDate => _ur ? 'موصول ہونے کی تاریخ' : 'Received date';
  String get paymentMethod => _ur ? 'ادائیگی کا طریقہ' : 'Payment method';
  String get notes => _ur ? 'نوٹ' : 'Notes';
  String get amountRequired =>
      _ur ? 'صفر سے زیادہ رقم لکھیں۔' : 'Enter an amount greater than zero.';
  String get amountInvalid => _ur ? 'درست عدد لکھیں۔' : 'Enter a valid number.';
  String get dateOutsideCycle => _ur
      ? 'تاریخ اسی تنخواہ کے دور میں ہونی چاہیے۔'
      : 'Choose a date inside this salary cycle.';
  String get salarySaved =>
      _ur ? 'تنخواہ محفوظ ہو گئی۔' : 'Salary payment saved.';
  String get noSalaryPayments => _ur
      ? 'اس دور میں کوئی تنخواہ درج نہیں۔'
      : 'No salary payments recorded for this cycle.';
  String get allocatedAmount => _ur ? 'رکھی ہوئی رقم' : 'Allocated amount';
  String get actualSpent => _ur ? 'اصل خرچ' : 'Actual spent';
  String get allocatedReserved => _ur
      ? 'منظور شدہ درخواستوں کے لیے رکھی گئی۔ یہ خرچ نہیں۔'
      : 'Reserved for approved requests. This is not money already spent.';
  String get actualSpentCaption => _ur
      ? 'خرچ الگ دکھایا جاتا ہے۔ رکھی ہوئی رقم دوبارہ نہیں کٹی۔'
      : 'Spending stays separate. Reserved amounts are not deducted twice.';
  String get addActualExpense => _ur ? 'خرچ شامل کریں' : 'Add expense';
  String get expenseHistory => _ur ? 'خرچ کی تاریخ' : 'Expense history';
  String get expenseTitle => _ur ? 'خرچ کا عنوان' : 'Expense title';
  String get expenseTitleRequired =>
      _ur ? 'خرچ کا عنوان لکھیں۔' : 'Enter an expense title.';
  String get expenseDescription => _ur ? 'تفصیل' : 'Description';
  String get expenseDate => _ur ? 'خرچ کی تاریخ' : 'Expense date';
  String get saveExpense => _ur ? 'خرچ محفوظ کریں' : 'Save expense';
  String get expenseSaved => _ur ? 'خرچ محفوظ ہو گیا۔' : 'Expense saved.';
  String get expenseUpdated => _ur ? 'خرچ بدل گیا۔' : 'Expense updated.';
  String get deleteExpense => _ur ? 'خرچ حذف کریں' : 'Delete expense';
  String get deleteExpenseConfirm => _ur
      ? 'یہ خرچ اس تنخواہ کے دور سے ہٹ جائے گا۔'
      : 'This expense will be removed from its salary cycle.';
  String get noExpenses => _ur
      ? 'اس دور میں کوئی اصل خرچ درج نہیں۔'
      : 'No actual expenses recorded for this cycle.';
  String get expenseCount => _ur ? 'خرچوں کی تعداد' : 'Expenses';
  String get categorySpending =>
      _ur ? 'قسم کے لحاظ سے خرچ' : 'Spending by category';
  String get allCategories => _ur ? 'تمام اقسام' : 'All categories';
  String get cardPayment => _ur ? 'کارڈ' : 'Card';
  String get currencyMismatch => _ur
      ? 'رقم اسی گھر کی کرنسی میں ہونی چاہیے۔'
      : 'Use this household\'s currency.';
  String expenseCountLabel(int count) => _ur ? '$count خرچ' : '$count expenses';
  String get linkedRecurringExpense =>
      _ur ? 'ماہانہ خرچ سے جڑا' : 'Linked to a recurring expense';
  String get linkAllocation =>
      _ur ? 'منظور شدہ رقم سے جوڑیں' : 'Link to allocation';
  String get linkInstallment =>
      _ur ? 'طے شدہ قسط سے جوڑیں' : 'Link to scheduled installment';
  String get noLink => _ur ? 'کوئی ربط نہیں' : 'No link';
  String reservedAmount(String amount) =>
      _ur ? 'رکھی ہوئی رقم $amount' : 'Reserved $amount';
  String remainingAmount(String amount) =>
      _ur ? 'باقی $amount' : 'Remaining $amount';
  String releasedAmount(String amount) =>
      _ur ? 'واپس $amount' : 'Released $amount';
  String excessAmount(String amount) =>
      _ur ? 'اضافی $amount' : 'Excess $amount';
  String get oneLinkOnly => _ur
      ? 'خرچ کو صرف ایک چیز سے جوڑیں۔'
      : 'Link this expense to only one commitment.';
  String get duplicateLink => _ur
      ? 'یہ چیز پہلے ہی ایک خرچ سے جڑی ہے۔'
      : 'That commitment is already linked to an expense.';
  String get expectedNotSpendable => _ur
      ? 'متوقع تنخواہ خرچ کے قابل نہیں جب تک تصدیق نہ ہو۔'
      : 'Expected salary is not spendable until it is confirmed.';
  String get bankTransfer => _ur ? 'بینک ٹرانسفر' : 'Bank transfer';
  String get cashPayment => _ur ? 'نقد' : 'Cash';
  String get otherMethod => _ur ? 'دیگر' : 'Other';
  String get notSpecified => _ur ? 'طے نہیں' : 'Not specified';
  String get currencyPkr => 'PKR';
  String receivedOn(String date) => _ur ? 'موصول: $date' : 'Received $date';
  String get letsSetUpHousehold =>
      _ur ? 'آئیے گھر سیٹ کریں' : "Let's Set Up Your Household";
  String get householdSetupSubtitle => _ur
      ? 'خاندانی جگہ بنائیں تاکہ آمدنی، اخراجات اور اہداف اکٹھے سنبھلیں۔'
      : 'Create your family space to manage income, expenses and financial goals together.';
  String get country => _ur ? 'ملک' : 'Country';
  String get pakistan => 'Pakistan';
  String get householdCurrency => _ur ? 'گھر کی کرنسی' : 'Household currency';
  String get createHousehold => _ur ? 'گھر بنائیں' : 'Create household';
  String get salarySetupTitle =>
      _ur ? 'گھریلو آمدنی سیٹ کریں' : 'Set Up Your Household Income';
  String get salarySetupSubtitle => _ur
      ? 'متوقع تنخواہ بتائیں تاکہ بجٹ بن سکے۔ یہ وصولی کی تصدیق نہیں۔'
      : 'Tell us your expected salary so we can plan your household budget.';
  String get earnerName => _ur ? 'کمانے والے کا نام' : 'Earner name';
  String get expectedMonthlySalary =>
      _ur ? 'متوقع ماہانہ تنخواہ' : 'Expected monthly salary';
  String get salaryDayLabel => _ur ? 'تنخواہ کا دن' : 'Salary day';
  String get salaryDayHelp => _ur
      ? 'دور منتخب دن سے شروع ہوتا ہے اور اگلے مہینے اسی دن ختم ہوتا ہے۔ چھوٹے مہینے آخری دن استعمال کرتے ہیں۔'
      : 'The salary cycle starts on this day and runs until the same day next month. Shorter months use the last day.';
  String get saveSalarySetup => _ur ? 'تنخواہ محفوظ کریں' : 'Save salary setup';
  String get skipForNow => _ur ? 'ابھی چھوڑیں' : 'Skip for now';
  String get salaryNotConfigured => _ur
      ? 'گھریلو آمدنی ابھی سیٹ نہیں ہوئی۔'
      : "Your household income isn't set up yet.";
  String get setUpSalary => _ur ? 'تنخواہ سیٹ کریں' : 'Set up salary';
  String get salarySettings => _ur ? 'تنخواہ کی ترتیبات' : 'Salary settings';
  String get inviteFamilyTitle =>
      _ur ? 'گھر والوں کو بلائیں' : 'Invite family members';
  String get inviteFamilySubtitle => _ur
      ? 'بعد میں بھی دعوت بھیج سکتے ہیں۔'
      : 'You can invite people now, or continue and do it later.';
  String onboardingStep(int step, int total) =>
      _ur ? 'مرحلہ $step از $total' : 'Step $step of $total';
  String get salaryDayRequired =>
      _ur ? '1 سے 31 کے درمیان دن چنیں۔' : 'Choose a salary day from 1 to 31.';
  String get confirmSalaryChangeTitle =>
      _ur ? 'مستقبل کے دور اپڈیٹ ہوں؟' : 'Update future cycles?';
  String get confirmSalaryChange => _ur
      ? 'نئی متوقع تنخواہ اگلے دوروں پر لگے گی۔ پرانے دور اور موصول رقم نہیں بدلیں گے۔'
      : 'The new expected salary applies to future cycles. Past cycles and confirmed income stay as they were.';
  String get salarySettingsSaved =>
      _ur ? 'ترتیبات محفوظ ہو گئیں۔' : 'Salary settings saved.';
  String get addEarnerSalary =>
      _ur ? 'دوسرے کمانے والے کی تنخواہ' : 'Add another earner';
  String get joiningHousehold => _ur ? 'آپ شامل ہو رہے ہیں' : 'You are joining';
  String get confirmJoin => _ur ? 'گھر میں شامل ہوں' : 'Join household';
  String get salaryCurrency => _ur ? 'تنخواہ کی کرنسی' : 'Salary currency';
  String get setupIncomplete => _ur ? 'سیٹ اپ ادھورا ہے' : 'Setup incomplete';
  String get setupComplete => _ur ? 'سیٹ اپ مکمل' : 'Setup complete';
  String get primaryCycleNote => _ur
      ? 'گھر کا دور پہلے کمانے والے کے تنخواہ والے دن سے چلتا ہے۔'
      : 'The household cycle follows the first earner’s salary day.';
  String get purchaseHistory => _ur ? 'خریداری کی تاریخ' : 'Purchase history';
  String get reports => _ur ? 'رپورٹس' : 'Reports';
  String get searchPurchases => _ur ? 'عنوان تلاش کریں' : 'Search by title';
  String get allCycles => _ur ? 'تمام دور' : 'All cycles';
  String get allMembers => _ur ? 'تمام افراد' : 'All members';
  String get allMethods => _ur ? 'تمام طریقے' : 'All methods';
  String get purchaseDetails => _ur ? 'خریداری کی تفصیل' : 'Purchase details';
  String get createdBy => _ur ? 'درج کرنے والا' : 'Created by';
  String get linkedRequest => _ur ? 'درخواست سے جڑی' : 'Linked request';
  String get noPurchases =>
      _ur ? 'ابھی کوئی مکمل خریداری نہیں۔' : 'No completed purchases yet.';
  String get reconciliationAdjustment => _ur ? 'موازنہ' : 'Reconciliation';
  String get currentCycle => _ur ? 'موجودہ دور' : 'Current cycle';
  String get previousCycle => _ur ? 'پچھلا دور' : 'Previous cycle';
  String get last3Cycles => _ur ? 'پچھلے 3 دور' : 'Last 3 cycles';
  String get last6Cycles => _ur ? 'پچھلے 6 دور' : 'Last 6 cycles';
  String get last12Cycles => _ur ? 'پچھلے 12 دور' : 'Last 12 cycles';
  String get allHistory => _ur ? 'ساری محفوظ تاریخ' : 'All recorded history';
  String get customRange => _ur ? 'اپنی تاریخ' : 'Custom range';
  String get otherIncome => _ur ? 'دوسری آمدنی' : 'Other income';
  String get earnerCycles => _ur ? 'تنخواہ کے دور' : 'Salary cycles';
  String get manageOtherIncome =>
      _ur ? 'دوسری آمدنی کا انتظام' : 'Manage other income';
  String get openingBalanceMissing => _ur
      ? 'ابتدائی بیلنس ابھی درج نہیں۔'
      : 'Opening balance is not configured.';
  String get setOpeningBalance =>
      _ur ? 'ابتدائی بیلنس درج کریں' : 'Set opening balance';
  String get availableBalance => _ur ? 'دستیاب رقم' : 'Available balance';
  String get otherReceivedIncome =>
      _ur ? 'دیگر موصول آمدنی' : 'Other received income';
  String get outstandingCommitments =>
      _ur ? 'باقی وعدے' : 'Outstanding commitments';
  String get addSalaryPayment =>
      _ur ? 'تنخواہ کی ادائیگی' : 'Add salary payment';
  String get recentActivity => _ur ? 'حالیہ لین دین' : 'Recent activity';
  String get awaitingPayment => _ur ? 'ادائیگی باقی' : 'Awaiting payment';
  String get householdOverview =>
      _ur ? 'گھرانے کا خلاصہ' : 'Household overview';
  String get darkTheme => _ur ? 'گہرا انداز' : 'Dark theme';
  String get spendingTrend => _ur ? 'خرچ کا رجحان' : 'Spending trend';
  String get incomeComparison =>
      _ur ? 'متوقع بمقابلہ موصول' : 'Expected vs received';
  String get allocationVsActual =>
      _ur ? 'رکھی رقم بمقابلہ اصل خرچ' : 'Allocation vs actual';
  String get earnerContribution =>
      _ur ? 'کمانے والوں کا حصہ' : 'Earner contribution';
  String get categorySpendingChart =>
      _ur ? 'قسم کے لحاظ سے خرچ' : 'Spending by category';
  String get noReportData => _ur
      ? 'اس دور میں دکھانے کو کچھ نہیں۔'
      : 'Nothing to chart for this period.';
  String get fromDate => _ur ? 'سے' : 'From';
  String get toDate => _ur ? 'تک' : 'To';
  String get activeEarner => _ur ? 'فعال کمانے والا' : 'Active earner';
  String get inactiveEarner => _ur ? 'غیر فعال' : 'Inactive';
  String earnerSalaryLine(String expected, String received) => _ur
      ? 'متوقع $expected · موصول $received'
      : 'Expected $expected · Received $received';
  String get salaryFrequency => _ur ? 'تنخواہ کی مدت' : 'Salary frequency';
  String get monthlyFrequencyHint =>
      _ur ? 'ہر مہینے ایک مقررہ دن۔' : 'Once a month, on a salary day.';
  String get weeklyFrequencyHint =>
      _ur ? 'ہر 7 دن، ایک تاریخ سے۔' : 'Every 7 days from an anchor date.';
  String get biweeklyFrequencyHint =>
      _ur ? 'ہر 14 دن، ایک تاریخ سے۔' : 'Every 14 days from an anchor date.';
  String get anchorDate => _ur ? 'اینکر تاریخ' : 'Anchor date';
  String get anchorDateHelp => _ur
      ? 'ہفتہ وار دور اسی تاریخ سے گنتے ہیں۔'
      : 'Weekly and biweekly cycles are counted from this date.';
  String get effectiveDate => _ur ? 'موثر تاریخ' : 'Effective date';
  String get effectiveDateHelp => _ur
      ? 'یہ تبدیلی اس تاریخ سے لاگو ہوگی۔'
      : 'This change applies from this date.';
  String get chooseAnchorDate => _ur
      ? 'وہ تاریخ چنیں جس سے یہ دور شروع ہوتا ہے۔'
      : 'Choose the date this salary cycle starts.';
  String get chooseEffectiveDate => _ur
      ? 'وہ تاریخ چنیں جس سے یہ تبدیلی شروع ہوتی ہے۔'
      : 'Choose the date this change starts.';
  String get currencyMustMatch => _ur
      ? 'یہ تنخواہ دوسری کرنسی میں ہے اور گھریلو کرنسی میں شامل نہیں ہو سکتی۔'
      : 'This salary uses a different currency and cannot be added to the household currency.';
  String get currentSchedule => _ur ? 'موجودہ شیڈول' : 'Current schedule';
  String get newSchedule => _ur ? 'نیا شیڈول' : 'New schedule';
  String get nextCycleLabel => _ur ? 'اگلا دور' : 'Next cycle';
  String get salaryOnEffectiveDate =>
      _ur ? 'موثر تاریخ والا دور' : 'Cycle on the effective date';
  String get salaryCycleNotRecorded => _ur
      ? 'اس دور کی تنخواہ درج نہیں۔'
      : 'Salary for this cycle was not recorded.';
  String get frozenCyclesStay => _ur
      ? 'درج شدہ تنخواہ کے دور جیسے کے تیسے رہتے ہیں۔ یہ تبدیلی انہیں دوبارہ نہیں لکھتی۔'
      : 'Recorded salary cycles stay as they were. This change does not rewrite them.';
  String get householdCurrencyHelp => _ur
      ? 'تنخواہ گھریلو کرنسی میں رہتی ہے۔'
      : 'Salary stays in the household currency.';
  String salaryChangeInsideCycle(String started, String nextStart) => _ur
      ? 'یہ تاریخ اس دور کے اندر ہے جو $started کو شروع ہوا۔ وہ دور نہیں بدلتا۔ نیا شیڈول $nextStart سے شروع ہوتا ہے۔'
      : 'This date falls inside the cycle that started on $started. That cycle stays as it is. The new schedule starts on $nextStart.';
  String salaryAnchorDeferred(String anchor, String start, int days) => _ur
      ? 'اینکر $anchor محفوظ ہے۔ اگلا دور $start سے شروع ہوتا ہے، کیونکہ ایک درج شدہ دور اسی دن ختم ہوتا ہے۔ اینکر سے شروع کرنے سے وقفہ یا اوورلیپ بن جاتا۔ اینکر نظرانداز نہیں ہوا۔ اس کے بعد ہر دور $days دن کا ہے اور پچھلے دور کے اختتام سے شروع ہوتا ہے۔'
      : 'The anchor $anchor is saved. The next cycle starts on $start, the end of a salary cycle that is already recorded. Starting on the anchor would leave a gap or an overlap. The anchor is not ignored. Each following cycle is $days days and begins where the previous one ends.';
  String salaryAnchorApplies(String anchor, int days, String dates) => _ur
      ? 'کوئی درج شدہ دور اس حد کو طے نہیں کرتا، اس لیے اینکر $anchor ان تاریخوں کو طے کرتا ہے: $dates۔ اس کے بعد ہر دور $days دن کا ہے۔'
      : 'No recorded cycle fixes this boundary, so the anchor $anchor sets these cycle dates: $dates. Each following cycle is $days days.';
  String salaryAnchorMatchesRecorded(String anchor, int days) => _ur
      ? 'اینکر $anchor درج شدہ دور کے اختتام پر آتا ہے، اس لیے اگلا دور اسی تاریخ سے شروع ہوتا ہے۔ اس کے بعد ہر دور $days دن کا ہے۔'
      : 'The anchor $anchor falls on the end of a recorded cycle, so the next cycle starts on that date. Each following cycle is $days days.';
  String salaryDayContinues(int day, String start, String end) => _ur
      ? 'اگلا دور درج شدہ دور کے اختتام $start سے شروع ہوتا ہے اور $end تک جاتا ہے، جو تنخواہ کا دن $day ہے۔ درمیان میں وقفہ یا اوورلیپ نہیں۔'
      : 'The next cycle starts on $start, where the recorded cycle ends, and runs to $end, salary day $day. There is no gap and no overlap.';
  String salaryDaySetsCycle(int day, String dates) => _ur
      ? 'تنخواہ کا دن $day یہ دور طے کرتا ہے: $dates۔'
      : 'Salary day $day sets this cycle: $dates.';
  String get recurringExpenses =>
      _ur ? 'بار بار آنے والے خرچ' : 'Recurring Expenses';
  String get recurringExpensesSubtitle => _ur
      ? 'گھر کے مستقل بل اور وعدے سنبھالیں۔'
      : "Manage your household's regular bills and commitments.";
  String get recurringEmpty =>
      _ur ? 'ابھی کوئی بار بار آنے والا خرچ نہیں' : 'No recurring expenses yet';
  String get recurringEmptySubtitle => _ur
      ? 'آنے والے گھریلو وعدوں کے لیے اپنے مستقل بل شامل کریں۔'
      : 'Add your regular bills to keep track of upcoming household commitments.';
  String get estimatedMonthly =>
      _ur ? 'تخمینی ماہانہ رقم' : 'Estimated monthly amount';
  String get addRecurringExpense => _ur ? 'خرچ شامل کریں' : 'Add Expense';
}
