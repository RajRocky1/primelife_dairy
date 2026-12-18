import 'package:supabase_flutter/supabase_flutter.dart';

class StaffFailure implements Exception {
  final String message;

  const StaffFailure(this.message);
}

class StaffPermission {
  final String code;
  final String label;

  const StaffPermission({required this.code, required this.label});

  factory StaffPermission.fromJson(Map<String, dynamic> json) {
    return StaffPermission(
      code: json['code'] as String,
      label: json['label'] as String,
    );
  }
}

class StaffRecord {
  final String userId;
  final String fullName;
  final String email;
  final bool isActive;
  final String updatedAt;
  final Set<String> permissions;

  const StaffRecord({
    required this.userId,
    required this.fullName,
    required this.email,
    required this.isActive,
    required this.updatedAt,
    required this.permissions,
  });

  factory StaffRecord.fromJson(Map<String, dynamic> json) {
    return StaffRecord(
      userId: json['user_id'] as String,
      fullName: json['full_name'] as String,
      email: json['email'] as String? ?? '',
      isActive: json['is_active'] as bool,
      updatedAt: json['updated_at'] as String,
      permissions: Set.unmodifiable(
        (json['permissions'] as List<dynamic>).cast<String>(),
      ),
    );
  }
}

class StaffDirectory {
  final List<StaffRecord> staff;
  final List<StaffPermission> catalog;

  const StaffDirectory({required this.staff, required this.catalog});

  factory StaffDirectory.fromJson(Map<String, dynamic> json) {
    return StaffDirectory(
      staff: (json['staff'] as List<dynamic>).map((e) {
        return StaffRecord.fromJson(Map<String, dynamic>.from(e as Map));
      }).toList(),
      catalog: (json['catalog'] as List<dynamic>).map((e) {
        return StaffPermission.fromJson(Map<String, dynamic>.from(e as Map));
      }).toList(),
    );
  }
}

abstract interface class StaffRepository {
  Future<StaffDirectory> loadDirectory();

  Future<void> createStaff({
    required String fullName,
    required String email,
    required String password,
    required Set<String> permissions,
  });

  Future<void> updateStaff({
    required StaffRecord record,
    required String fullName,
    required bool isActive,
    required Set<String> permissions,
  });
}

class SupabaseStaffRepository implements StaffRepository {
  final SupabaseClient client;

  const SupabaseStaffRepository(this.client);

  @override
  Future<StaffDirectory> loadDirectory() async {
    try {
      final data = await client.rpc('owner_staff_directory');
      return StaffDirectory.fromJson(Map<String, dynamic>.from(data as Map));
    } on PostgrestException catch (error) {
      if (error.code == '42501') {
        throw const StaffFailure('Owner verification is required.');
      }
      throw const StaffFailure('Unable to load staff. Please try again.');
    } catch (_) {
      throw const StaffFailure('Unable to load staff. Please try again.');
    }
  }

  @override
  Future<void> createStaff({
    required String fullName,
    required String email,
    required String password,
    required Set<String> permissions,
  }) async {
    try {
      final session = client.auth.currentSession;
      if (session == null) {
        throw const StaffFailure('Please sign in again.');
      }

      final response = await client.functions.invoke(
        'create-staff',
        headers: {'Authorization': 'Bearer ${session.accessToken}'},
        body: {
          'full_name': fullName.trim(),
          'email': email.trim().toLowerCase(),
          'password': password,
          'permissions': permissions.toList()..sort(),
        },
      );

      final data = response.data;
      if (data is! Map || data['ok'] != true) {
        throw const StaffFailure(
          'Account creation could not be confirmed. Refresh the staff list before retrying.',
        );
      }
    } on StaffFailure {
      rethrow;
    } on FunctionException catch (error) {
      if (error.status == 401 || error.status == 403) {
        throw const StaffFailure('Owner verification is required.');
      }
      if (error.status == 409) {
        throw const StaffFailure('An account with that email already exists.');
      }
      if (error.status == 400) {
        throw const StaffFailure(
          'Check the name, email, password and permissions.',
        );
      }
      throw const StaffFailure(
        'Account creation could not be confirmed. Refresh the staff list before retrying.',
      );
    } catch (_) {
      throw const StaffFailure(
        'Account creation could not be confirmed. Refresh the staff list before retrying.',
      );
    }
  }

  @override
  Future<void> updateStaff({
    required StaffRecord record,
    required String fullName,
    required bool isActive,
    required Set<String> permissions,
  }) async {
    try {
      await client.rpc(
        'owner_update_staff',
        params: {
          'p_staff_user_id': record.userId,
          'p_full_name': fullName.trim(),
          'p_is_active': isActive,
          'p_permissions': permissions.toList()..sort(),
          'p_expected_updated_at': record.updatedAt,
        },
      );
    } on PostgrestException catch (error) {
      if (error.code == '42501') {
        throw const StaffFailure('Owner verification is required.');
      }
      if (error.code == '40001') {
        throw const StaffFailure(
          'This staff record changed. Return to the list, refresh and try again.',
        );
      }
      throw const StaffFailure(
        'Unable to save staff changes. Please try again.',
      );
    } catch (_) {
      throw const StaffFailure(
        'Unable to save staff changes. Please try again.',
      );
    }
  }
}
