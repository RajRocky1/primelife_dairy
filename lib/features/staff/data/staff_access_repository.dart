import 'package:supabase_flutter/supabase_flutter.dart';

class StaffAccessFailure implements Exception {
  final String message;
  const StaffAccessFailure(this.message);
}

class StaffBusinessSettings {
  final String businessName;
  final num defaultPricePerLitre;
  final num quantityIncrement;
  final String deliveryShifts;
  final String milkType;

  const StaffBusinessSettings({
    required this.businessName,
    required this.defaultPricePerLitre,
    required this.quantityIncrement,
    required this.deliveryShifts,
    required this.milkType,
  });

  factory StaffBusinessSettings.fromJson(Map<String, dynamic> json) {
    return StaffBusinessSettings(
      businessName: json['business_name'] as String,
      defaultPricePerLitre: json['default_price_per_litre'] as num,
      quantityIncrement: json['quantity_increment'] as num,
      deliveryShifts: json['delivery_shifts'] as String,
      milkType: json['milk_type'] as String,
    );
  }
}

class StaffAccessSnapshot {
  final String userId;
  final String fullName;
  final Map<String, String> permissions;
  final StaffBusinessSettings? businessSettings;

  const StaffAccessSnapshot({
    required this.userId,
    required this.fullName,
    required this.permissions,
    this.businessSettings,
  });

  bool allows(String code) => permissions.containsKey(code);

  factory StaffAccessSnapshot.fromJson(Map<String, dynamic> json) {
    final grants = <String, String>{};
    for (final value in json['permissions'] as List<dynamic>) {
      final row = Map<String, dynamic>.from(value as Map);
      grants[row['code'] as String] = row['label'] as String;
    }

    final settings = json['business_settings'];
    return StaffAccessSnapshot(
      userId: json['user_id'] as String,
      fullName: json['full_name'] as String,
      permissions: Map.unmodifiable(grants),
      businessSettings: settings == null || !grants.containsKey('business.read')
          ? null
          : StaffBusinessSettings.fromJson(
              Map<String, dynamic>.from(settings as Map),
            ),
    );
  }
}

abstract interface class StaffAccessRepository {
  // Null means the authenticated account is not an active staff account.
  Future<StaffAccessSnapshot?> loadAccess(String expectedUserId);
}

class SupabaseStaffAccessRepository implements StaffAccessRepository {
  final SupabaseClient client;

  const SupabaseStaffAccessRepository(this.client);

  @override
  Future<StaffAccessSnapshot?> loadAccess(String expectedUserId) async {
    try {
      if (client.auth.currentSession?.user.id != expectedUserId) return null;

      final data = await client
          .rpc('staff_dashboard_access')
          .timeout(const Duration(seconds: 12));

      if (client.auth.currentSession?.user.id != expectedUserId ||
          data == null) {
        return null;
      }

      final access = StaffAccessSnapshot.fromJson(
        Map<String, dynamic>.from(data as Map),
      );

      return access.userId == expectedUserId ? access : null;
    } catch (_) {
      throw const StaffAccessFailure(
        'Unable to verify staff permissions. Check your connection and retry.',
      );
    }
  }
}
