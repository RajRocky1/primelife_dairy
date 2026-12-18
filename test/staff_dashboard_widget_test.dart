import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:primelife_dairy/features/authentication/models/app_user.dart';
import 'package:primelife_dairy/features/staff/data/staff_access_repository.dart';
import 'package:primelife_dairy/features/staff/presentation/staff_dashboard.dart';

const staffUser = AppUser(
  id: 'staff-user',
  fullName: 'Test Staff',
  role: UserRole.staff,
  isActive: true,
);

class FakeStaffAccessRepository implements StaffAccessRepository {
  StaffAccessSnapshot? access = const StaffAccessSnapshot(
    userId: 'staff-user',
    fullName: 'Test Staff',
    permissions: {
      'business.read': 'View business settings',
      'deliveries.record': 'Record daily deliveries',
    },
    businessSettings: StaffBusinessSettings(
      businessName: 'PrimeLife Dairy',
      defaultPricePerLitre: 50,
      quantityIncrement: 0.25,
      deliveryShifts: 'both',
      milkType: 'cow',
    ),
  );

  bool fail = false;

  @override
  Future<StaffAccessSnapshot?> loadAccess(String expectedUserId) async {
    if (fail) throw const StaffAccessFailure('Permission check failed.');
    return access;
  }
}

void main() {
  Future<void> mount(
    WidgetTester tester,
    FakeStaffAccessRepository repository,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        home: StaffDashboard(
          user: staffUser,
          repository: repository,
          onSignOut: () async {},
          signingOut: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
  }

  testWidgets(
    'Staff sees only permitted modules and authorized business settings',
    (tester) async {
      final repository = FakeStaffAccessRepository();
      await mount(tester, repository);

      final business = find.byKey(const Key('staffModule-business'));
      expect(business, findsOneWidget);
      expect(find.byKey(const Key('staffModule-deliveries')), findsOneWidget);
      expect(find.byKey(const Key('staffModule-customers')), findsNothing);
      expect(find.byKey(const Key('staffModule-payments')), findsNothing);
      expect(find.text('Staff and permissions'), findsNothing);

      await tester.ensureVisible(business);
      await tester.tap(business);
      await tester.pumpAndSettle();
      expect(find.text('₹50.00'), findsOneWidget);

      await unmount(tester);
    },
  );

  testWidgets('Refreshing a revoked permission closes its module', (
    tester,
  ) async {
    final repository = FakeStaffAccessRepository();
    await mount(tester, repository);

    final business = find.byKey(const Key('staffModule-business'));
    await tester.ensureVisible(business);
    await tester.tap(business);
    await tester.pumpAndSettle();

    repository.access = const StaffAccessSnapshot(
      userId: 'staff-user',
      fullName: 'Test Staff',
      permissions: {'deliveries.record': 'Record daily deliveries'},
    );
    await tester.tap(find.byKey(const Key('staffRefreshAccess')));
    await tester.pumpAndSettle();

    expect(find.text('₹50.00'), findsNothing);
    expect(find.byKey(const Key('staffModule-business')), findsNothing);
    expect(find.byKey(const Key('staffModule-deliveries')), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('A staff member with zero grants sees no module shortcuts', (
    tester,
  ) async {
    final repository = FakeStaffAccessRepository();
    repository.access = const StaffAccessSnapshot(
      userId: 'staff-user',
      fullName: 'Test Staff',
      permissions: {},
    );

    await mount(tester, repository);
    expect(find.text('No modules assigned'), findsOneWidget);
    expect(find.byKey(const Key('staffModule-business')), findsNothing);
    expect(find.byKey(const Key('staffModule-deliveries')), findsNothing);

    await unmount(tester);
  });

  testWidgets('A failed permission refresh hides stale modules', (
    tester,
  ) async {
    final repository = FakeStaffAccessRepository();
    await mount(tester, repository);
    repository.fail = true;

    await tester.tap(find.byKey(const Key('staffRefreshAccess')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('staffModule-business')), findsNothing);
    expect(find.byKey(const Key('staffModule-deliveries')), findsNothing);
    expect(find.text('Retry permission check'), findsOneWidget);
    expect(find.byKey(const Key('staffSignOutButton')), findsOneWidget);

    await unmount(tester);
  });

  testWidgets(
    'Periodic verification hides modules for a deactivated staff account',
    (tester) async {
      final repository = FakeStaffAccessRepository();
      await mount(tester, repository);
      repository.access = null;

      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('staffModule-deliveries')), findsNothing);
      expect(find.text('Retry permission check'), findsOneWidget);
      expect(find.byKey(const Key('staffSignOutButton')), findsOneWidget);

      await unmount(tester);
    },
  );
}
