import 'package:material_ui/material_ui.dart';

class ConnectionTestPage extends StatelessWidget {
  final bool connected;

  const ConnectionTestPage({super.key, required this.connected});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  connected ? Icons.check_circle : Icons.error_outline,
                  size: 80,
                  color: connected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.error,
                ),
                const SizedBox(height: 24),
                Text(
                  'PrimeLife Dairy',
                  style: theme.textTheme.headlineMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  connected
                      ? 'Database connected successfully'
                      : 'Database connection failed',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
