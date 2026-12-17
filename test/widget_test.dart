import 'package:flutter_test/flutter_test.dart';
import 'package:primelife_dairy/main.dart';

void main() {
  testWidgets('Displays successful database connection', (tester) async {
    await tester.pumpWidget(
      const PrimeLifeDairyApp(connected: true),
    );

    expect(find.text('PrimeLife Dairy'), findsOneWidget);
    expect(
      find.text('Database connected successfully'),
      findsOneWidget,
    );
  });

  testWidgets('Displays failed database connection', (tester) async {
    await tester.pumpWidget(
      const PrimeLifeDairyApp(connected: false),
    );

    expect(
      find.text('Database connection failed'),
      findsOneWidget,
    );
  });
}