import 'package:day_one_budget/core/format/format.dart';

enum AppRole {
  earner,
  householdMember;

  String toJson() => name;

  static AppRole fromJson(Object? json) => enumByName(values, json);
}

/// Configurable access for one person. Nothing here is derived from gender.
class FamilyPermissions {
  const FamilyPermissions({
    required this.canViewSalaryPlan,
    required this.canEditSalaryPlan,
    required this.canManageExpenses,
    required this.canManageRecurringDefaults,
    required this.canApproveRequests,
    required this.canViewRequests,
    required this.canSubmitRequests,
    required this.canUseSmartScan,
    required this.canViewInventory,
    required this.canManageInventory,
    required this.canSchedulePurchases,
    required this.canManageMemberPermissions,
    this.canManageOtherIncome = false,
  });

  final bool canViewSalaryPlan;
  final bool canEditSalaryPlan;
  final bool canManageExpenses;
  final bool canManageRecurringDefaults;
  final bool canApproveRequests;
  final bool canViewRequests;
  final bool canSubmitRequests;
  final bool canUseSmartScan;
  final bool canViewInventory;
  final bool canManageInventory;
  final bool canSchedulePurchases;
  final bool canManageMemberPermissions;
  final bool canManageOtherIncome;

  static const none = FamilyPermissions(
    canViewSalaryPlan: false,
    canEditSalaryPlan: false,
    canManageExpenses: false,
    canManageRecurringDefaults: false,
    canApproveRequests: false,
    canViewRequests: false,
    canSubmitRequests: false,
    canUseSmartScan: false,
    canViewInventory: false,
    canManageInventory: false,
    canSchedulePurchases: false,
    canManageMemberPermissions: false,
  );

  static const earnerAdmin = FamilyPermissions(
    canViewSalaryPlan: true,
    canEditSalaryPlan: true,
    canManageExpenses: true,
    canManageRecurringDefaults: true,
    canApproveRequests: true,
    canViewRequests: true,
    canSubmitRequests: true,
    canUseSmartScan: true,
    canViewInventory: true,
    canManageInventory: true,
    canSchedulePurchases: true,
    canManageMemberPermissions: true,
    canManageOtherIncome: true,
  );

  /// Earner who can plan this cycle, but cannot approve or change future defaults.
  static const earnerPlanner = FamilyPermissions(
    canViewSalaryPlan: true,
    canEditSalaryPlan: true,
    canManageExpenses: true,
    canManageRecurringDefaults: false,
    canApproveRequests: false,
    canViewRequests: true,
    canSubmitRequests: true,
    canUseSmartScan: true,
    canViewInventory: true,
    canManageInventory: false,
    canSchedulePurchases: true,
    canManageMemberPermissions: false,
    canManageOtherIncome: true,
  );

  static const householdStandard = FamilyPermissions(
    canViewSalaryPlan: false,
    canEditSalaryPlan: false,
    canManageExpenses: false,
    canManageRecurringDefaults: false,
    canApproveRequests: false,
    canViewRequests: true,
    canSubmitRequests: true,
    canUseSmartScan: true,
    canViewInventory: true,
    canManageInventory: false,
    canSchedulePurchases: false,
    canManageMemberPermissions: false,
  );

  static const householdLimited = FamilyPermissions(
    canViewSalaryPlan: false,
    canEditSalaryPlan: false,
    canManageExpenses: false,
    canManageRecurringDefaults: false,
    canApproveRequests: false,
    canViewRequests: true,
    canSubmitRequests: true,
    canUseSmartScan: false,
    canViewInventory: true,
    canManageInventory: false,
    canSchedulePurchases: false,
    canManageMemberPermissions: false,
  );

  /// Approval stays an earner capability. Every other flag is configurable.
  FamilyPermissions sanitizedFor(AppRole role) {
    if (role == AppRole.earner) return this;
    return copyWith(canApproveRequests: false);
  }

