import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:primelife_dairy/features/staff/data/staff_repository.dart';
import 'package:primelife_dairy/features/staff/presentation/staff_management_page.dart';

class FakeStaffRepository implements StaffRepository {
  final staff = <StaffRecord>[
    const StaffRecord(
      userId: 'staff-1',
      fullName: 'Sample Staff',
      email: 'staff@example.com',
      isActive: true,
      updatedAt: '2026-12-18T00:00:00Z',
      permissions: {'customers.read'},
    ),
  ];

  @override
  Future<StaffDirectory> loadDirectory() async => StaffDirectory(
    staff: List.of(staff),
    catalog: const [
      StaffPermission(code: 'customers.read', label: 'View customers'),
      StaffPermission(
        code: 'deliveries.record',
        label: 'Record daily deliveries',
      ),
    ],
  );

  @override
  Future<void> createStaff({
    required String fullName,
    required String email,
    required String password,
    required Set<String> permissions,
  }) async {
    staff.add(
      StaffRecord(
        userId: 'staff-2',
        fullName: fullName,
        email: email,
        isActive: true,
        updatedAt: '2026-12-18T00:00:00Z',
        permissions: Set.of(permissions),
      ),
    );
  }

  @override
  Future<void> updateStaff({
    required StaffRecord record,
    required String fullName,
    required bool isActive,
    required Set<String> permissions,
  }) async {
    final index = staff.indexWhere((r) => r.userId == record.userId);
    staff[index] = StaffRecord(
      userId: record.userId,
      fullName: fullName,
      email: record.email,
      isActive: isActive,
      updatedAt: record.updatedAt,
      permissions: Set.of(permissions),
    );
  }
}

void main() {
  Future<void> mount(
    WidgetTester tester,
    FakeStaffRepository repository,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StaffManagementPage(
            repository: repository,
            onBusyChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Owner can see staff and search the directory', (tester) async {
    final repository = FakeStaffRepository();
    await mount(tester, repository);

    expect(find.text('Sample Staff'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'no matching person');
    await tester.pumpAndSettle();
    expect(find.text('No matching staff'), findsOneWidget);
  });

  testWidgets('Staff permission editing persists through the repository', (
    tester,
  ) async {
    final repository = FakeStaffRepository();
    await mount(tester, repository);

    await tester.tap(find.text('Sample Staff'));
    await tester.pumpAndSettle();

    final permission = find.byKey(
      const Key('staffPermission-deliveries.record'),
    );
    await tester.ensureVisible(permission);
    await tester.tap(permission);
    await tester.pumpAndSettle();

    final save = find.byKey(const Key('saveStaffButton'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(repository.staff.single.permissions, contains('deliveries.record'));
    expect(find.text('Sample Staff'), findsOneWidget);
  });
}
