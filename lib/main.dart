import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/network/supabase_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final connected = await SupabaseService.initializeAndTest();

  runApp(PrimeLifeDairyApp(connected: connected));
}
