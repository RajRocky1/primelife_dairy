import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

class SupabaseService {
  SupabaseService._();

  static SupabaseClient get client => Supabase.instance.client;

  static Future<bool> initializeAndTest() async {
    try {
      AppConfig.validate();

      if (!AppConfig.isDevelopment) {
        throw StateError('Development test only.');
      }

      await Supabase.initialize(
        url: AppConfig.supabaseUrl,
        publishableKey: AppConfig.supabasePublishableKey,
      );

      final response = await client
          .rpc('primelife_connection_test')
          .timeout(const Duration(seconds: 15));

      return response == 'connected';
    } catch (error) {
      debugPrint('Supabase connection test failed: ${error.runtimeType}');
      return false;
    }
  }
}
