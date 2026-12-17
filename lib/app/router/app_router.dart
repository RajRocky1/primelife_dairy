import 'package:go_router/go_router.dart';

import '../../features/diagnostics/connection_test_page.dart';

class AppRouter {
  AppRouter._();

  static GoRouter create({required bool connected}) {
    return GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          name: 'connection-test',
          builder: (context, state) {
            return ConnectionTestPage(connected: connected);
          },
        ),
      ],
    );
  }
}
