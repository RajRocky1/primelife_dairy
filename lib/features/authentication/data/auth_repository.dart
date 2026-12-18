import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_user.dart';

class AuthFailure implements Exception {
  final String message;

  const AuthFailure(this.message);
}

class MfaFactorOption {
  final String id;
  final String label;

  const MfaFactorOption({required this.id, required this.label});
}

class MfaPreparation {
  final List<MfaFactorOption> factors;
  final String? setupSecret;

  const MfaPreparation({required this.factors, this.setupSecret});
}

abstract interface class AuthRepository {
  Future<AppUser> signIn({required String email, required String password});
  Future<AppUser?> restoreSession();
  Future<String?> restoreVerifiedOwnerAccess();
  Future<MfaPreparation> prepareOwnerMfa();

  Future<String> verifyOwnerMfa({
    required String factorId,
    required String code,
  });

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

  @override
  Future<MfaPreparation> prepareOwnerMfa() async {
    try {
      final factors = await client.auth.mfa.listFactors();

      // Returning user: use already verified authenticators.
      if (factors.totp.isNotEmpty) {
        return MfaPreparation(
          factors: factors.totp.map((factor) {
            return MfaFactorOption(
              id: factor.id,
              label: factor.friendlyName ?? 'Authenticator',
            );
          }).toList(),
        );
      }

      // Remove only unfinished PrimeLife enrollment attempts.
      for (final factor in factors.all) {
        if (factor.factorType == FactorType.totp &&
            factor.status == FactorStatus.unverified &&
            factor.friendlyName == 'PrimeLife Dairy') {
          await client.auth.mfa.unenroll(factor.id);
        }
      }

      // First-time authenticator enrollment.
      final enrollment = await client.auth.mfa.enroll(
        factorType: FactorType.totp,
        friendlyName: 'PrimeLife Dairy',
        issuer: 'PrimeLife Dairy',
      );

      final totp = enrollment.totp;

      if (totp == null) {
        throw const AuthFailure('Unable to set up MFA.');
      }

      return MfaPreparation(
        factors: [MfaFactorOption(id: enrollment.id, label: 'PrimeLife Dairy')],
        setupSecret: totp.secret,
      );
    } on AuthFailure {
      rethrow;
    } catch (_) {
      throw const AuthFailure(
        'Unable to prepare two-factor authentication. Try again.',
      );
    }
  }

  @override
  Future<String> verifyOwnerMfa({
    required String factorId,
    required String code,
  }) async {
    try {
      await client.auth.mfa.challengeAndVerify(factorId: factorId, code: code);

      final assurance = client.auth.mfa.getAuthenticatorAssuranceLevel();

      if (assurance.currentLevel != AuthenticatorAssuranceLevels.aal2) {
        throw const AuthFailure('Two-factor authentication was not completed.');
      }

      final business = await restoreVerifiedOwnerAccess();
      if (business == null) {
        throw const AuthFailure('Owner access has not been authorized.');
      }

      return business;
    } on AuthFailure {
      rethrow;
    } on AuthException {
      throw const AuthFailure(
        'Verification failed. Enter a fresh authenticator code.',
      );
    } catch (_) {
      throw const AuthFailure(
        'Unable to verify owner access. Please try again.',
      );
    }
  }

  @override
  Future<String?> restoreVerifiedOwnerAccess() async {
    try {
      final session = client.auth.currentSession;
      if (session == null) return null;

      final assurance = client.auth.mfa.getAuthenticatorAssuranceLevel();
      if (assurance.currentLevel != AuthenticatorAssuranceLevels.aal2) {
        return null;
      }

      final data = await client
          .from('user_profiles')
          .select('user_id, full_name, role, is_active')
          .eq('user_id', session.user.id)
          .maybeSingle();

      if (data == null) return null;

      final profile = AppUser.fromJson(data);
      if (!profile.isActive || profile.role != UserRole.owner) {
        return null;
      }

      // Confirm that the server's RLS policies still authorize owner access.
      final settings = await client
          .from('business_settings')
          .select('business_name')
          .eq('id', 1)
          .maybeSingle();

      if (client.auth.currentSession?.user.id != session.user.id ||
          client.auth.mfa.getAuthenticatorAssuranceLevel().currentLevel !=
              AuthenticatorAssuranceLevels.aal2) {
        return null;
      }

      return settings?['business_name'] as String?;
    } catch (_) {
      throw const AuthFailure(
        'Unable to verify owner access. Please try again.',
      );
    }
  }

  Future<void> _clearSession() async {
    try {
      if (client.auth.currentSession != null) {
        await signOut();
      }
    } catch (_) {
      // Do not expose protected screens.
    }
  }

  @override
  Future<AppUser?> restoreSession() async {
    if (client.auth.currentSession == null) {
      return null;
    }

    try {
      final response = await client.auth.refreshSession();

      final user = response.user;

      if (user == null || response.session == null) {
        await signOut();
        return null;
      }

      final data = await client
          .from('user_profiles')
          .select('user_id, full_name, role, is_active')
          .eq('user_id', user.id)
          .maybeSingle();

      if (data == null) {
        await signOut();
        return null;
      }

      final profile = AppUser.fromJson(data);

      if (!profile.isActive) {
        await signOut();
        return null;
      }

      return profile;
    } catch (_) {
      if (client.auth.currentSession == null) {
        return null;
      }

      throw const AuthFailure(
        'Unable to verify your saved session. Retry or sign out.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    if (client.auth.currentSession != null) {
      await client.auth.signOut(scope: SignOutScope.local);
    }
  }
}
