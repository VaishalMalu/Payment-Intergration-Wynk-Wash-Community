import 'auth_api_service.dart';

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  final AuthApiService _api = AuthApiService();

  String? get currentUserPhone => _api.currentUserPhone;
  String? get userId => _api.userId;
  String? get accessToken => _api.accessToken;
  bool get isLoggedIn => _api.isLoggedIn;

  Future<void> loadSession() => _api.loadSession();
  Future<bool> checkPhone(String phone) => _api.checkPhone(phone);
  Future<void> sendOtp(String phone) => _api.sendOtp(phone);

  Future<Map<String, dynamic>> verifyOtp(String phone, String otp,
          {bool isSignUp = false}) =>
      _api.verifyOtp(phone, otp, isSignUp: isSignUp);

  Future<Map<String, dynamic>> verifyViewLogin(
          String loginHandle, String password) =>
      _api.verifyViewLogin(loginHandle, password);

  Future<void> signOut() => _api.clearSession();

  /// Override the stored user ID — used when the users table ID
  /// differs from the auth.users ID returned by verify-otp.
  Future<void> overrideUserId(String id) => _api.overrideUserId(id);
}
