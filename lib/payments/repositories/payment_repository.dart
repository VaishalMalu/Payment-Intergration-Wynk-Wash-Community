import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../config/payment_config.dart';
import '../../config/supabase_config.dart';
import '../../core/services/auth_service.dart';
import '../models/payment_models.dart';

class PaymentRepository {
  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'apikey': SupabaseConfig.anonKey,
        'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
      };

  String get _baseUrl => '${SupabaseConfig.url}/functions/v1';

  Future<PaymentOrderModel> createOrder({
    required String planType,
    required int durationMonths,
    String? vehicleId,
    String purpose = 'subscription',
  }) async {
    final idempotencyKey = '${AuthService().userId}_${DateTime.now().millisecondsSinceEpoch}';
    final res = await http.post(
      Uri.parse('$_baseUrl/create-payment-order'),
      headers: {..._headers, 'x-idempotency-key': idempotencyKey},
      body: jsonEncode({
        'plan_type': planType,
        'duration_months': durationMonths,
        if (vehicleId != null) 'vehicle_id': vehicleId,
        'purpose': purpose,
        'user_id': AuthService().userId,
        'phone': AuthService().currentUserPhone,
      }),
    );

    Map<String, dynamic> data;
    try {
      data = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw PaymentRepositoryException(
        res.statusCode == 404
            ? 'Payment service not deployed. Run: supabase functions deploy create-payment-order verify-payment'
            : 'Payment server error (${res.statusCode})',
      );
    }

    if (res.statusCode != 200) {
      final msg = data['error'] as String? ?? data['message'] as String? ?? res.body;
      if (res.statusCode == 401) {
        throw PaymentRepositoryException('Session expired. Please log in again.');
      }
      if (res.statusCode == 404) {
        throw PaymentRepositoryException(
          'Payment service not found. Deploy edge functions first.',
        );
      }
      throw PaymentRepositoryException(msg);
    }
    return PaymentOrderModel.fromJson(data);
  }

  Future<PaymentVerifyResult> verifyPayment({
    required VerifyPaymentModel payment,
    required String planType,
    required int durationMonths,
    String? vehicleId,
  }) async {
    final res = await http.post(
      Uri.parse('$_baseUrl/verify-payment'),
      headers: _headers,
      body: jsonEncode({
        ...payment.toJson(),
        'plan_type': planType,
        'duration_months': durationMonths,
        if (vehicleId != null) 'vehicle_id': vehicleId,
        'user_id': AuthService().userId,
        'phone': AuthService().currentUserPhone,
      }),
    );

    Map<String, dynamic> data;
    try {
      data = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      throw PaymentRepositoryException('Verification server error (${res.statusCode})');
    }

    if (res.statusCode != 200) {
      final msg = data['error'] as String? ??
          data['message'] as String? ??
          'Payment verification failed (${res.statusCode})';
      throw PaymentRepositoryException(msg);
    }
    return PaymentVerifyResult.fromJson(data);
  }

  Future<List<PaymentTransactionModel>> fetchHistory({int limit = 20, int offset = 0}) async {
    final res = await http.get(
      Uri.parse('$_baseUrl/payment-history?limit=$limit&offset=$offset'),
      headers: _headers,
    );
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw PaymentRepositoryException(data['error'] as String? ?? 'Failed to load history');
    }
    final list = data['transactions'] as List? ?? [];
    return list
        .map((e) => PaymentTransactionModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Map<String, dynamic>> fetchSubscriptionStatus({String? vehicleId}) async {
    final query = vehicleId != null ? '?vehicle_id=$vehicleId' : '';
    final res = await http.get(
      Uri.parse('$_baseUrl/subscription-status$query'),
      headers: _headers,
    );
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw PaymentRepositoryException(data['error'] as String? ?? 'Status fetch failed');
    }
    return data;
  }
}

class PaymentRepositoryException implements Exception {
  final String message;
  const PaymentRepositoryException(this.message);
  @override
  String toString() => message;
}
