import 'package:day_one_budget/app/router/back_policy.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// One back handler for the current route.
///
/// Root screens ask for a second press before leaving the app.
/// Inner screens pop the GoRouter stack, or move to their parent route
/// when that stack is empty.
class BackNavigation extends ConsumerStatefulWidget {
  const BackNavigation({
    required this.child,
    this.now,
    this.shell = false,
    super.key,
  });

  final Widget child;
  final DateTime Function()? now;

  /// The shell route sits above the tab navigator. It must not pop itself,
  /// or a root back would leave the dashboard for an earlier gate.
  final bool shell;

  @override
  ConsumerState<BackNavigation> createState() => _BackNavigationState();
}

class _BackNavigationState extends ConsumerState<BackNavigation> {
  DateTime? _armedAt;
  String? _location;

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  void _onBack(BackDecision decision) {
    switch (decision.kind) {
      case BackKind.pop:
        return;
      case BackKind.go:
        context.go(decision.parent!);
        return;
      case BackKind.confirmExit:
        final now = _now();
        final armed = _armedAt;
        if (armed != null &&
            now.difference(armed) <= const Duration(seconds: 2)) {
          _armedAt = null;
          SystemNavigator.pop();
          return;
        }
        _armedAt = now;
        final messenger = ScaffoldMessenger.maybeOf(context);
        messenger
          ?..clearSnackBars()
          ..showSnackBar(
            SnackBar(content: Text(ref.read(stringsProvider).pressBackAgain)),
          );
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    if (_location != location) {
      _location = location;
      _armedAt = null;
    }
    final decision = BackPolicy.decide(
      location: location,
      canPop: widget.shell ? false : GoRouter.of(context).canPop(),
    );
    return PopScope(
      canPop: decision.allowSystemPop,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          _armedAt = null;
          return;
        }
        final current = decision;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _onBack(current);
        });
      },
      child: widget.child,
    );
  }
}
