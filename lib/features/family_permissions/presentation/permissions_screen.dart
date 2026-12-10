import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/family_permissions/presentation/permissions_controller.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PermissionsScreen extends ConsumerWidget {
  const PermissionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final members = ref.watch(permissionsControllerProvider);
    return Scaffold(
      appBar: AppBar(title: Text(strings.permissions)),
      body: members.when(
        loading: () => LoadingView(message: strings.loading),
        error: (error, _) => ErrorState(
          title: strings.errorTitle,
          message: error.toString(),
          retryLabel: strings.retry,
          onRetry: () => ref.invalidate(permissionsControllerProvider),
        ),
        data: (items) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            InfoBanner(message: strings.permissionsHelp),
            const SizedBox(height: 16),
            for (final member in items) ...[
              _MemberAccess(member: member),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}

class _MemberAccess extends ConsumerWidget {
  const _MemberAccess({required this.member});

  final HouseholdMember member;

  Future<void> _update(WidgetRef ref, BuildContext context,
      FamilyPermissions permissions) async {
    try {
      await ref
          .read(permissionsControllerProvider.notifier)
          .save(member.id, permissions);
    } on AppException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final permissions = member.permissions;
    final earner = member.role == AppRole.earner;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(member.name, style: Theme.of(context).textTheme.titleMedium),
          Text(strings.roleLabel(member.role),
              style: const TextStyle(color: AppColors.emeraldDark)),
          const SizedBox(height: 8),
          _Toggle(
            title: strings.viewSalary,
            value: permissions.canViewSalaryPlan,
            onChanged: (value) => _update(
                ref, context, permissions.copyWith(canViewSalaryPlan: value)),
          ),
          _Toggle(
            title: strings.editSalary,
            value: permissions.canEditSalaryPlan,
            onChanged: (value) => _update(
                ref, context, permissions.copyWith(canEditSalaryPlan: value)),
          ),
          _Toggle(
            title: strings.manageExpenses,
            value: permissions.canManageExpenses,
            onChanged: (value) => _update(
                ref, context, permissions.copyWith(canManageExpenses: value)),
          ),
          _Toggle(
            title: strings.manageOtherIncome,
            value: permissions.canManageOtherIncome,
            onChanged: (value) => _update(ref, context,
                permissions.copyWith(canManageOtherIncome: value)),
          ),
          _Toggle(
            title: strings.manageRecurring,
            value: permissions.canManageRecurringDefaults,
            onChanged: (value) => _update(ref, context,
                permissions.copyWith(canManageRecurringDefaults: value)),
          ),
          _Toggle(
            title: strings.approveRequests,
            value: earner && permissions.canApproveRequests,
            subtitle: earner ? null : strings.approvalEarnerOnly,
            onChanged: earner
                ? (value) => _update(ref, context,
                    permissions.copyWith(canApproveRequests: value))
                : null,
          ),
          _Toggle(
            title: strings.viewRequests,
            value: permissions.canViewRequests,
            onChanged: (value) => _update(
                ref, context, permissions.copyWith(canViewRequests: value)),
          ),
          _Toggle(
            title: strings.submitRequests,
            value: permissions.canSubmitRequests,
            onChanged: (value) => _update(
                ref, context, permissions.copyWith(canSubmitRequests: value)),
          ),
          _Toggle(
            title: strings.useScan,
            value: permissions.canUseSmartScan,
            onChanged: (value) => _update(
                ref, context, permissions.copyWith(canUseSmartScan: value)),
          ),
          _Toggle(
            title: strings.viewInventory,
            value: permissions.canViewInventory,
            onChanged: (value) => _update(
                ref, context, permissions.copyWith(canViewInventory: value)),
          ),
          _Toggle(
            title: strings.manageInventory,
            value: permissions.canManageInventory,
            onChanged: (value) => _update(
                ref, context, permissions.copyWith(canManageInventory: value)),
          ),
          _Toggle(
            title: strings.schedulePurchases,
            value: permissions.canSchedulePurchases,
            onChanged: (value) => _update(ref, context,
                permissions.copyWith(canSchedulePurchases: value)),
          ),
          _Toggle(
            title: strings.managePermissions,
            value: permissions.canManageMemberPermissions,
            onChanged: (value) => _update(ref, context,
                permissions.copyWith(canManageMemberPermissions: value)),
          ),
        ],
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      value: value,
      onChanged: onChanged,
    );
  }
}
