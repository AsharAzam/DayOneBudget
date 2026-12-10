import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/app_router.dart';
import 'package:day_one_budget/app/router/route_guard.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/domain/auth_models.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

AppSession _session(AppRole role, FamilyPermissions permissions) {
  return AppSession(
    member: HouseholdMember(
      id: 'person',
      name: 'Sample',
      role: role,
      permissions: permissions,
    ),
  );
}

void main() {
  test('signed-out people stay on the welcome screen', () {
    expect(RouteGuard.redirect(session: null, location: RoutePaths.home),
        RoutePaths.welcome);
    expect(RouteGuard.redirect(session: null, location: RoutePaths.welcome),
        isNull);
  });

  test('signed-in people leave the welcome screen', () {
    final session = _session(AppRole.earner, FamilyPermissions.earnerAdmin);
    expect(RouteGuard.redirect(session: session, location: RoutePaths.welcome),
        RoutePaths.home);
  });

  test('approval stays with an authorized earner', () {
    final member =
        _session(AppRole.householdMember, FamilyPermissions.earnerAdmin);
    final planner = _session(AppRole.earner, FamilyPermissions.earnerPlanner);
    final approver = _session(AppRole.earner, FamilyPermissions.earnerAdmin);
    expect(RouteGuard.canAccess(member, RoutePaths.approvals), isFalse);
    expect(RouteGuard.canAccess(planner, RoutePaths.approvals), isFalse);
    expect(RouteGuard.canAccess(approver, RoutePaths.approvals), isTrue);
    expect(
      RouteGuard.redirect(session: member, location: RoutePaths.approvals),
      RoutePaths.home,
    );
  });

  test('salary, scan, and requests follow configurable permissions', () {
    final limited =
        _session(AppRole.householdMember, FamilyPermissions.householdLimited);
    expect(RouteGuard.canAccess(limited, RoutePaths.salary), isFalse);
    expect(RouteGuard.canAccess(limited, RoutePaths.scan), isFalse);
    expect(RouteGuard.canAccess(limited, RoutePaths.requests), isTrue);
    expect(RouteGuard.canAccess(limited, RoutePaths.requestNew), isTrue);
    expect(RouteGuard.canAccess(limited, RoutePaths.schedule), isFalse);

    final standard =
        _session(AppRole.householdMember, FamilyPermissions.householdStandard);
    expect(RouteGuard.canAccess(standard, '${RoutePaths.scan}/review'), isTrue);
  });

  test('account setup stays ahead of member selection', () {
    const unverified = AuthState(
      status: AuthStatus.signedIn,
      user: UserSession(
        id: 'user',
        fullName: 'Sana Khan',
        email: 'sana@example.com',
        emailVerified: false,
      ),
    );
    expect(
      RouteGuard.redirect(
        session: null,
        account: unverified,
        location: RoutePaths.home,
      ),
      RoutePaths.verifyEmail,
    );

    const noFamily = AuthState(
      status: AuthStatus.signedIn,
      user: UserSession(
        id: 'user',
        fullName: 'Sana Khan',
        email: 'sana@example.com',
        emailVerified: true,
      ),
    );
    expect(
      RouteGuard.redirect(
        session: null,
        account: noFamily,
        location: RoutePaths.home,
      ),
      RoutePaths.familySetup,
    );

    const ready = AuthState(
      status: AuthStatus.signedIn,
      user: UserSession(
        id: 'user',
        fullName: 'Amina Qureshi',
        email: 'amina@northhouse.app',
        emailVerified: true,
      ),
      family: FamilySession(
        householdId: 'household-demo',
        name: 'North House',
        inviteCode: 'NORTH7',
      ),
    );
    expect(
      RouteGuard.redirect(
        session: null,
        account: ready,
        location: RoutePaths.home,
      ),
      RoutePaths.continueAs,
    );
    expect(
      RouteGuard.redirect(
        session: null,
        account: ready,
        location: '${RoutePaths.continueAs}/amina',
      ),
      isNull,
    );
  });

  test('one router serves both household experiences', () {
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
      ],
    );
    addTearDown(container.dispose);
    final router = container.read(routerProvider);
    expect(router.routeInformationProvider, isNotNull);
  });
}
