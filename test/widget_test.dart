import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primelife_dairy/app/app.dart';
import 'package:primelife_dairy/core/security/app_lock_gate.dart';
import 'package:primelife_dairy/features/authentication/data/auth_repository.dart';
import 'package:primelife_dairy/features/authentication/models/app_user.dart';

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
}
