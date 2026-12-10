import 'package:day_one_budget/app/router/back_policy.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/features/approvals/presentation/approvals_controller.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/auth/presentation/auth_controller.dart';
import 'package:day_one_budget/features/salary_planner/presentation/theme_controller.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class ShellTab {
  const ShellTab({required this.label, required this.icon, required this.path});

  final String label;
  final IconData icon;
  final String path;
}

class AppShell extends ConsumerWidget {
  const AppShell({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final session = ref.watch(sessionControllerProvider);
    final pending = ref.watch(pendingApprovalCountProvider);
    final location = GoRouterState.of(context).matchedLocation;
    final tabs = _tabs(strings, session);
    var selected = tabs.length - 1;
    for (var index = 0; index < tabs.length; index++) {
      final path = tabs[index].path;
      if (location == path || location.startsWith('$path/')) {
        selected = index;
        break;
      }
    }
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selected,
        onDestinationSelected: (index) => context.go(tabs[index].path),
        destinations: [
          for (final tab in tabs)
            NavigationDestination(
              icon: tab.path == RoutePaths.approvals
                  ? Badge(
                      isLabelVisible: pending > 0,
                      label: Text('$pending'),
                      child: Icon(tab.icon),
                    )
                  : Icon(tab.icon),
              label: tab.label,
            ),
        ],
      ),
    );
  }

  List<ShellTab> _tabs(AppStrings strings, AppSession? session) {
    final items = <ShellTab>[
      ShellTab(
          label: strings.home, icon: Icons.home_rounded, path: RoutePaths.home),
    ];
    void add(ShellTab tab) {
      if (items.length < 4) items.add(tab);
    }

    if (session != null) {
      final permissions = session.permissions;
      if (permissions.canViewSalaryPlan) {
        add(ShellTab(
            label: strings.plan,
            icon: Icons.account_balance_wallet_outlined,
            path: RoutePaths.salary));
      }
      if (PermissionPolicy.canDecide(session)) {
        add(ShellTab(
            label: strings.approvals,
            icon: Icons.fact_check_outlined,
            path: RoutePaths.approvals));
      }
      if (permissions.canViewRequests) {
        add(ShellTab(
            label: strings.requests,
            icon: Icons.shopping_bag_outlined,
            path: RoutePaths.requests));
      }
      if (permissions.canUseSmartScan) {
        add(ShellTab(
            label: strings.scan,
            icon: Icons.document_scanner_outlined,
            path: RoutePaths.scan));
      }
      if (permissions.canViewInventory) {
        add(ShellTab(
            label: strings.inventory,
            icon: Icons.inventory_2_outlined,
            path: RoutePaths.inventory));
      }
    }
    items.add(ShellTab(
        label: strings.more,
        icon: Icons.grid_view_rounded,
        path: RoutePaths.more));
    return items;
  }
}

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final session = ref.watch(sessionControllerProvider);
    final permissions = session?.permissions;
    final tiles = <_MoreTile>[
      if (permissions?.canUseSmartScan ?? false)
        _MoreTile(
            strings.scan, Icons.document_scanner_outlined, RoutePaths.scan),
      if (permissions?.canViewInventory ?? false)
        _MoreTile(strings.inventory, Icons.inventory_2_outlined,
            RoutePaths.inventory),
      if (permissions?.canSchedulePurchases ?? false)
        _MoreTile(
            strings.schedule, Icons.event_note_outlined, RoutePaths.schedule),
      _MoreTile(strings.notifications, Icons.notifications_none_rounded,
          RoutePaths.notifications),
      _MoreTile(
          strings.assistant, Icons.auto_awesome_outlined, RoutePaths.assistant),
      _MoreTile(
          strings.languageTitle, Icons.translate_rounded, RoutePaths.language),
      _MoreTile(
          strings.backupTitle, Icons.folder_copy_outlined, RoutePaths.backup),
      _MoreTile(
          strings.licensesTitle, Icons.gavel_outlined, RoutePaths.licenses),
      if ((permissions?.canViewSalaryPlan ?? false) ||
          (permissions?.canManageExpenses ?? false))
        _MoreTile(strings.purchaseHistory, Icons.shopping_bag_outlined,
            RoutePaths.purchaseHistory),
      if ((permissions?.canViewSalaryPlan ?? false) ||
          (permissions?.canManageExpenses ?? false))
        _MoreTile(strings.expenseHistory, Icons.receipt_long_outlined,
            RoutePaths.expenseHistory),
      if ((permissions?.canViewSalaryPlan ?? false) ||
          (permissions?.canManageExpenses ?? false))
        _MoreTile(strings.recurringExpenses, Icons.event_repeat_outlined,
            RoutePaths.recurringExpenses),
      if (permissions?.canViewSalaryPlan ?? false)
        _MoreTile(strings.earnerCycles, Icons.calendar_month_outlined,
            RoutePaths.earnerCycles),
      if ((permissions?.canViewSalaryPlan ?? false) ||
          (permissions?.canManageOtherIncome ?? false))
        _MoreTile(strings.otherIncome, Icons.savings_outlined,
            RoutePaths.otherIncome),
      if (permissions?.canViewSalaryPlan ?? false)
        _MoreTile(strings.reports, Icons.insights_outlined, RoutePaths.reports),
      if (permissions?.canViewSalaryPlan ?? false)
        _MoreTile(strings.salarySettings, Icons.payments_outlined,
            RoutePaths.salarySettings),
      if (permissions?.canManageMemberPermissions ?? false)
        _MoreTile(strings.permissions, Icons.admin_panel_settings_outlined,
            RoutePaths.permissions),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(strings.more)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Text(strings.moreSubtitle,
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          for (final tile in tiles) ...[
            _MoreRow(
              tile: tile,
              onTap: () {
                if (BackPolicy.shellRoots.contains(tile.path)) {
                  context.go(tile.path);
                } else {
                  context.push(tile.path);
                }
              },
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
          SwitchListTile(
            key: const Key('theme-toggle'),
            contentPadding: EdgeInsets.zero,
            title: Text(strings.darkTheme),
            value: ref.watch(themeModeControllerProvider).asData?.value ==
                ThemeMode.dark,
            onChanged: (enabled) {
              ref.read(themeModeControllerProvider.notifier).use(
                    enabled ? ThemeMode.dark : ThemeMode.light,
                  );
            },
          ),
          OutlinedButton.icon(
            onPressed: () =>
                ref.read(sessionControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.switch_account_outlined),
            label: Text(strings.switchMember),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () async {
              await ref.read(sessionControllerProvider.notifier).signOut();
              await ref.read(authControllerProvider.notifier).signOut();
            },
            child: Text(strings.signOutAccount,
                style: const TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
  }
}

class _MoreTile {
  const _MoreTile(this.label, this.icon, this.path);
  final String label;
  final IconData icon;
  final String path;
}

class _MoreRow extends StatelessWidget {
  const _MoreRow({required this.tile, required this.onTap});

  final _MoreTile tile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.line),
      ),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        leading: Icon(tile.icon, color: AppColors.navy),
        title: Text(tile.label),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}
