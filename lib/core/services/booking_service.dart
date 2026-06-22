import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../config/supabase_config.dart';
import '../models/service_request.dart';
import 'auth_service.dart';

class BookingService {
  static final BookingService _i = BookingService._();
  factory BookingService() => _i;
  BookingService._();

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'apikey': SupabaseConfig.anonKey,
        'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
      };

  Future<ServiceRequest> createServiceRequest({
    required String userId,
    required String apartmentId,
    required String serviceId,
    required String vehicleId,
    required DateTime scheduledDate,
    String? slotPreference,
    required int amountPaid,
    required String paymentId,
    String? notes,
  }) async {
    final res = await http.post(
      Uri.parse('${SupabaseConfig.url}/functions/v1/create-service-request'),
      headers: _headers,
      body: jsonEncode({
        'user_id': userId,
        'apartment_id': apartmentId,
        'service_id': serviceId,
        'vehicle_id': vehicleId,
        'scheduled_date': scheduledDate.toIso8601String().split('T').first,
        'slot_preference': slotPreference,
        'amount_paid': amountPaid,
        'payment_id': paymentId,
        'notes': notes,
      }),
    );
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'Booking failed');
    return ServiceRequest.fromJson(data['service_request'] as Map<String, dynamic>);
  }

  Future<List<ServiceRequest>> getMyRequests(String userId) async {
    final res = await http.get(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/community_service_requests?user_id=eq.$userId&order=created_at.desc'),
      headers: _headers,
    );
    if (res.statusCode != 200) return [];
    final list = jsonDecode(res.body) as List;
    return list.map((e) => ServiceRequest.fromJson(e as Map<String, dynamic>)).toList();
  }
}
