import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/storage/database_identity.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/format/id_generator.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/auth/domain/secret_hash.dart';
import 'package:day_one_budget/features/approvals/domain/approval_action.dart';
import 'package:day_one_budget/features/approvals/domain/approval_record.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/household_inventory/domain/inventory_item.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';
import 'package:day_one_budget/features/purchase_scheduler/domain/scheduled_purchase.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/salary_planner/domain/template_history.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';

class EarnerSalaryConfig {
  EarnerSalaryConfig({
    required this.memberId,
    required this.earnerName,
    required this.currencyCode,
    this.expectedAmount,
    this.salaryDay,
    this.active = true,
    this.frequency = SalaryFrequency.monthly,
    this.anchorDate,
    this.effectiveFrom,
    this.createdAt,
    this.updatedAt,
  });

  final String memberId;
  final String earnerName;
  String currencyCode;
  int? expectedAmount;
  int? salaryDay;
  bool active;
  SalaryFrequency frequency;

  /// Weekly and biweekly cycles repeat from this date. Monthly cycles use [salaryDay].
  DateTime? anchorDate;
  DateTime? effectiveFrom;
  DateTime? createdAt;
  DateTime? updatedAt;

  bool get isConfigured {
    if (expectedAmount == null || expectedAmount! <= 0) return false;
    if (frequency == SalaryFrequency.monthly) return salaryDay != null;
    return anchorDate != null;
  }

  /// Inactive and unfinished profiles stay out of future household income.
  bool get countsTowardExpected => active && isConfigured;

