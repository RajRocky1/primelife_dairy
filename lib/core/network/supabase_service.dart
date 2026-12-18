import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../security/secure_session_storage.dart';

class SupabaseService {
  SupabaseService._();

  static SupabaseClient get client => Supabase.instance.client;

  static Future<bool> initialize() async {
    try {
      AppConfig.validate();

      if (!AppConfig.isDevelopment) {
        throw StateError('Development environment required.');
      }

      final projectHost = Uri.parse(AppConfig.supabaseUrl).host;

      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        publishableKey: AppConfig.supabasePublishableKey,
        authOptions: FlutterAuthClientOptions(
          persistSession: true,
          detectSessionInUri: false,
          localStorage: SecureSessionStorage(
            sessionKey:
                'primelife.${AppConfig.environment}.$projectHost.session',
          ),
        ),
      );

      return true;
    } catch (error) {
      debugPrint('Initialization failed: ${error.runtimeType}');

      return false;
    }
  }
}
