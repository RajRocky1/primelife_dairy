import 'package:supabase_flutter/supabase_flutter.dart';

class CustomerRegistration {
  final String requestId;
  final String fullName;
  final String mobile;
  final String address;
  final num morningLitres;
  final num eveningLitres;
  final String? joinedOn;
  final String? notes;
  final String? mapsUrl;
  final num? pricePerLitre;
  final num openingBalance;

  const CustomerRegistration({
    required this.requestId,
    required this.fullName,
    required this.mobile,
    required this.address,
    required this.morningLitres,
    required this.eveningLitres,
    this.joinedOn,
    this.notes,
    this.mapsUrl,
    this.pricePerLitre,
    this.openingBalance = 0,
  });

  Map<String, dynamic> parameters(bool allowDuplicate) => {
    'p_request_id': requestId,
    'p_full_name': fullName,
    'p_mobile': mobile,
    'p_address': address,
    'p_morning_quantity_litres': morningLitres,
    'p_evening_quantity_litres': eveningLitres,
    'p_joined_on': joinedOn,
    'p_notes': notes,
    'p_maps_url': mapsUrl,
    'p_price_per_litre': pricePerLitre,
    'p_opening_balance': openingBalance,
    'p_allow_duplicate_mobile': allowDuplicate,
  };
}

class CustomerRegistrationResult {
  final String? customerCode;
  final bool duplicateMobile;

  const CustomerRegistrationResult.created(this.customerCode)
    : duplicateMobile = false;
  const CustomerRegistrationResult.duplicate()
    : customerCode = null,
      duplicateMobile = true;
}

class CustomerRegistrationFailure implements Exception {
  final String message;
  final bool rejected;
  const CustomerRegistrationFailure(this.message, {this.rejected = false});
}

abstract class CustomerRepository {
  Future<CustomerRegistrationResult> register(
    CustomerRegistration draft, {
    required bool allowDuplicate,
  });
}

class SupabaseCustomerRepository implements CustomerRepository {
  final SupabaseClient client;
  const SupabaseCustomerRepository(this.client);

  @override
  Future<CustomerRegistrationResult> register(
    CustomerRegistration draft, {
    required bool allowDuplicate,
  }) async {
    try {
      final response = await client
          .rpc('customer_create', params: draft.parameters(allowDuplicate))
          .timeout(const Duration(seconds: 45));
      final result = Map<String, dynamic>.from(response as Map);
      if (result['outcome'] == 'duplicate_mobile') {
        return const CustomerRegistrationResult.duplicate();
      }
      final code = result['customer_code'];
      if ((result['outcome'] == 'created' ||
              result['outcome'] == 'already_created') &&
          code is String &&
          code.isNotEmpty) {
        return CustomerRegistrationResult.created(code);
      }
      throw const CustomerRegistrationFailure(
        'Registration could not be confirmed. Retry the same request.',
      );
    } on PostgrestException catch (error) {
      if (error.code == '42501') {
        throw const CustomerRegistrationFailure(
          'Permission denied. Ask the owner to verify your access.',
          rejected: true,
        );
      }
      if (const {'22023', '23514', '23502', '22003'}.contains(error.code)) {
        throw const CustomerRegistrationFailure(
          'The server rejected the registration details. Review the form.',
          rejected: true,
        );
      }
      throw const CustomerRegistrationFailure(
        'Registration could not be confirmed. Retry the same request.',
      );
    } on CustomerRegistrationFailure {
      rethrow;
    } catch (_) {
      throw const CustomerRegistrationFailure(
        'Connection interrupted. Retry the same request to avoid duplicates.',
      );
    }
  }
}