  FamilyPermissions copyWith({
    bool? canViewSalaryPlan,
    bool? canEditSalaryPlan,
    bool? canManageExpenses,
    bool? canManageRecurringDefaults,
    bool? canApproveRequests,
    bool? canViewRequests,
    bool? canSubmitRequests,
    bool? canUseSmartScan,
    bool? canViewInventory,
    bool? canManageInventory,
    bool? canSchedulePurchases,
    bool? canManageMemberPermissions,
    bool? canManageOtherIncome,
  }) {
    return FamilyPermissions(
      canViewSalaryPlan: canViewSalaryPlan ?? this.canViewSalaryPlan,
      canEditSalaryPlan: canEditSalaryPlan ?? this.canEditSalaryPlan,
      canManageExpenses: canManageExpenses ?? this.canManageExpenses,
      canManageRecurringDefaults:
          canManageRecurringDefaults ?? this.canManageRecurringDefaults,
      canApproveRequests: canApproveRequests ?? this.canApproveRequests,
      canViewRequests: canViewRequests ?? this.canViewRequests,
      canSubmitRequests: canSubmitRequests ?? this.canSubmitRequests,
      canUseSmartScan: canUseSmartScan ?? this.canUseSmartScan,
      canViewInventory: canViewInventory ?? this.canViewInventory,
      canManageInventory: canManageInventory ?? this.canManageInventory,
      canSchedulePurchases: canSchedulePurchases ?? this.canSchedulePurchases,
      canManageMemberPermissions:
          canManageMemberPermissions ?? this.canManageMemberPermissions,
      canManageOtherIncome: canManageOtherIncome ?? this.canManageOtherIncome,
    );
  }

  Map<String, dynamic> toJson() => {
        'canViewSalaryPlan': canViewSalaryPlan,
        'canEditSalaryPlan': canEditSalaryPlan,
        'canManageExpenses': canManageExpenses,
        'canManageRecurringDefaults': canManageRecurringDefaults,
        'canApproveRequests': canApproveRequests,
        'canViewRequests': canViewRequests,
        'canSubmitRequests': canSubmitRequests,
        'canUseSmartScan': canUseSmartScan,
        'canViewInventory': canViewInventory,
        'canManageInventory': canManageInventory,
        'canSchedulePurchases': canSchedulePurchases,
        'canManageMemberPermissions': canManageMemberPermissions,
        'canManageOtherIncome': canManageOtherIncome,
      };

  factory FamilyPermissions.fromJson(Map<String, dynamic> json) {
    bool flag(String key) => json[key] as bool? ?? false;
    return FamilyPermissions(
      canViewSalaryPlan: flag('canViewSalaryPlan'),
      canEditSalaryPlan: flag('canEditSalaryPlan'),
      canManageExpenses: flag('canManageExpenses'),
      canManageRecurringDefaults: flag('canManageRecurringDefaults'),
      canApproveRequests: flag('canApproveRequests'),
      canViewRequests: flag('canViewRequests'),
      canSubmitRequests: flag('canSubmitRequests'),
      canUseSmartScan: flag('canUseSmartScan'),
      canViewInventory: flag('canViewInventory'),
      canManageInventory: flag('canManageInventory'),
      canSchedulePurchases: flag('canSchedulePurchases'),
      canManageMemberPermissions: flag('canManageMemberPermissions'),
      canManageOtherIncome: flag('canManageOtherIncome'),
    );
  }
}

class HouseholdMember {
  const HouseholdMember({
    required this.id,
    required this.name,
    required this.role,
    required this.permissions,
    this.householdId = 'household-demo',
    this.pinDigest = '',
  });

  final String id;
  final String name;
  final AppRole role;
  final FamilyPermissions permissions;
  final String householdId;

  /// One-way PIN digest. The PIN itself is never stored.
  final String pinDigest;

  HouseholdMember copyWith({
    FamilyPermissions? permissions,
    String? pinDigest,
    String? householdId,
  }) {
    return HouseholdMember(
      id: id,
      name: name,
      role: role,
      permissions: permissions ?? this.permissions,
      householdId: householdId ?? this.householdId,
      pinDigest: pinDigest ?? this.pinDigest,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'role': role.toJson(),
        'permissions': permissions.toJson(),
        'householdId': householdId,
        'pinDigest': pinDigest,
      };

  factory HouseholdMember.fromJson(Map<String, dynamic> json) {
    return HouseholdMember(
      id: json['id'] as String,
      name: json['name'] as String,
      role: AppRole.fromJson(json['role']),
      permissions: FamilyPermissions.fromJson(
        json['permissions'] as Map<String, dynamic>,
      ),
      householdId: json['householdId'] as String? ?? 'household-demo',
      pinDigest: json['pinDigest'] as String? ?? '',
    );
  }
}

class AppSession {
  const AppSession({required this.member});

  final HouseholdMember member;

  AppRole get role => member.role;

  FamilyPermissions get permissions => member.permissions;

  AppSession copyWith({HouseholdMember? member}) {
    return AppSession(member: member ?? this.member);
  }
}
