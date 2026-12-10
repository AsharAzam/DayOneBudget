import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/core/widgets/secondary_button.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/approvals/domain/approval_action.dart';
import 'package:day_one_budget/features/approvals/presentation/approvals_controller.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/household_requests/presentation/request_facts.dart';
import 'package:day_one_budget/features/household_requests/presentation/request_status_timeline.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class ApprovalDetailScreen extends ConsumerStatefulWidget {
  const ApprovalDetailScreen({required this.requestId, super.key});

  final String requestId;

  static const approveKey = Key('approval-approve');
  static const deferKey = Key('approval-defer');
  static const rejectKey = Key('approval-reject');
  static const confirmDeferKey = Key('approval-confirm-defer');
  static const confirmRejectKey = Key('approval-confirm-reject');
  static const reasonKey = Key('approval-reason');

  @override
  ConsumerState<ApprovalDetailScreen> createState() =>
      _ApprovalDetailScreenState();
}

class _ApprovalDetailScreenState extends ConsumerState<ApprovalDetailScreen> {
  final _reason = TextEditingController();
  ApprovalAction? _action;
  String? _cycleId;
  String? _error;
  var _saving = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _approve() async {
    final strings = ref.read(stringsProvider);
    final confirmed = await ConfirmationDialog.show(
      context,
      title: strings.decisionApproveTitle,
      message: strings.decisionApproveBody,
      confirmLabel: strings.approve,
      cancelLabel: strings.cancel,
    );
    if (!confirmed || !mounted) return;
    await _submit(ApprovalAction.approve, note: '');
  }

  Future<void> _submit(ApprovalAction action, {String? note, DateTime? cycleStart}) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(approvalsControllerProvider.notifier).decide(
            requestId: widget.requestId,
            action: action,
            note: note ?? _reason.text,
            targetCycleStart: cycleStart,
          );
      if (mounted) {
        setState(() {
          _action = null;
          _reason.clear();
        });
      }
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmDefer(List<SalaryCycle> cycles) async {
    final strings = ref.read(stringsProvider);
    if (_reason.text.trim().isEmpty) {
      setState(() => _error = strings.deferReasonRequired);
      return;
    }
    final selected = cycles.where((cycle) => cycle.id == _cycleId);
    if (selected.isEmpty) {
      setState(() => _error = strings.cycleRequired);
      return;
    }
    await _submit(
      ApprovalAction.defer,
      cycleStart: selected.first.start,
    );
  }

  Future<void> _confirmReject() async {
    final strings = ref.read(stringsProvider);
    if (_reason.text.trim().isEmpty) {
      setState(() => _error = strings.reasonRequired);
      return;
    }
    await _submit(ApprovalAction.reject);
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final session = ref.watch(sessionControllerProvider);
    final canDecide = session != null && PermissionPolicy.canDecide(session);
    final approvals = ref.watch(approvalsControllerProvider);
    final history = ref.watch(approvalHistoryProvider);
    final cycles = ref.watch(targetCyclesProvider);
    return Scaffold(
      appBar: AppBar(title: Text(strings.inboxTitle)),
      body: approvals.when(
        loading: () => LoadingView(message: strings.loading),
        error: (error, _) => ErrorState(
          title: strings.errorTitle,
          message: '$error',
          retryLabel: strings.retry,
          onRetry: () => ref.invalidate(approvalsControllerProvider),
        ),
        data: (items) {
          final matches = items.where((request) => request.id == widget.requestId);
          if (matches.isEmpty) {
            return EmptyState(
              title: strings.emptyApprovals,
              message: strings.emptyApprovalsBody,
            );
          }
          final request = matches.first;
          final events = history.valueOrNull
                  ?.where((event) => event.requestId == request.id)
                  .toList() ??
              const [];
          final open = request.status.isOpen && canDecide;
          return ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              20,
              8,
              20,
              28 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            children: [
              RequestFacts(request: request, strings: strings),
              const SizedBox(height: 12),
              if (request.status == RequestStatus.approved)
                InfoBanner(message: strings.allocationNote),
              if (request.status == RequestStatus.deferred)
                InfoBanner(message: strings.carryForwardNote),
              if (request.status == RequestStatus.rejected)
                InfoBanner(message: strings.rejectedKept),
              const SizedBox(height: 16),
              RequestStatusTimeline(
                request: request,
                events: events,
                strings: strings,
              ),
              if (_action == ApprovalAction.defer) ...[
                const SizedBox(height: 8),
                Text(strings.targetCycle, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                cycles.when(
                  loading: () => const SizedBox(
                    height: 72,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (error, _) => Text('$error'),
                  data: (options) => RadioGroup<String>(
                    groupValue: _cycleId,
                    onChanged: (value) => setState(() => _cycleId = value),
                    child: Column(
                      children: [
                        for (final cycle in options)
                          RadioListTile<String>(
                            key: Key('target-cycle-${cycle.id}'),
                            value: cycle.id,
                            title: Text(_cycleLabel(cycle)),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              if (_action == ApprovalAction.defer || _action == ApprovalAction.reject) ...[
                const SizedBox(height: 8),
                KeyedSubtree(
                  key: ApprovalDetailScreen.reasonKey,
                  child: AppTextField(
                    controller: _reason,
                    label: _action == ApprovalAction.reject
                        ? strings.rejectionReason
                        : strings.deferReason,
                    maxLines: 3,
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: AppColors.danger)),
              ],
              if (open) ...[
                const SizedBox(height: 16),
                if (_action == null) ...[
                  PrimaryButton(
                    key: ApprovalDetailScreen.approveKey,
                    label: strings.approve,
                    loading: _saving,
                    onPressed: _saving ? null : _approve,
                  ),
                  const SizedBox(height: 8),
                  SecondaryButton(
                    key: ApprovalDetailScreen.deferKey,
                    label: strings.defer,
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                              _action = ApprovalAction.defer;
                              _error = null;
                            }),
                  ),
                  const SizedBox(height: 8),
                  SecondaryButton(
                    key: ApprovalDetailScreen.rejectKey,
                    label: strings.reject,
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                              _action = ApprovalAction.reject;
                              _error = null;
                            }),
                  ),
                ] else ...[
                  PrimaryButton(
                    key: _action == ApprovalAction.reject
                        ? ApprovalDetailScreen.confirmRejectKey
                        : ApprovalDetailScreen.confirmDeferKey,
                    label: _action == ApprovalAction.reject
                        ? strings.confirmReject
                        : strings.confirmDefer,
                    loading: _saving,
                    destructive: _action == ApprovalAction.reject,
                    onPressed: _saving
                        ? null
                        : () {
                            final options = cycles.valueOrNull ?? const <SalaryCycle>[];
                            if (_action == ApprovalAction.reject) {
                              _confirmReject();
                            } else {
                              _confirmDefer(options);
                            }
                          },
                  ),
                  const SizedBox(height: 8),
                  SecondaryButton(
                    label: strings.cancel,
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                              _action = null;
                              _error = null;
                            }),
                  ),
                ],
              ],
            ],
          );
        },
      ),
    );
  }

  String _cycleLabel(SalaryCycle cycle) {
    final end = cycle.end.subtract(const Duration(days: 1));
    return '${formatDayMonth(cycle.start)} – ${formatDayMonth(end)}';
  }
}
