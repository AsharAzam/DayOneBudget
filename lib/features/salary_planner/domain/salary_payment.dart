import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';

/// Whole rupees. The household does not store a fractional currency.
const householdCurrencyCode = 'PKR';

enum SalaryPaymentMethod {
  bankTransfer,
  cash,
  other;

  String toJson() => name;

  static SalaryPaymentMethod? fromJson(Object? json) {
    if (json == null || '$json'.isEmpty) return null;
    return enumByName(values, json);
  }
}

enum SalaryPaymentStatus {
  confirmed;

  String toJson() => name;

  static SalaryPaymentStatus fromJson(Object? json) => enumByName(values, json);
}

enum SalaryReceiptStatus { notReceived, partial, received, aboveExpected }

class SalaryPayment {
  const SalaryPayment({
    required this.id,
    required this.salaryCycleId,
    required this.amount,
    required this.currencyCode,
    required this.receivedDate,
    required this.status,
    this.paymentMethod,
    this.notes,
    this.earnerMemberId,
    this.earnerName,
    this.householdId,
    this.earnerCycleId,
    this.reference,
    this.createdByMemberId,
    this.createdAt,
  });

  final String id;
  final String salaryCycleId;
  final int amount;
  final String currencyCode;
  final DateTime receivedDate;
  final SalaryPaymentMethod? paymentMethod;
  final String? notes;
  final SalaryPaymentStatus status;
  final String? earnerMemberId;
  final String? earnerName;
  final String? householdId;
  final String? earnerCycleId;
  final String? reference;
  final String? createdByMemberId;
  final DateTime? createdAt;

  SalaryPayment copyWith({int? amount, String? notes}) {
    return SalaryPayment(
      id: id,
      salaryCycleId: salaryCycleId,
      amount: amount ?? this.amount,
      currencyCode: currencyCode,
      receivedDate: receivedDate,
      status: status,
      paymentMethod: paymentMethod,
      notes: notes ?? this.notes,
      earnerMemberId: earnerMemberId,
      earnerName: earnerName,
      householdId: householdId,
      earnerCycleId: earnerCycleId,
      reference: reference,
      createdByMemberId: createdByMemberId,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'salaryCycleId': salaryCycleId,
        'amount': amount,
        'currencyCode': currencyCode,
        'receivedDate': receivedDate.toIso8601String(),
        'paymentMethod': paymentMethod?.toJson(),
        'notes': notes,
        'status': status.toJson(),
        'earnerMemberId': earnerMemberId,
        'earnerName': earnerName,
        'householdId': householdId,
        'earnerCycleId': earnerCycleId,
        'reference': reference,
        'createdByMemberId': createdByMemberId,
        'createdAt': createdAt?.toIso8601String(),
      };

  factory SalaryPayment.fromJson(Map<String, dynamic> json) {
    return SalaryPayment(
      id: json['id'] as String,
      salaryCycleId: json['salaryCycleId'] as String,
      amount: (json['amount'] as num).round(),
      currencyCode: json['currencyCode'] as String? ?? householdCurrencyCode,
      receivedDate: DateTime.parse(json['receivedDate'] as String),
      paymentMethod: SalaryPaymentMethod.fromJson(json['paymentMethod']),
      notes: json['notes'] as String?,
      status: SalaryPaymentStatus.fromJson(json['status'] ?? 'confirmed'),
      earnerMemberId: json['earnerMemberId'] as String?,
      earnerName: json['earnerName'] as String?,
      householdId: json['householdId'] as String?,
      earnerCycleId: json['earnerCycleId'] as String?,
      reference: json['reference'] as String?,
      createdByMemberId: json['createdByMemberId'] as String?,
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.parse(json['createdAt'] as String),
    );
  }
}

class SalarySummary {
  const SalarySummary({
    required this.cycle,
    required this.expectedAmount,
    required this.payments,
    required this.timeline,
    required this.today,
    required this.isCurrent,
    this.earners = const [],
  });

  final SalaryCycle cycle;
  final int expectedAmount;
  final List<SalaryPayment> payments;
  final List<SalaryCycle> timeline;
  final DateTime today;
  final bool isCurrent;
  final List<EarnerCycleIncome> earners;

  int get totalReceived {
    var total = 0;
    for (final payment in payments) {
      if (payment.status == SalaryPaymentStatus.confirmed) {
        total += payment.amount;
      }
    }
    return total;
  }

  int get pendingAmount {
    final gap = expectedAmount - totalReceived;
    return gap < 0 ? 0 : gap;
  }

  bool get aboveExpected => totalReceived > expectedAmount;

  SalaryReceiptStatus get status {
    if (totalReceived <= 0) return SalaryReceiptStatus.notReceived;
    if (totalReceived < expectedAmount) return SalaryReceiptStatus.partial;
    if (totalReceived > expectedAmount) return SalaryReceiptStatus.aboveExpected;
    return SalaryReceiptStatus.received;
  }

  DateTime? get latestReceivedDate {
    DateTime? latest;
    for (final payment in payments) {
      if (latest == null || payment.receivedDate.isAfter(latest)) {
        latest = payment.receivedDate;
      }
    }
    return latest;
  }

  double get progress {
    if (expectedAmount <= 0) return totalReceived > 0 ? 1 : 0;
    final ratio = totalReceived / expectedAmount;
    if (ratio < 0) return 0;
    if (ratio > 1) return 1;
    return ratio;
  }

  factory SalarySummary.fromJson(Map<String, dynamic> json) {
    return SalarySummary(
      cycle: SalaryCycle.fromJson(json['cycle'] as Map<String, dynamic>),
      expectedAmount: (json['expectedAmount'] as num).round(),
      payments: decodeList(json['payments'], SalaryPayment.fromJson),
      timeline: decodeList(json['timeline'], SalaryCycle.fromJson),
      today: DateTime.parse(json['today'] as String),
      isCurrent: json['isCurrent'] as bool? ?? false,
      earners: decodeList(json['earners'], EarnerCycleIncome.fromJson),
    );
  }
}

/// Whole rupees. A fraction is rejected so money is never stored as a float.
int? wholeRupees(String raw) {
  final parsed = parseAmount(raw);
  if (parsed == null) return null;
  if ((parsed - parsed.round()).abs() > 0.001) return null;
  return parsed.round();
}
