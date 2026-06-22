import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../config/supabase_config.dart';
import '../models/subscription.dart';
import '../models/subscription_plan.dart';
import '../models/wash_day.dart';
import 'auth_service.dart';

class SubscriptionService {
  static final SubscriptionService _i = SubscriptionService._();
  factory SubscriptionService() => _i;
  SubscriptionService._();

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'apikey': SupabaseConfig.anonKey,
        'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
      };

  Future<Subscription?> getActiveSubscription(String userId) async {
    // Try with the provided userId first
    final res = await http.get(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/community_subscriptions'
          '?user_id=eq.$userId&status=eq.active&order=created_at.desc&limit=1'),
      headers: _headers,
    );
    if (res.statusCode == 200) {
      final list = jsonDecode(res.body) as List;
      if (list.isNotEmpty) {
        return Subscription.fromJson(list.first as Map<String, dynamic>);
      }
    }

    // Fallback: fetch ALL active subscriptions and return the most recent one.
    // This handles stale user ID in session.
    final fallbackRes = await http.get(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/community_subscriptions'
          '?status=eq.active&order=created_at.desc&limit=1'),
      headers: _headers,
    );
    if (fallbackRes.statusCode == 200) {
      final list = jsonDecode(fallbackRes.body) as List;
      if (list.isNotEmpty) {
        final sub = Subscription.fromJson(list.first as Map<String, dynamic>);
        if (sub.userId != userId) {
          await AuthService().overrideUserId(sub.userId);
        }
        return sub;
      }
    }
    return null;
  }

  Future<void> cancelSubscriptionForVehicle(String vehicleId, String userId) async {
    // Cancel subscriptions linked to this vehicle_id
    await http.patch(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/community_subscriptions'
          '?vehicle_id=eq.$vehicleId&status=eq.active'),
      headers: {..._headers, 'Prefer': 'return=minimal'},
      body: jsonEncode({'status': 'cancelled'}),
    );
    // Also cancel any unlinked (legacy) subscriptions for this user if they have no other vehicles
    // This is handled by the caller after checking vehicle count
  }

  Future<void> cancelAllActiveSubscriptions(String userId) async {
    await http.patch(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/community_subscriptions'
          '?user_id=eq.$userId&status=eq.active'),
      headers: {..._headers, 'Prefer': 'return=minimal'},
      body: jsonEncode({'status': 'cancelled'}),
    );
  }

  Future<List<Subscription>> getAllActiveSubscriptions(String userId) async {
    // Fetch active vehicle count to cap subscriptions shown
    int vehicleCount = 1;
    final vRes = await http.get(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/vehicles'
          '?user_id=eq.$userId&status=eq.ACTIVE&select=id'),
      headers: _headers,
    );
    if (vRes.statusCode == 200) {
      final vList = jsonDecode(vRes.body) as List;
      if (vList.isNotEmpty) vehicleCount = vList.length;
    }

    final res = await http.get(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/community_subscriptions'
          '?user_id=eq.$userId&status=eq.active&order=created_at.desc&limit=$vehicleCount'),
      headers: _headers,
    );
    if (res.statusCode == 200) {
      final list = jsonDecode(res.body) as List;
      return list.map((e) => Subscription.fromJson(e as Map<String, dynamic>)).toList();
    }
    return [];
  }

  Future<List<WashDay>> getUpcomingWashDays(String subscriptionId) async {
    final today = DateTime.now().toIso8601String().split('T').first;
    final res = await http.get(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/subscription_wash_days'
          '?subscription_id=eq.$subscriptionId&wash_date=gte.$today'
          '&order=wash_date&limit=30'),
      headers: _headers,
    );
    if (res.statusCode != 200) return [];
    final list = jsonDecode(res.body) as List;
    // Filter out rows where wash_date is null (old day_of_week rows)
    return list
        .where((e) => (e as Map<String, dynamic>)['wash_date'] != null)
        .map((e) => WashDay.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Pure local calculation for display purposes.
  /// Basic plan: every other day (day 1, skip day 2, day 3, …) from startDate.
  List<DateTime> calculateWashDays(PlanType planType, DateTime startDate, int durationMonths) {
    const intervalDays = 2; // alternate days for all plans currently
    final endDate = DateTime(startDate.year, startDate.month + durationMonths, startDate.day);
    final days = <DateTime>[];
    var cur = startDate;
    while (cur.isBefore(endDate) || cur.isAtSameMomentAs(endDate)) {
      days.add(cur);
      cur = cur.add(const Duration(days: intervalDays));
    }
    return days;
  }

  Future<int> getSkipsUsedThisMonth(String subscriptionId) async {
    final now = DateTime.now();
    final monthYear = '${now.year}-${now.month.toString().padLeft(2, '0')}';

    // Try month_year column first (added by migration 004)
    // Fall back to counting by skip_date range if month_year not yet populated
    final res = await http.get(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/wash_skips'
          '?subscription_id=eq.$subscriptionId&month_year=eq.$monthYear'),
      headers: _headers,
    );
    if (res.statusCode == 200) {
      final list = jsonDecode(res.body) as List;
      if (list.isNotEmpty) return list.length;
    }

    // Fallback: count by skip_date in current month
    final monthStart = '$monthYear-01';
    final nextMonth = DateTime(now.year, now.month + 1, 1);
    final monthEnd = '${nextMonth.year}-${nextMonth.month.toString().padLeft(2, '0')}-01';
    final fallbackRes = await http.get(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/wash_skips'
          '?subscription_id=eq.$subscriptionId'
          '&skip_date=gte.$monthStart&skip_date=lt.$monthEnd'),
      headers: _headers,
    );
    if (fallbackRes.statusCode != 200) return 0;
    return (jsonDecode(fallbackRes.body) as List).length;
  }

  Future<Map<String, dynamic>> skipWash({
    required String subscriptionId,
    required String userId,
    required DateTime washDate,
  }) async {
    final dateStr = washDate.toIso8601String().split('T').first;
    final now = DateTime.now();
    final monthYear = '${now.year}-${now.month.toString().padLeft(2, '0')}';

    // 1. Check skip limit (max 3 per month)
    final skipsRes = await http.get(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/wash_skips'
          '?subscription_id=eq.$subscriptionId'
          '&skip_date=gte.$monthYear-01'
          '&select=id'),
      headers: _headers,
    );
    final skipsUsed = skipsRes.statusCode == 200
        ? (jsonDecode(skipsRes.body) as List).length
        : 0;
    if (skipsUsed >= 3) throw Exception('Skip limit reached (3/3 this month)');

    // 2. Mark wash day as skipped
    final wdRes = await http.patch(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/subscription_wash_days'
          '?subscription_id=eq.$subscriptionId'
          '&wash_date=eq.$dateStr'
          '&status=eq.scheduled'),
      headers: {..._headers, 'Prefer': 'return=minimal'},
      body: jsonEncode({'status': 'skipped'}),
    );
    if (wdRes.statusCode != 200 && wdRes.statusCode != 204) {
      throw Exception('Could not skip this wash day (${wdRes.statusCode})');
    }

    // 3. Insert wash_skips record
    final skipRes = await http.post(
      Uri.parse('${SupabaseConfig.url}/rest/v1/wash_skips'),
      headers: {..._headers, 'Prefer': 'return=minimal'},
      body: jsonEncode({
        'subscription_id': subscriptionId,
        'user_id': userId,
        'skip_date': dateStr,
        'month_year': monthYear,
      }),
    );
    if (skipRes.statusCode != 200 && skipRes.statusCode != 201) {
      throw Exception('Failed to record skip (${skipRes.statusCode})');
    }

    final newSkipsUsed = skipsUsed + 1;
    return {
      'skips_used': newSkipsUsed,
      'skips_remaining': 3 - newSkipsUsed,
    };
  }

  Future<Map<String, dynamic>> calculateUpgradeCost(String subscriptionId) async {
    final res = await http.post(
      Uri.parse('${SupabaseConfig.url}/functions/v1/calculate-upgrade-cost'),
      headers: _headers,
      body: jsonEncode({'subscription_id': subscriptionId}),
    );
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'Failed to calculate upgrade');
    return data;
  }

  Future<Subscription> upgradeSubscription({
    required String subscriptionId,
    required String paymentId,
    required int amountPaid,
  }) async {
    final res = await http.post(
      Uri.parse('${SupabaseConfig.url}/functions/v1/upgrade-subscription'),
      headers: _headers,
      body: jsonEncode({
        'subscription_id': subscriptionId,
        'payment_id': paymentId,
        'amount_paid': amountPaid,
      }),
    );
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'Upgrade failed');
    return Subscription.fromJson(data['subscription'] as Map<String, dynamic>);
  }

  Future<void> updateSubscriptionStatus(String subscriptionId) async {
    final res = await http.get(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/community_subscriptions'
          '?id=eq.$subscriptionId&select=end_date,status'),
      headers: _headers,
    );
    if (res.statusCode != 200) return;
    final list = jsonDecode(res.body) as List;
    if (list.isEmpty) return;
    final sub = list.first as Map<String, dynamic>;
    final endDate = DateTime.parse(sub['end_date'] as String);
    if (DateTime.now().isAfter(endDate) && sub['status'] == 'active') {
      await http.patch(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/community_subscriptions?id=eq.$subscriptionId'),
        headers: _headers,
        body: jsonEncode({'status': 'expired'}),
      );
    }
  }

  Future<void> updateSlotPreference(
      String subscriptionId, String slot1, {String? slot2}) async {
    await http.patch(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/community_subscriptions?id=eq.$subscriptionId'),
      headers: _headers,
      body: jsonEncode({
        'slot_preference': slot1,
        if (slot2 != null) 'slot_preference_2': slot2,
      }),
    );
  }

  /// Load plans from subscription_plans table (source of truth in DB)
  Future<List<Map<String, dynamic>>> getSubscriptionPlans() async {
    final res = await http.get(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/subscription_plans?is_active=eq.true&order=plan_type,duration'),
      headers: _headers,
    );
    if (res.statusCode != 200) return [];
    return (jsonDecode(res.body) as List).cast<Map<String, dynamic>>();
  }

  /// Whether a subscription row represents a server-verified Razorpay payment.
  /// Legacy mock rows (mock_pay_*) and unpaid rows must not skip the payment flow.
  static bool isPaymentVerified(Map<String, dynamic> sub) {
    final paymentId = sub['provider_payment_id'] as String? ??
        sub['payment_id'] as String?;
    if (paymentId == null || paymentId.isEmpty) return false;
    if (paymentId.startsWith('mock_')) return false;

    final paymentStatus = sub['payment_status'] as String?;
    if (paymentStatus != null &&
        const {'failed', 'cancelled', 'pending', 'expired'}.contains(paymentStatus)) {
      return false;
    }
    return true;
  }

  /// Active subscription with verified payment — safe to skip payment onboarding.
  Future<bool> hasVerifiedActiveSubscription(String userId, {String? vehicleId}) async {
    var url =
        '${SupabaseConfig.url}/rest/v1/community_subscriptions'
        '?user_id=eq.$userId&status=eq.active'
        '&select=id,vehicle_id,status,payment_id,provider_payment_id,payment_status,paid_at'
        '&order=created_at.desc';
    if (vehicleId != null) {
      url += '&vehicle_id=eq.$vehicleId';
    }

    final res = await http.get(Uri.parse(url), headers: _headers);
    if (res.statusCode != 200) return false;

    final list = jsonDecode(res.body) as List;
    for (final row in list) {
      if (isPaymentVerified(row as Map<String, dynamic>)) return true;
    }

    if (vehicleId != null) {
      for (final row in list) {
        final m = row as Map<String, dynamic>;
        if (m['vehicle_id'] == null && isPaymentVerified(m)) return true;
      }
    }
    return false;
  }

  /// Returns true if the user has ever had any subscription (active, expired, or cancelled).
  /// Used to determine trial discount eligibility.
  Future<bool> hasEverSubscribed(String userId) async {
    if (userId.isEmpty) return false;
    final res = await http.get(
      Uri.parse(
          '${SupabaseConfig.url}/rest/v1/community_subscriptions'
          '?user_id=eq.$userId&select=id&limit=1'),
      headers: _headers,
    );
    if (res.statusCode == 200) {
      return (jsonDecode(res.body) as List).isNotEmpty;
    }
    return false;
  }
}