  EarnerSalaryConfig copyWith({
    String? earnerName,
    String? currencyCode,
    int? expectedAmount,
    int? salaryDay,
    bool? active,
    SalaryFrequency? frequency,
    DateTime? anchorDate,
    DateTime? effectiveFrom,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return EarnerSalaryConfig(
      memberId: memberId,
      earnerName: earnerName ?? this.earnerName,
      currencyCode: currencyCode ?? this.currencyCode,
      expectedAmount: expectedAmount ?? this.expectedAmount,
      salaryDay: salaryDay ?? this.salaryDay,
      active: active ?? this.active,
      frequency: frequency ?? this.frequency,
      anchorDate: anchorDate ?? this.anchorDate,
      effectiveFrom: effectiveFrom ?? this.effectiveFrom,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class HouseholdProfile {
  HouseholdProfile({
    required this.id,
    required this.name,
    required this.salaryDay,
    required this.salaryAmount,
    this.country = 'Pakistan',
    this.currencyCode = 'PKR',
    List<EarnerSalaryConfig>? earners,
  }) : earners = earners ?? <EarnerSalaryConfig>[];

  final String id;
  String name;
  String country;
  String currencyCode;
  int salaryDay;
  double salaryAmount;
  final List<EarnerSalaryConfig> earners;

  bool get salaryConfigured => salaryAmount > 0;

  void applyEarnerTotals() {
    var total = 0;
    int? primaryDay;
    for (final earner in earners) {
      if (!earner.countsTowardExpected) continue;
      total += earner.expectedAmount!;
      primaryDay ??= earner.salaryDay;
    }
    salaryAmount = total.toDouble();
    if (primaryDay != null) salaryDay = primaryDay;
  }
}

/// Financial records for a single household. Cycle ids are not unique across
/// households, so each household keeps its own lists.
class HouseholdLedger {
  final templates = <RecurringExpenseTemplate>[];
  final templateRevisions = <RecurringTemplateRevision>[];
  final cycleExpenses = <CycleExpense>[];
  final requests = <PurchaseRequest>[];
  final approvalHistory = <ApprovalEvent>[];
  final carryForward = <CarryForwardItem>[];
  final allocations = <AllocationHold>[];
  final recordedCycles = <String, SalaryCycle>{};
  final savingsByCycle = <String, double>{};
  final salaryPayments = <SalaryPayment>[];
  final recurringSnapshots = <String, List<CycleRecurringSnapshot>>{};
  final inventory = <InventoryItem>[];
  final scheduled = <ScheduledPurchase>[];
  final notifications = <AppNotification>[];
  final notificationPreferences = <NotificationPreference>[];
  final actualExpenses = <ActualExpense>[];
  final earnerCycles = <String, EarnerSalaryCycle>{};
  final salaryRevisions = <SalaryRevision>[];
  final otherIncomes = <OtherIncome>[];
  final recurringOccurrences = <RecurringOccurrence>[];
  final savingsContributions = <SavingsContribution>[];
  final auditLog = <FinancialAuditEntry>[];

  /// Null means the household has not recorded an opening balance.
  int? openingBalance;
}

/// In-memory books keyed by household id. Members stay in one directory
/// because each member already records which household they belong to.
class MockHouseholdStore {
  MockHouseholdStore({DateTime Function()? clock})
      : clock = clock ?? DateTime.now,
        ids = IdGenerator() {
    _seed();
  }

  DateTime Function() clock;
  final IdGenerator ids;
  final calculator = const SalaryCycleCalculator();

  final household = HouseholdProfile(
    id: 'household-demo',
    name: 'North House',
    salaryDay: 7,
    salaryAmount: 250000,
  );
  final extraHouseholds = <String, HouseholdProfile>{};
  final _ledgers = <String, HouseholdLedger>{};
  final _unconfigured = <String, HouseholdProfile>{};

  final members = <HouseholdMember>[];

  /// Test hook so a confirmation can stay in flight. Production leaves this null.
  Future<void> Function()? beforeSalaryConfirm;

  /// Copies the books after a successful write. Unset while tests stay in memory.
  Future<void> Function()? writeBooks;

  /// Closes the attached database. Unset while tests stay in memory.
  Future<void> Function()? closeBooks;

  /// Consistent snapshot of the open database. Unset while tests stay in memory.
  Future<void> Function(String destination)? snapshotBooks;

  /// Checkpoints the open database before a restore closes it.
  Future<void> Function()? checkpointBooks;

  /// Path of the attached database file.
  String? databasePath;

  /// True after the live file has been opened with the device SQLCipher key.
  bool databaseEncrypted = false;

  /// Plaintext snapshot of an encrypted database, for a backup envelope.
  Future<void> Function(String destination)? exportPlainBooks;

  /// `PRAGMA wal_checkpoint(FULL)` before encryption.
  Future<void> Function()? checkpointFullBooks;

  /// Ids currently stored in the open database.
  Future<DatabaseIdentity> Function()? readIdentityBooks;

  /// When the last successful backup was created, in UTC ISO-8601.
  String? lastBackupAt;

  /// File name of the last successful backup.
  String? lastBackupLabel;

  String? currentMemberId;

  /// True after the device notification permission has been requested once.
  bool deviceNotificationAsked = false;

  /// Local account records. Password digests only. The session token stays in
  /// secure storage. This is not server authentication.
  Map<String, dynamic> localAccounts = {
    'accounts': <dynamic>[],
    'invites': <String, String>{},
  };

  /// Occurrence keys already handed to the device for a due-soon reminder.
  ///
  /// `scheduled:` means a future alarm was given to the OS. `shown:` means the
  /// 09:00 time had already passed and one immediate alert was posted.
  final deliveredDeviceReminders = <String>{};

  HouseholdLedger ledgerFor(String householdId) {
    return _ledgers.putIfAbsent(householdId, HouseholdLedger.new);
  }

  HouseholdLedger get activeLedger => ledgerFor(activeProfile.id);

  List<RecurringExpenseTemplate> get templates => activeLedger.templates;
  List<CycleExpense> get cycleExpenses => activeLedger.cycleExpenses;
  List<PurchaseRequest> get requests => activeLedger.requests;
  List<ApprovalEvent> get approvalHistory => activeLedger.approvalHistory;
  List<CarryForwardItem> get carryForward => activeLedger.carryForward;
  List<AllocationHold> get allocations => activeLedger.allocations;
  Map<String, SalaryCycle> get recordedCycles => activeLedger.recordedCycles;
  Map<String, double> get savingsByCycle => activeLedger.savingsByCycle;
  List<SalaryPayment> get salaryPayments => activeLedger.salaryPayments;
  List<InventoryItem> get inventory => activeLedger.inventory;
  List<ScheduledPurchase> get scheduled => activeLedger.scheduled;
  List<AppNotification> get notifications => activeLedger.notifications;
  List<ActualExpense> get actualExpenses => activeLedger.actualExpenses;

  DateTime today() => clock();

  /// Saves every household book in one database transaction.
  ///
  /// Does nothing until startup attaches a database, so existing in-memory
  /// tests keep their current behavior.
  Future<void> persist() {
    final save = writeBooks;
    if (save == null) return Future<void>.value();
    return save();
  }

  /// Restores [id] as a real household that later saves will include.
  HouseholdProfile adoptHousehold(String id) {
    if (id == household.id) return household;
    final existing = extraHouseholds[id];
    if (existing != null) return existing;
    final parked = _unconfigured.remove(id);
    final profile = parked ??
        HouseholdProfile(
          id: id,
          name: '',
          salaryDay: 1,
          salaryAmount: 0,
        );
    extraHouseholds[id] = profile;
    ledgerFor(id);
    return profile;
  }

  HouseholdProfile profileFor(String id) {
    if (id == household.id) return household;
    final created = extraHouseholds[id];
    if (created != null) return created;
    return _unconfigured.putIfAbsent(id, () {
      ledgerFor(id);
      return HouseholdProfile(
        id: id,
        name: '',
        salaryDay: 1,
        salaryAmount: 0,
      );
    });
  }

  /// The signed-in member's household. With no member selected, the store's
  /// own demo household is used. Any other id resolves only to that household.
  HouseholdProfile get activeProfile {
    final memberId = currentMemberId;
    if (memberId == null) return household;
    final member = findMember(memberId);
    if (member == null) return profileFor('missing-member');
    return profileFor(member.householdId);
  }

  HouseholdProfile createHousehold({
    required String id,
    required String name,
    required String country,
    required String currencyCode,
    required String founderId,
    required String founderName,
  }) {
    final profile = HouseholdProfile(
      id: id,
      name: name,
      country: country,
      currencyCode: currencyCode,
      salaryDay: 1,
      salaryAmount: 0,
      earners: [
        EarnerSalaryConfig(
          memberId: founderId,
          earnerName: founderName,
          currencyCode: currencyCode,
        ),
      ],
    );
    extraHouseholds[id] = profile;
    ledgerFor(id);
    return profile;
  }

  SalaryCycle currentCycle() {
    final profile = activeProfile;
    final day = profile.salaryDay < 1 || profile.salaryDay > 31
        ? 1
        : profile.salaryDay;
    return calculator.cycleContaining(
      salaryDay: day,
      income: profile.salaryAmount,
      date: today(),
    );
  }

  HouseholdMember? findMember(String id) {
    for (final member in members) {
      if (member.id == id) return member;
    }
    return null;
  }

  void updateMember(HouseholdMember member) {
    final index = members.indexWhere((item) => item.id == member.id);
    if (index >= 0) members[index] = member;
  }

  void replaceTemplate(RecurringExpenseTemplate template) {
    final book = activeLedger;
    final index = book.templates.indexWhere((item) => item.id == template.id);
    if (index < 0) return;
    final current = book.templates[index];
    book.templates[index] = template;
    if (!templateContentChanged(current, template)) return;
    recordTemplateRevision(
      revisions: book.templateRevisions,
      householdId: activeProfile.id,
      previous: current,
      next: template,
      today: dateOnly(today()),
      revisionId: ids.next('revision'),
    );
  }

  void replaceRequest(PurchaseRequest request) {
    final items = activeLedger.requests;
    final index = items.indexWhere((item) => item.id == request.id);
    if (index >= 0) items[index] = request;
  }

  /// Inserts [notification] into its household ledger.
  ///
  /// Returns false when the same id or source key is already stored.
  bool addNotification(AppNotification notification) {
    final householdId = notification.householdId.isEmpty
        ? activeProfile.id
        : notification.householdId;
    final stored = notification.householdId == householdId
        ? notification
        : notification.copyWith(householdId: householdId);
    final ledger = ledgerFor(householdId);
    final duplicate = ledger.notifications.any(
      (item) =>
          item.id == stored.id ||
          (stored.sourceKey != null &&
              item.sourceKey == stored.sourceKey &&
              item.recipientMemberId == stored.recipientMemberId),
    );
    if (duplicate) return false;
    ledger.notifications.insert(0, stored);
    return true;
  }

  void markAllNotificationsRead() {
    final items = activeLedger.notifications;
    for (var index = 0; index < items.length; index++) {
      items[index] = items[index].copyWith(read: true);
    }
  }

  void _seed() {
    final book = ledgerFor(household.id);
    members.addAll([
      _member('amina', 'Amina Qureshi', AppRole.earner,
          FamilyPermissions.earnerAdmin, MockAccess.aminaPin),
      _member('omar', 'Omar Qureshi', AppRole.earner,
          FamilyPermissions.earnerPlanner, MockAccess.omarPin),
      _member('hira', 'Hira Qureshi', AppRole.householdMember,
          FamilyPermissions.householdStandard, MockAccess.hiraPin),
      _member('zayn', 'Zayn Qureshi', AppRole.householdMember,
          FamilyPermissions.householdLimited, MockAccess.zaynPin),
    ]);

    book.templates.addAll(const [
      RecurringExpenseTemplate(
        id: 'rent',
        name: 'Rent',
        defaultAmount: 80000,
        category: ExpenseCategory.rent,
      ),
      RecurringExpenseTemplate(
        id: 'utilities',
        name: 'Utilities',
        defaultAmount: 15000,
        category: ExpenseCategory.utilities,
      ),
      RecurringExpenseTemplate(
        id: 'groceries',
        name: 'Groceries',
        defaultAmount: 40000,
        category: ExpenseCategory.groceries,
      ),
      RecurringExpenseTemplate(
        id: 'school',
        name: 'School fees',
        defaultAmount: 25000,
        category: ExpenseCategory.education,
      ),
      RecurringExpenseTemplate(
        id: 'transport',
        name: 'Transport',
        defaultAmount: 12000,
        category: ExpenseCategory.transport,
      ),
    ]);
    // The seed has no earlier record. The current amounts are reliable from
    // the first day of this month, which is what the open salary cycle uses.
    final knownFrom = DateTime(this.today().year, this.today().month, 1);
    for (final template in book.templates) {
      book.templateRevisions.add(templateRevision(
        id: 'seed-revision-${template.id}',
        householdId: household.id,
        template: template,
        effectiveFrom: knownFrom,
      ));
    }

    household.earners.add(
      EarnerSalaryConfig(
        memberId: 'amina',
        earnerName: 'Amina Qureshi',
        currencyCode: 'PKR',
        expectedAmount: 250000,
        salaryDay: 7,
      ),
    );
    final today = dateOnly(this.today());
    final cycle = currentCycle();
    final nextCycle = calculator.cycleContaining(
      salaryDay: household.salaryDay,
      income: household.salaryAmount,
      date: cycle.end,
    );
    book.requests.addAll([
      PurchaseRequest(
        id: 'req-shoes',
        householdId: household.id,
        requesterId: 'hira',
        requesterName: 'Hira Qureshi',
        productName: 'School shoes',
        category: ExpenseCategory.education,
        estimatedPrice: 4500,
        priority: RequestPriority.high,
        status: RequestStatus.pending,
        note: 'Needed before the new term.',
        neededBy: _inside(today.add(const Duration(days: 6)), cycle),
        createdAt: today,
        fromSmartScan: false,
      ),
      PurchaseRequest(
        id: 'req-rice',
        householdId: household.id,
        requesterId: 'zayn',
        requesterName: 'Zayn Qureshi',
        productName: 'Rice 10kg',
        category: ExpenseCategory.groceries,
        estimatedPrice: 3200,
        priority: RequestPriority.normal,
        status: RequestStatus.pending,
        note: 'The jar is almost empty.',
        aiExplanation:
            'One 10kg bag of rice. Any stock reading is only an estimate.',
        neededBy: _inside(today.add(const Duration(days: 4)), cycle),
        createdAt: today,
        fromSmartScan: false,
      ),
      PurchaseRequest(
        id: 'req-filter',
        householdId: household.id,
        requesterId: 'omar',
        requesterName: 'Omar Qureshi',
        productName: 'Water filter cartridge',
        category: ExpenseCategory.household,
        estimatedPrice: 1800,
        priority: RequestPriority.low,
        status: RequestStatus.deferred,
        note: 'Current cartridge still has a week left.',
        neededBy: _inside(today.add(const Duration(days: 12)), cycle),
        createdAt: today.subtract(const Duration(days: 2)),
        fromSmartScan: false,
        decisionNote: 'Revisit after the utility bill.',
        decidedById: 'amina',
        targetCycleId: nextCycle.id,
        decidedAt: today.subtract(const Duration(days: 1)),
      ),
    ]);
    book.approvalHistory.add(
      ApprovalEvent(
        id: 'decision-filter',
        requestId: 'req-filter',
        action: ApprovalAction.defer,
        status: RequestStatus.deferred,
        actorId: 'amina',
        actorName: 'Amina Qureshi',
        reason: 'Revisit after the utility bill.',
        createdAt: today.subtract(const Duration(days: 1)),
        targetCycleId: nextCycle.id,
      ),
    );
    book.carryForward.add(
      CarryForwardItem(
        id: 'carry-filter',
        requestId: 'req-filter',
        targetCycleId: nextCycle.id,
        reason: 'Revisit after the utility bill.',
        createdAt: today.subtract(const Duration(days: 1)),
      ),
    );

    book.inventory.addAll(const [
      InventoryItem(
        id: 'milk',
        name: 'Milk',
        quantity: 1,
        unit: 'L',
        category: ExpenseCategory.groceries,
        lowStock: true,
      ),
      InventoryItem(
        id: 'rice',
        name: 'Rice',
        quantity: 4,
        unit: 'kg',
        category: ExpenseCategory.groceries,
        lowStock: false,
      ),
      InventoryItem(
        id: 'oil',
        name: 'Cooking oil',
        quantity: 1,
        unit: 'bottle',
        category: ExpenseCategory.groceries,
        lowStock: true,
      ),
      InventoryItem(
        id: 'tea',
        name: 'Tea',
        quantity: 2,
        unit: 'box',
        category: ExpenseCategory.groceries,
        lowStock: false,
      ),
    ]);

    book.scheduled.addAll([
      ScheduledPurchase(
        id: 'plan-internet',
        name: 'Internet bill',
        estimatedAmount: 3500,
        plannedDate: _inside(today.add(const Duration(days: 5)), cycle),
        note: 'Record only. No payment is sent.',
      ),
      ScheduledPurchase(
        id: 'plan-grocery',
        name: 'Grocery top-up',
        estimatedAmount: 8000,
        plannedDate: _inside(today.add(const Duration(days: 10)), cycle),
        note: 'Buy after the school-shoes decision.',
      ),
    ]);

    book.notifications.addAll([
      AppNotification(
        id: 'note-shoes',
        kind: NotificationKind.requestSubmitted,
        actorName: 'Hira Qureshi',
        subject: 'School shoes',
        createdAt: today,
        read: false,
      ),
      AppNotification(
        id: 'note-filter',
        kind: NotificationKind.requestDeferred,
        actorName: 'Amina Qureshi',
        subject: 'Water filter cartridge',
        createdAt: today.subtract(const Duration(days: 1)),
        read: true,
      ),
    ]);
  }

  HouseholdMember _member(
    String id,
    String name,
    AppRole role,
    FamilyPermissions permissions,
    String pin,
  ) {
    return HouseholdMember(
      id: id,
      name: name,
      role: role,
      permissions: permissions,
      householdId: household.id,
      pinDigest: SecretHash.of(pin, salt: id),
    );
  }

  DateTime _inside(DateTime preferred, SalaryCycle cycle) {
    final day = dateOnly(preferred);
    if (day.isBefore(cycle.start)) return cycle.start;
    if (!day.isBefore(cycle.end)) {
      return dateOnly(cycle.end.subtract(const Duration(days: 1)));
    }
    return day;
  }
}
