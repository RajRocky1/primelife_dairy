
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  const supabaseKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  bool connected = false;

  try {
    if (supabaseUrl.isEmpty || supabaseKey.isEmpty) {
      throw StateError('Supabase configuration is missing.');
    }

    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabaseKey,
    );

    final response = await Supabase.instance.client
        .rpc('primelife_connection_test')
        .timeout(const Duration(seconds: 15));

    connected = response == 'connected';

    debugPrint('Supabase connection successful: $connected');
  } catch (error) {
    debugPrint('Connection test failed: ${error.runtimeType}');
  }

  runApp(PrimeLifeDairyApp(connected: connected));
}

class PrimeLifeDairyApp extends StatelessWidget {
  final bool connected;

  const PrimeLifeDairyApp({
    super.key,
    required this.connected,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PrimeLife Dairy',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF14532D),
        ),
      ),
      home: Scaffold(
        backgroundColor: const Color(0xFFF5F8F3),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                connected
                    ? Icons.check_circle
                    : Icons.error_outline,
                size: 72,
                color: connected ? Colors.green : Colors.red,
              ),
              const SizedBox(height: 20),
              const Text(
                'PrimeLife Dairy',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                connected
                    ? 'Database connected successfully'
                    : 'Database connection failed',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
  