import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

class SupabaseService {
  SupabaseService._();

  static SupabaseClient get client => Supabase.instance.client;

  static Future<bool> initialize() async {
    try {
      AppConfig.validate();

      if (!AppConfig.isDevelopment) {
        throw StateError('Development environment required.');
      }

      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        publishableKey: AppConfig.supabasePublishableKey,
        authOptions: const FlutterAuthClientOptions(
          persistSession: false,
          detectSessionInUri: false,
        ),
      );

      return true;
    } catch (error) {
      debugPrint('Initialization failed: ${error.runtimeType}');

      return false;
    }
  }
}
