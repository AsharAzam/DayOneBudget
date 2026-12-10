import 'package:day_one_budget/app/router/route_paths.dart';

/// Where Android back should go without leaving an authorized screen.
enum BackKind { pop, go, confirmExit }

class BackDecision {
  const BackDecision.pop()
      : kind = BackKind.pop,
        parent = null;

  const BackDecision.go(this.parent) : kind = BackKind.go;

  const BackDecision.confirmExit()
      : kind = BackKind.confirmExit,
        parent = null;

  final BackKind kind;
  final String? parent;

  bool get allowSystemPop => kind == BackKind.pop;
}

/// Pure back rules shared by the shell, auth gates, and tests.
abstract final class BackPolicy {
  static const shellRoots = <String>{
    RoutePaths.home,
    RoutePaths.salary,
    RoutePaths.approvals,
    RoutePaths.requests,
    RoutePaths.inventory,
    RoutePaths.scan,
    RoutePaths.more,
  };

  static const exitRoots = <String>{
    RoutePaths.splash,
    RoutePaths.welcome,
    RoutePaths.verifyEmail,
    RoutePaths.familySetup,
    RoutePaths.salarySetup,
    RoutePaths.inviteFamily,
    RoutePaths.continueAs,
    ...shellRoots,
  };

  static BackDecision decide({
    required String location,
    required bool canPop,
  }) {
    if (exitRoots.contains(location)) {
      return const BackDecision.confirmExit();
    }
    if (canPop) return const BackDecision.pop();
    final parent = _parent(location);
    if (parent != null) return BackDecision.go(parent);
    return const BackDecision.confirmExit();
  }

  static String? _parent(String location) {
    if (location == RoutePaths.signIn || location == RoutePaths.signUp) {
      return RoutePaths.welcome;
    }
    if (location == RoutePaths.forgotPassword) return RoutePaths.signIn;
    if (location == RoutePaths.createFamily ||
        location == RoutePaths.joinFamily) {
      return RoutePaths.familySetup;
    }
    if (location.startsWith('${RoutePaths.continueAs}/')) {
      return RoutePaths.continueAs;
    }
    if (location.startsWith('${RoutePaths.salary}/')) {
      return RoutePaths.salary;
    }
    if (location.startsWith('${RoutePaths.approvals}/')) {
      return RoutePaths.approvals;
    }
    if (location.startsWith('${RoutePaths.requests}/')) {
      return RoutePaths.requests;
    }
    if (location.startsWith('${RoutePaths.scan}/')) return RoutePaths.scan;
    if (location == RoutePaths.salarySettings) return RoutePaths.more;
    if (location == RoutePaths.recurringExpenses) return RoutePaths.more;
    if (location.startsWith('${RoutePaths.recurringExpenses}/')) {
      return RoutePaths.recurringExpenses;
    }
    if (location == RoutePaths.schedule ||
        location == RoutePaths.notifications ||
        location == RoutePaths.assistant ||
        location == RoutePaths.language ||
        location == RoutePaths.permissions) {
      return RoutePaths.more;
    }
    return null;
  }
}
