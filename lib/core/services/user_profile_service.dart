import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../config/supabase_config.dart';
import 'auth_service.dart';

/// Resolves community user id + apartment before payment (handles auth vs public.users id mismatch).
class UserProfileService {
  static final UserProfileService _i = UserProfileService._();
  factory UserProfileService() => _i;
  UserProfileService._();

  Map<String, String> get _headers => {
        'apikey': SupabaseConfig.anonKey,
        'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
      };

  static List<String> _phoneVariants(String? phone) {
    if (phone == null || phone.isEmpty) return [];
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    final normalized = digits.length == 10 ? '91$digits' : digits;
    final variants = <String>{phone, normalized};
    if (normalized.startsWith('91') && normalized.length > 10) {
      variants.add(normalized.substring(2));
    }
    return variants.toList();
  }

  /// Sync AuthService user id from phone/apartment profile when JWT id differs from public.users row.
  Future<void> syncCommunityUserBeforePayment({String? vehicleId}) async {
    final userId = AuthService().userId;
    if (userId == null) return;

    final profile = await _fetchUserById(userId);
    if (profile != null && profile['apartment_id'] != null) {
      await _maybeOverrideUserId(profile['id'] as String?);
      return;
    }

    for (final variant in _phoneVariants(AuthService().currentUserPhone)) {
      final byPhone = await _fetchUserByPhone(variant);
      if (byPhone != null && byPhone['apartment_id'] != null) {
        await _maybeOverrideUserId(byPhone['id'] as String?);
        return;
      }
    }

    if (vehicleId != null) {
      try {
        final res = await http.get(
          Uri.parse(
              '${SupabaseConfig.url}/rest/v1/vehicles?id=eq.$vehicleId&select=user_id,apartment_id&limit=1'),
          headers: _headers,
        );
        if (res.statusCode == 200) {
          final list = jsonDecode(res.body) as List;
          if (list.isNotEmpty) {
            final row = list.first as Map<String, dynamic>;
            await _maybeOverrideUserId(row['user_id'] as String?);
          }
        }
      } catch (_) {}
    }
  }

  Future<Map<String, dynamic>?> _fetchUserById(String id) async {
    try {
      final res = await http.get(
        Uri.parse('${SupabaseConfig.url}/rest/v1/users?id=eq.$id&select=id,apartment_id,phone&limit=1'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List;
        if (list.isNotEmpty) return list.first as Map<String, dynamic>;
      }
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>?> _fetchUserByPhone(String phone) async {
    try {
      final res = await http.get(
        Uri.parse('${SupabaseConfig.url}/rest/v1/users?phone=eq.$phone&select=id,apartment_id,phone&limit=1'),
        headers: _headers,
      );
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List;
        if (list.isNotEmpty) return list.first as Map<String, dynamic>;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _maybeOverrideUserId(String? id) async {
    if (id == null || id.isEmpty) return;
    if (id != AuthService().userId) {
      await AuthService().overrideUserId(id);
    }
  }
}
