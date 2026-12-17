import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/network/supabase_service.dart';
import 'features/authentication/data/auth_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final initialized = await SupabaseService.initialize();

  runApp(
    PrimeLifeDairyApp(
      repository: initialized
          ? SupabaseAuthRepository(SupabaseService.client)
          : null,
    ),
  );
}
