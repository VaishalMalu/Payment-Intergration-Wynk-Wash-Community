import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/supabase_config.dart';
import '../core/services/auth_service.dart';
import '../core/services/subscription_service.dart';
import '../core/theme/theme.dart';
import 'vehicle_registration_page.dart';
import '../subscription/plan_selection_page.dart';

/// Resident onboarding: vehicle registration → plan selection → payment → home
///
/// Steps:
///   0 = loading
///   1 = vehicle registration (always shown first; user can add/see vehicles)
///   2 = plan selection
class OnboardingFlow extends StatefulWidget {
  const OnboardingFlow({super.key});

  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  int _step = 0;
  String? _apartmentId;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final userId = AuthService().userId;
    if (userId == null) {
      if (mounted) Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
      return;
    }

    // Get apartment_id
    final aptId = await _getApartmentId(userId);
    if (aptId == null && mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil('/complete-profile', (_) => false);
      return;
    }

    _apartmentId = aptId;

    _firstVehicleIdWithoutVerifiedSub = await _getFirstVehicleId(userId);

    // Skip onboarding only when payment was server-verified (not legacy mock subs)
    final hasSub = await SubscriptionService().hasVerifiedActiveSubscription(userId);
    if (hasSub && mounted) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('onboarding_complete', true);
      Navigator.of(context).pushNamedAndRemoveUntil('/home', (_) => false);
      return;
    }

    // Always start at vehicle registration step
    if (mounted) setState(() => _step = 1);
  }

  Future<String?> _getApartmentId(String userId) async {
    try {
      final res = await http.get(
        Uri.parse('${SupabaseConfig.url}/rest/v1/users?id=eq.$userId&select=apartment_id'),
        headers: {
          'apikey': SupabaseConfig.anonKey,
          'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
        },
      );
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List;
        if (list.isNotEmpty) return list.first['apartment_id'] as String?;
      }
    } catch (_) {}
    return null;
  }

  Future<bool> _hasActiveSubscription(String userId) async {
    return SubscriptionService().hasVerifiedActiveSubscription(userId);
  }

  @override
  Widget build(BuildContext context) {
    if (_step == 0 || _apartmentId == null) {
      return const Scaffold(
        backgroundColor: AppTheme.primary,
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }

    if (_step == 1) {
      return VehicleRegistrationPage(
        apartmentId: _apartmentId!,
        onContinue: () => setState(() => _step = 2),
      );
    }

    // Step 2: plan selection → payment → home
    return PlanSelectionPage(
      vehicleId: _firstVehicleIdWithoutVerifiedSub,
    );
  }

  Future<String?> _getFirstVehicleId(String userId) async {
    try {
      final res = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/vehicles?user_id=eq.$userId&status=eq.ACTIVE&select=id&limit=1'),
        headers: {
          'apikey': SupabaseConfig.anonKey,
          'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
        },
      );
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List;
        if (list.isNotEmpty) return list.first['id'] as String?;
      }
    } catch (_) {}
    return null;
  }

  String? _firstVehicleIdWithoutVerifiedSub;
}
