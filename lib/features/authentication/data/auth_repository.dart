import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_user.dart';

class AuthFailure implements Exception {
  final String message;

  const AuthFailure(this.message);
}

abstract interface class AuthRepository {
  Future<AppUser> signIn({required String email, required String password});

  Future<void> signOut();
}

class SupabaseAuthRepository implements AuthRepository {
  final SupabaseClient client;

  SupabaseAuthRepository(this.client);

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final response = await client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );

      final user = response.user;

      if (user == null || response.session == null) {
        throw const AuthFailure('Unable to sign in.');
      }

      final data = await client
          .from('user_profiles')
          .select('user_id, full_name, role, is_active')
          .eq('user_id', user.id)
          .maybeSingle();

      if (data == null) {
        throw const AuthFailure('Your account has not been configured.');
      }

      final profile = AppUser.fromJson(data);

      if (!profile.isActive) {
        throw const AuthFailure('Your account is deactivated.');
      }

      return profile;
    } on AuthFailure {
      await _clearSession();
      rethrow;
    } on AuthException {
      await _clearSession();

      throw const AuthFailure(
        'Unable to sign in. Check your email and password.',
      );
    } catch (_) {
      await _clearSession();

      throw const AuthFailure('Unable to connect. Please try again.');
    }
  }

  Future<void> _clearSession() async {
    try {
      if (client.auth.currentSession != null) {
        await signOut();
      }
    } catch (_) {
      // Keep business screens inaccessible on failure.
    }
  }

  @override
  Future<void> signOut() {
    return client.auth.signOut(scope: SignOutScope.local);
  }
}
