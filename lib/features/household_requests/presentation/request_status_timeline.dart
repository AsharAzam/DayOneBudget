import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/features/approvals/domain/approval_action.dart';
import 'package:day_one_budget/features/approvals/domain/approval_record.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:material_ui/material_ui.dart';

class RequestStatusTimeline extends StatelessWidget {
  const RequestStatusTimeline({
    required this.request,
    required this.events,
    required this.strings,
    super.key,
  });

  final PurchaseRequest request;
  final List<ApprovalEvent> events;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final steps = [
      _Step(
        title: strings.submittedStep,
        detail: request.requesterName,
        when: request.createdAt,
        color: AppColors.navySoft,
      ),
      for (final event in events)
        _Step(
          title: _title(strings, event.action),
          detail: _detail(event),
          when: event.createdAt,
          color: _color(event.action),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(strings.statusTimeline, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        for (var index = 0; index < steps.length; index++)
          _TimelineRow(step: steps[index], last: index == steps.length - 1),
      ],
    );
  }

  String _title(AppStrings strings, ApprovalAction action) {
    return switch (action) {
      ApprovalAction.approve => strings.approve,
      ApprovalAction.defer => strings.defer,
      ApprovalAction.reject => strings.reject,
    };
  }

  String _detail(ApprovalEvent event) {
    final reason = event.reason.trim();
    final cycle = event.targetCycleId;
    final who = event.actorName;
    if (cycle != null && reason.isNotEmpty) return '$who · $cycle · $reason';
    if (reason.isNotEmpty) return '$who · $reason';
    return who;
  }

  Color _color(ApprovalAction action) {
    return switch (action) {
      ApprovalAction.approve => AppColors.emerald,
      ApprovalAction.defer => AppColors.info,
      ApprovalAction.reject => AppColors.danger,
    };
  }
}

class _Step {
  const _Step({
    required this.title,
    required this.detail,
    required this.when,
    required this.color,
  });

  final String title;
  final String detail;
  final DateTime when;
  final Color color;
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.step, required this.last});

  final _Step step;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: step.color,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(width: 2, color: AppColors.line),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(step.title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(step.detail, style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 2),
                  Text(
                    formatDayMonthYear(step.when),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
