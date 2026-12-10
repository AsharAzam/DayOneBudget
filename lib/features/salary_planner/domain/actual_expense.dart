import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/features/approvals/domain/approval_record.dart';
import 'package:day_one_budget/features/purchase_scheduler/domain/scheduled_purchase.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';

enum ExpensePaymentMethod {
  cash,
  bank,
  card,
  other;

  String toJson() => name;

  static ExpensePaymentMethod fromJson(Object? json) =>
      enumByName(values, json);
}

/// A real household payment. Amounts are whole rupees, matching salary payments.
class ActualExpense {
  const ActualExpense({
    required this.id,
    required this.householdId,
    required this.salaryCycleId,
    required this.title,
    required this.category,
    required this.amount,
    required this.currencyCode,
    required this.expenseDate,
    required this.paymentMethod,
    required this.createdByMemberId,
    required this.createdAt,
    required this.updatedAt,
    this.description,
    this.linkedRecurringExpenseId,
    this.linkedRequestId,
    this.linkedAllocationId,
    this.linkedScheduledPurchaseId,
  });

  final String id;
  final String householdId;
  final String salaryCycleId;
  final String title;
  final ExpenseCategory category;
  final int amount;
  final String currencyCode;
  final DateTime expenseDate;
  final ExpensePaymentMethod paymentMethod;
  final String? description;
  final String createdByMemberId;
  final String? linkedRecurringExpenseId;
  final String? linkedRequestId;
  final String? linkedAllocationId;
  final String? linkedScheduledPurchaseId;
  final DateTime createdAt;
  final DateTime updatedAt;

  ActualExpense copyWith({
    String? title,
    ExpenseCategory? category,
    int? amount,
    DateTime? expenseDate,
    ExpensePaymentMethod? paymentMethod,
    String? description,
    bool clearDescription = false,
    String? linkedRecurringExpenseId,
    bool clearRecurring = false,
    String? linkedRequestId,
    bool clearRequest = false,
    String? linkedAllocationId,
    bool clearAllocation = false,
    String? linkedScheduledPurchaseId,
    bool clearScheduled = false,
    DateTime? updatedAt,
  }) {
    return ActualExpense(
      id: id,
      householdId: householdId,
      salaryCycleId: salaryCycleId,
      title: title ?? this.title,
      category: category ?? this.category,
      amount: amount ?? this.amount,
      currencyCode: currencyCode,
      expenseDate: expenseDate ?? this.expenseDate,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      description:
          clearDescription ? description : description ?? this.description,
      createdByMemberId: createdByMemberId,
      linkedRecurringExpenseId: clearRecurring
          ? linkedRecurringExpenseId
          : linkedRecurringExpenseId ?? this.linkedRecurringExpenseId,
      linkedRequestId: clearRequest
          ? linkedRequestId
          : linkedRequestId ?? this.linkedRequestId,
      linkedAllocationId: clearAllocation
          ? linkedAllocationId
          : linkedAllocationId ?? this.linkedAllocationId,
      linkedScheduledPurchaseId: clearScheduled
          ? linkedScheduledPurchaseId
          : linkedScheduledPurchaseId ?? this.linkedScheduledPurchaseId,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'householdId': householdId,
        'salaryCycleId': salaryCycleId,
        'title': title,
        'category': category.toJson(),
        'amount': amount,
        'currencyCode': currencyCode,
        'expenseDate': expenseDate.toIso8601String(),
        'paymentMethod': paymentMethod.toJson(),
        'description': description,
        'createdByMemberId': createdByMemberId,
        'linkedRecurringExpenseId': linkedRecurringExpenseId,
        'linkedRequestId': linkedRequestId,
        'linkedAllocationId': linkedAllocationId,
        'linkedScheduledPurchaseId': linkedScheduledPurchaseId,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory ActualExpense.fromJson(Map<String, dynamic> json) {
    return ActualExpense(
      id: json['id'] as String,
      householdId: json['householdId'] as String,
      salaryCycleId: json['salaryCycleId'] as String,
      title: json['title'] as String,
      category: ExpenseCategory.fromJson(json['category']),
      amount: (json['amount'] as num).round(),
      currencyCode: json['currencyCode'] as String? ?? householdCurrencyCode,
      expenseDate: DateTime.parse(json['expenseDate'] as String),
      paymentMethod: ExpensePaymentMethod.fromJson(json['paymentMethod']),
      description: json['description'] as String?,
      createdByMemberId: json['createdByMemberId'] as String,
      linkedRecurringExpenseId: json['linkedRecurringExpenseId'] as String?,
      linkedRequestId: json['linkedRequestId'] as String?,
      linkedAllocationId: json['linkedAllocationId'] as String?,
      linkedScheduledPurchaseId: json['linkedScheduledPurchaseId'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }
}

/// How recorded spending changes flexible balance.
///
/// Fixed commitments, allocation holds, and installments are already subtracted.
/// A linked payment replaces that reserve with the actual amount: unused reserve
/// is released and only an excess is added. Holds and installment plans are not
/// rewritten. Partial payments on one reserve are not combined.
class ActualSpendEffect {
  const ActualSpendEffect({
    required this.actualSpent,
    required this.extraSpend,
  });

  final int actualSpent;
  final int extraSpend;

  static ActualSpendEffect forCycle({
    required String cycleId,
    required List<ActualExpense> expenses,
    required List<AllocationHold> allocations,
    List<ScheduledPurchase> scheduled = const [],
  }) {
    var spent = 0;
    var extra = 0;
    final inCycle = <ActualExpense>[];
    for (final expense in expenses) {
      if (expense.salaryCycleId != cycleId) continue;
      inCycle.add(expense);
      spent += expense.amount;
    }
    final allocationGroups = <String, List<ActualExpense>>{};
    final installmentGroups = <String, List<ActualExpense>>{};
    for (final expense in inCycle) {
      if (expense.linkedRecurringExpenseId != null) continue;
      final allocationId = expense.linkedAllocationId;
      if (allocationId != null) {
        allocationGroups.putIfAbsent(allocationId, () => []).add(expense);
        continue;
      }
      final scheduledId = expense.linkedScheduledPurchaseId;
      if (scheduledId != null) {
        installmentGroups.putIfAbsent(scheduledId, () => []).add(expense);
        continue;
      }
      extra += expense.amount;
    }
    for (final hold in allocations) {
      if (hold.cycleId != cycleId) continue;
      extra += _reconcile(
        allocationGroups.remove(hold.id) ?? const [],
        hold.estimatedAmount.round(),
      );
    }
    for (final item in scheduled) {
      extra += _reconcile(
        installmentGroups.remove(item.id) ?? const [],
        item.estimatedAmount.round(),
      );
    }
    for (final leftover in [...allocationGroups.values, ...installmentGroups.values]) {
      for (final expense in leftover) {
        extra += expense.amount;
      }
    }
    return ActualSpendEffect(actualSpent: spent, extraSpend: extra);
  }

  /// One linked payment settles the reserve. Further links are extra spending.
  static int _reconcile(List<ActualExpense> linked, int reserved) {
    if (linked.isEmpty) return 0;
    final ordered = [...linked]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    var adjustment = ordered.first.amount - reserved;
    for (final extra in ordered.skip(1)) {
      adjustment += extra.amount;
    }
    return adjustment;
  }
}
