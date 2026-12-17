import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../features/authentication/data/auth_repository.dart';
import 'router/app_router.dart';

class PrimeLifeDairyApp extends StatefulWidget {
  final AuthRepository? repository;

  const PrimeLifeDairyApp({super.key, required this.repository});

  @override
  State<PrimeLifeDairyApp> createState() => _PrimeLifeDairyAppState();
}

class _PrimeLifeDairyAppState extends State<PrimeLifeDairyApp> {
  late final GoRouter _router = AppRouter.create(repository: widget.repository);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'PrimeLife Dairy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      routerConfig: _router,
    );
  }
}
