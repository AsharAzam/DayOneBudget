enum NotificationKind {
  requestSubmitted,
  requestApproved,
  requestDeferred,
  requestRejected,
  recurringDueSoon,
  recurringOverdue,
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.actorName,
    required this.subject,
    required this.createdAt,
    required this.read,
    this.detail = '',
    this.householdId = '',
    this.recipientMemberId,
    this.sourceKey,
  });

  final String id;
  final NotificationKind kind;
  final String actorName;
  final String subject;
  final DateTime createdAt;
  final bool read;
  final String detail;

  /// Empty on records saved before household ids were stored. Those rows still
  /// belong to the ledger they were loaded from.
  final String householdId;

  /// Null means every permitted member of the household can see the row.
  final String? recipientMemberId;

  /// Stable key used to keep the same reminder from being stored twice.
  final String? sourceKey;

  bool get isRecurringReminder =>
      kind == NotificationKind.recurringDueSoon ||
      kind == NotificationKind.recurringOverdue;

  AppNotification copyWith({
    bool? read,
    String? householdId,
    String? detail,
  }) {
    return AppNotification(
      id: id,
      kind: kind,
      actorName: actorName,
      subject: subject,
      createdAt: createdAt,
      read: read ?? this.read,
      detail: detail ?? this.detail,
      householdId: householdId ?? this.householdId,
      recipientMemberId: recipientMemberId,
      sourceKey: sourceKey,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'actorName': actorName,
        'subject': subject,
        'createdAt': createdAt.toIso8601String(),
        'read': read,
        'detail': detail,
        'householdId': householdId,
        'recipientMemberId': recipientMemberId,
        'sourceKey': sourceKey,
      };

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'] as String,
      kind: NotificationKind.values.byName(json['kind'] as String),
      actorName: json['actorName'] as String,
      subject: json['subject'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      read: json['read'] as bool? ?? false,
      detail: json['detail'] as String? ?? '',
      householdId: json['householdId'] as String? ?? '',
      recipientMemberId: json['recipientMemberId'] as String?,
      sourceKey: json['sourceKey'] as String?,
    );
  }
}

/// One member's reminder choices. Missing rows use these defaults.
class NotificationPreference {
  const NotificationPreference({
    required this.householdId,
    required this.memberId,
    this.dueSoon = true,
    this.overdue = true,
    this.requestUpdates = true,
  });

  final String householdId;
  final String memberId;
  final bool dueSoon;
  final bool overdue;
  final bool requestUpdates;

  bool allows(NotificationKind kind) {
    return switch (kind) {
      NotificationKind.recurringDueSoon => dueSoon,
      NotificationKind.recurringOverdue => overdue,
      NotificationKind.requestSubmitted ||
      NotificationKind.requestApproved ||
      NotificationKind.requestDeferred ||
      NotificationKind.requestRejected =>
        requestUpdates,
    };
  }

  NotificationPreference copyWith({
    bool? dueSoon,
    bool? overdue,
    bool? requestUpdates,
  }) {
    return NotificationPreference(
      householdId: householdId,
      memberId: memberId,
      dueSoon: dueSoon ?? this.dueSoon,
      overdue: overdue ?? this.overdue,
      requestUpdates: requestUpdates ?? this.requestUpdates,
    );
  }
}
