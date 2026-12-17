import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/authentication/data/auth_repository.dart';
import '../../features/authentication/presentation/login_page.dart';

class AppRouter {
  AppRouter._();

  static GoRouter create({required AuthRepository? repository}) {
    return GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          name: 'login',
          builder: (context, state) {
            if (repository == null) {
              return const Scaffold(
                body: Center(child: Text('Application initialization failed.')),
              );
            }

            return LoginPage(repository: repository);
          },
        ),
      ],
    );
  }
}
