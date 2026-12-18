import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:primelife_dairy/features/customers/data/customer_repository.dart';
import 'package:primelife_dairy/features/customers/presentation/customer_registration_page.dart';

class FakeCustomerRepository implements CustomerRepository {
  final drafts = <CustomerRegistration>[];
  final confirmations = <bool>[];
  bool duplicate = false;
  bool failOnce = false;

  @override
  Future<CustomerRegistrationResult> register(
    CustomerRegistration draft, {
    required bool allowDuplicate,
  }) async {
    drafts.add(draft);
    confirmations.add(allowDuplicate);
    if (failOnce) {
      failOnce = false;
      throw const CustomerRegistrationFailure('Connection interrupted.');
    }
    if (duplicate && !allowDuplicate) {
      return const CustomerRegistrationResult.duplicate();
    }
    return const CustomerRegistrationResult.created('PLD-0001');
  }
}

void main() {
  Future<void> mount(
    WidgetTester tester,
    FakeCustomerRepository repository, {
    bool financial = true,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomerRegistrationPage(
            repository: repository,
            canSetFinancialTerms: financial,
            onBusyChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> enter(WidgetTester tester, String key, String text) async {
    final field = find.byKey(Key(key));
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final button = find.byKey(Key(key));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester) async {
    await enter(tester, 'customerName', 'Test Customer');
    await enter(tester, 'customerMobile', '9876543210');
    await enter(tester, 'customerAddress', 'Test delivery address');
    await enter(tester, 'customerMorning', '1.25');
    await enter(tester, 'customerEvening', '0.5');
  }

  testWidgets('Registers customer with owner financial terms', (tester) async {
    final repository = FakeCustomerRepository();
    await mount(tester, repository);
    await fill(tester);
    await enter(tester, 'customerPrice', '55.50');
    await enter(tester, 'customerBalance', '-100');
    await tap(tester, 'customerSave');

    final draft = repository.drafts.single;
    expect(draft.morningLitres, 1.25);
    expect(draft.eveningLitres, 0.5);
    expect(draft.pricePerLitre, 55.5);
    expect(draft.openingBalance, -100);
    expect(find.text('PLD-0001'), findsOneWidget);
  });

  testWidgets('Create-only staff cannot specify custom financial terms', (
    tester,
  ) async {
    final repository = FakeCustomerRepository();
    await mount(tester, repository, financial: false);
    expect(find.byKey(const Key('customerPrice')), findsNothing);
    expect(find.byKey(const Key('customerBalance')), findsNothing);
    await fill(tester);
    await tap(tester, 'customerSave');
    expect(repository.drafts.single.pricePerLitre, isNull);
    expect(repository.drafts.single.openingBalance, 0);
  });

  testWidgets('Rejects quantities outside quarter-litre increments', (
    tester,
  ) async {
    final repository = FakeCustomerRepository();
    await mount(tester, repository);
    await fill(tester);
    await enter(tester, 'customerMorning', '1.30');
    await tap(tester, 'customerSave');
    expect(repository.drafts, isEmpty);
    expect(find.text('Use 0.25 L increments (0, 0.25, 0.50…)'), findsOneWidget);
  });

  testWidgets('Duplicate confirmation keeps the original request identifier', (
    tester,
  ) async {
    final repository = FakeCustomerRepository()..duplicate = true;
    await mount(tester, repository);
    await fill(tester);
    await tap(tester, 'customerSave');
    await tap(tester, 'customerConfirmDuplicate');
    expect(repository.confirmations, [false, true]);
    expect(repository.drafts.first.requestId, repository.drafts.last.requestId);
    expect(find.text('PLD-0001'), findsOneWidget);
  });

  testWidgets(
    'Retry after connection failure uses the original request identifier',
    (tester) async {
      final repository = FakeCustomerRepository()..failOnce = true;
      await mount(tester, repository);
      await fill(tester);
      await tap(tester, 'customerSave');
      await tap(tester, 'customerRetry');
      expect(repository.drafts.length, 2);
      expect(
        repository.drafts.first.requestId,
        repository.drafts.last.requestId,
      );
      expect(find.text('PLD-0001'), findsOneWidget);
    },
  );
}
