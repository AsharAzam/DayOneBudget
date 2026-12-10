import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

enum PriorityKind { low, normal, high, urgent }

class PriorityBadge extends StatelessWidget {
  const PriorityBadge({required this.kind, required this.label, super.key});

  final PriorityKind kind;
  final String label;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (kind) {
      PriorityKind.low => (AppColors.background, AppColors.muted),
      PriorityKind.normal => (AppColors.infoTint, AppColors.info),
      PriorityKind.high => (AppColors.warningTint, AppColors.warning),
      PriorityKind.urgent => (AppColors.dangerTint, AppColors.danger),
    };
    return _Pill(label: label, background: background, foreground: foreground);
  }
}

enum RequestStatusKind { pending, approved, deferred, rejected }

class RequestStatusBadge extends StatelessWidget {
  const RequestStatusBadge(
      {required this.kind, required this.label, super.key});

  final RequestStatusKind kind;
  final String label;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (kind) {
      RequestStatusKind.pending => (AppColors.warningTint, AppColors.warning),
      RequestStatusKind.approved => (
          AppColors.emeraldTint,
          AppColors.emeraldDark
        ),
      RequestStatusKind.deferred => (AppColors.infoTint, AppColors.info),
      RequestStatusKind.rejected => (AppColors.dangerTint, AppColors.danger),
    };
    return _Pill(label: label, background: background, foreground: foreground);
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
            color: foreground, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}
