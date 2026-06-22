import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';

/// Exact copy of auth implementation from working wynk app
class AuthApiService {
  static final AuthApiService _instance = AuthApiService._internal();
  factory AuthApiService() => _instance;
  AuthApiService._internal();

  final _supabase = Supabase.instance.client;

  static const _keyPhone = 'auth_phone';
  static const _keyUserId = 'auth_user_id';
  static const _keyAccessToken = 'auth_access_token';
  static const _keyRole = 'auth_role';

  String? _phone;
  String? _userId;
  String? _accessToken;

  String? get currentUserPhone => _phone ?? _supabase.auth.currentUser?.phone;
  String? get userId => _userId ?? _supabase.auth.currentUser?.id;
  String? get accessToken => _accessToken ?? _supabase.auth.currentSession?.accessToken;
  bool get isLoggedIn => _accessToken != null || _supabase.auth.currentSession != null;

  Future<void> loadSession() async {
    final prefs = await SharedPreferences.getInstance();
    _phone = prefs.getString(_keyPhone);
    _userId = prefs.getString(_keyUserId);
    _accessToken = prefs.getString(_keyAccessToken);

    // If Supabase has a live session, prefer its token (handles auto-refresh)
    final supabaseSession = _supabase.auth.currentSession;
    if (supabaseSession != null) {
      _accessToken = supabaseSession.accessToken;
      _userId = _userId ?? supabaseSession.user.id;
      // Persist refreshed token
      await prefs.setString(_keyAccessToken, _accessToken!);
    }

    print('🔵 Session loaded. userId: $_userId, hasToken: ${_accessToken != null}');
  }

  Future<void> clearSession() async {
    await _supabase.auth.signOut();
    _phone = _userId = _accessToken = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyPhone);
    await prefs.remove(_keyUserId);
    await prefs.remove(_keyAccessToken);
    await prefs.remove(_keyRole);
    await prefs.remove('profile_complete');
  }

  String _normalizePhone(String phone) {
    final d = phone.replaceAll(RegExp(r'\D'), '');
    return d.length == 10 ? '91$d' : d;
  }

  // Exact headers from working app
  Map<String, String> _headers([String? token]) => {
        'Content-Type': 'application/json',
        'apikey': SupabaseConfig.anonKey,
        if ((token ?? _accessToken) != null && (token ?? _accessToken)!.isNotEmpty)
          'Authorization': 'Bearer ${token ?? _accessToken}'
        else
          'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
      };

  static bool _ok(int s) => s >= 200 && s < 300;

  Future<bool> checkPhone(String phone) async {
    final res = await http.post(
      Uri.parse('${SupabaseConfig.url}/functions/v1/check-phone'),
      headers: _headers(),
      body: jsonEncode({'phone': _normalizePhone(phone)}),
    );
    if (!_ok(res.statusCode)) {
      print('❌ check-phone failed: ${res.statusCode} ${res.body}');
      return false;
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return data['exists'] as bool? ?? false;
  }

  Future<void> sendOtp(String phone) async {
    print('🔵 Sending OTP to ${_normalizePhone(phone)}');
    final res = await http.post(
      Uri.parse('${SupabaseConfig.url}/functions/v1/send-otp'),
      headers: _headers(),
      body: jsonEncode({'phone': _normalizePhone(phone)}),
    );
    print('🔵 send-otp response: ${res.statusCode}');
    if (!_ok(res.statusCode)) {
      print('❌ send-otp failed: ${res.body}');
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to send OTP');
    }
    print('🔵 OTP sent successfully');
  }

  Future<Map<String, dynamic>> verifyOtp(String phone, String otp,
      {bool isSignUp = false}) async {
    final normalized = _normalizePhone(phone);
    print('🔵 Verifying OTP for $normalized, mode: ${isSignUp ? "register" : "login"}');

    final res = await http.post(
      Uri.parse('${SupabaseConfig.url}/functions/v1/verify-otp'),
      headers: _headers(),
      body: jsonEncode({
        'phone': normalized,
        'otp': otp,
        'mode': isSignUp ? 'register' : 'login',
        'role': 'community_user',
      }),
    );

    print('🔵 verify-otp response: ${res.statusCode}');
    if (!_ok(res.statusCode)) {
      print('❌ verify-otp failed: ${res.body}');
      throw Exception(res.body.isNotEmpty ? res.body : 'Invalid OTP');
    }

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    print('🔵 Response data: $data');

    // Save session — use the user_id returned by the edge function directly
    _accessToken = data['access_token'] as String?;
    _userId = data['user_id'] as String?;
    _phone = normalized;

    print('🔵 Session created. userId: $_userId');

    final prefs = await SharedPreferences.getInstance();
    if (_accessToken != null) await prefs.setString(_keyAccessToken, _accessToken!);
    if (_userId != null) await prefs.setString(_keyUserId, _userId!);
    await prefs.setString(_keyPhone, normalized);
    await prefs.setString(_keyRole, 'community_user');

    return data;
  }

  /// Override the stored user ID — used when the users table ID
  /// differs from the auth.users ID returned by verify-otp.
  Future<void> overrideUserId(String id) async {
    _userId = id;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyUserId, id);
    print('🔵 overrideUserId persisted: $id');
  }

  /// View-only login via Supabase RPC
  Future<Map<String, dynamic>> verifyViewLogin(
      String loginHandle, String password) async {
    final res = await http.post(
      Uri.parse('${SupabaseConfig.url}/rest/v1/rpc/verify_view_login'),
      headers: {
        'Content-Type': 'application/json',
        'apikey': SupabaseConfig.anonKey,
        'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
      },
      body: jsonEncode({
        'p_handle': loginHandle,
        'p_password': password,
      }),
    );
    if (!_ok(res.statusCode)) {
      throw Exception('Invalid login: ${res.body}');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }
}
