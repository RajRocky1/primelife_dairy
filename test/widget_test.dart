import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primelife_dairy/app/app.dart';
import 'package:primelife_dairy/core/security/app_lock_gate.dart';
import 'package:primelife_dairy/features/authentication/data/auth_repository.dart';
import 'package:primelife_dairy/features/authentication/models/app_user.dart';
import 'package:primelife_dairy/features/dashboard/presentation/owner_dashboard.dart';

class FakeAuthRepository implements AuthRepository {
  static const owner = AppUser(
    id: 'test-user',
    fullName: 'Test Owner',
    role: UserRole.owner,
    isActive: true,
  );

  final AppUser? restoredUser;

  FakeAuthRepository({this.restoredUser});

  @override
  Future<AppUser?> restoreSession() async {
    return restoredUser;
  }

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    return owner;
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<String?> restoreVerifiedOwnerAccess() async {
    return restoredUser != null ? 'PrimeLife Dairy' : null;
  }

  @override
  Future<MfaPreparation> prepareOwnerMfa() async {
    return const MfaPreparation(
      factors: [
        MfaFactorOption(id: 'test-factor', label: 'Test authenticator'),
      ],
    );
  }

  @override
  Future<String> verifyOwnerMfa({
    required String factorId,
    required String code,
  }) async {
    return 'PrimeLife Dairy';
  }
}

Future<void> _signInOwner(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

  await tester.pumpWidget(PrimeLifeDairyApp(repository: FakeAuthRepository()));
  await tester.pumpAndSettle();

  await tester.enterText(
    find.byKey(const Key('emailField')),
    'owner@example.com',
  );
  await tester.enterText(
    find.byKey(const Key('passwordField')),
    'test-password',
  );
  final signIn = find.byKey(const Key('signInButton'));
  await tester.ensureVisible(signIn);
  await tester.tap(signIn);
  await tester.pumpAndSettle();

  expect(find.byType(OwnerDashboard), findsNothing);
  expect(find.text('Two-factor authentication required'), findsOneWidget);

  final prepare = find.text('Continue to verification');
  await tester.ensureVisible(prepare);
  await tester.tap(prepare);
  await tester.pumpAndSettle();

  await tester.enterText(find.byKey(const Key('mfaCodeField')), '123456');
  final verify = find.byKey(const Key('mfaVerifyButton'));
  await tester.ensureVisible(verify);
  await tester.tap(verify);
  await tester.pumpAndSettle();
  expect(find.byType(OwnerDashboard), findsOneWidget);
}

void main() {
  testWidgets('Displays login screen', (tester) async {
    await tester.pumpWidget(
      PrimeLifeDairyApp(repository: FakeAuthRepository()),
    );

    await tester.pumpAndSettle();

    expect(find.text('PrimeLife Dairy'), findsOneWidget);
    expect(find.text('Email address'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets('Displays initialization failure', (tester) async {
    await tester.pumpWidget(const PrimeLifeDairyApp(repository: null));

    await tester.pumpAndSettle();

    expect(find.text('Application initialization failed.'), findsOneWidget);
  });

  testWidgets('A restored owner session starts locked', (tester) async {
    await tester.pumpWidget(
      PrimeLifeDairyApp(
        repository: FakeAuthRepository(restoredUser: FakeAuthRepository.owner),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byType(AppLockGate), findsOneWidget);
    expect(find.text('Welcome, Test Owner'), findsNothing);
    expect(find.text('Owner access verified'), findsNothing);
    expect(find.text('Sign in'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Owner sees dashboard only after MFA and can navigate and sign out',
    (tester) async {
      await _signInOwner(tester);

      expect(find.text('Owner dashboard'), findsOneWidget);
      expect(find.text('Hello, Test Owner'), findsOneWidget);

      await tester.tap(find.text('Finance'));
      await tester.pumpAndSettle();
      final billing = find.byKey(const Key('ownerModule-billing'));
      expect(billing, findsOneWidget);

      await tester.tap(billing);
      await tester.pumpAndSettle();
      expect(find.text('Module not connected yet'), findsOneWidget);

      await tester.tap(find.byKey(const Key('ownerAccountButton')));
      await tester.pumpAndSettle();
      expect(find.text('Test Owner'), findsOneWidget);

      final signOut = find.byKey(const Key('ownerSignOutButton'));
      await tester.ensureVisible(signOut);
      await tester.tap(signOut);
      await tester.pumpAndSettle();

      expect(find.byType(OwnerDashboard), findsNothing);
      expect(find.text('Sign in'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Backgrounding hides the entire owner dashboard', (tester) async {
    await _signInOwner(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();

    expect(find.text('Application locked'), findsOneWidget);
    expect(find.byType(OwnerDashboard), findsNothing);
    expect(find.text('Finance'), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Application locked'), findsOneWidget);

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
