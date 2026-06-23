import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'auth/login_page.dart';
import 'auth/complete_profile_page.dart';
import 'config/supabase_config.dart';
import 'core/models/subscription.dart';
import 'core/services/auth_service.dart';
import 'core/theme/theme.dart';
import 'home/home_screen.dart';
import 'onboarding/onboarding_flow.dart';
import 'services/service_list_page.dart';
import 'settings/notification_preferences_page.dart';
import 'payments/screens/payment_history_screen.dart';
import 'support/contact_support_page.dart';
import 'subscription/plan_selection_page.dart';
import 'subscription/slot_selection_page.dart';
import 'subscription/day_selection_page.dart';
import 'subscription/upgrade_page.dart';
import 'view_dashboard/apartment_location_setup.dart';
import 'view_dashboard/view_dashboard_page.dart';

class WynkCommunityApp extends StatelessWidget {
  const WynkCommunityApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WynkWash Community',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const _RootRouter(),
      routes: {
        '/login': (_) => const LoginPage(),
        '/complete-profile': (_) => const CompleteProfilePage(),
        '/onboarding': (_) => const OnboardingFlow(),
        '/home': (_) => const HomeScreen(),
        '/subscription/plans': (ctx) {
          final vehicleId = ModalRoute.of(ctx)?.settings.arguments as String?;
          return PlanSelectionPage(vehicleId: vehicleId);
        },
        '/subscription/slots': (_) => const _SlotSelectionWrapper(),
        '/subscription/days': (_) => const _DaySelectionWrapper(),
        '/subscription/upgrade': (_) => const _UpgradeWrapper(),
        '/payments/history': (_) => const PaymentHistoryScreen(),
        '/support': (ctx) {
          final initialMessage = ModalRoute.of(ctx)?.settings.arguments as String?;
          return ContactSupportPage(initialMessage: initialMessage);
        },
        '/services': (_) => const ServiceListPage(),
        '/settings/notifications': (_) => const NotificationPreferencesPage(),
        '/view-dashboard': (_) => const _ViewDashboardWrapper(),
      },
    );
  }
}

// ── Root router ─────────────────────────────────────────────────────────────

class _RootRouter extends StatefulWidget {
  const _RootRouter();

  @override
  State<_RootRouter> createState() => _RootRouterState();
}

class _RootRouterState extends State<_RootRouter> {
  int _rebuildKey = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    setState(() => _rebuildKey++);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_AuthState>(
      key: ValueKey(_rebuildKey),
      future: _checkAuth(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const _SplashScreen();
        }
        final state = snap.data ?? _AuthState.loggedOut;
        switch (state) {
          case _AuthState.loggedOut:
            return const LoginPage();
          case _AuthState.profileIncomplete:
            return const CompleteProfilePage();
          case _AuthState.needsOnboarding:
            return const OnboardingFlow();
          case _AuthState.loggedIn:
            return const HomeScreen();
        }
      },
    );
  }

  Future<_AuthState> _checkAuth() async {
    final prefs = await SharedPreferences.getInstance();

    // ── View (secretary) session ─────────────────────────────────────────
    final viewJson = prefs.getString('view_login_data');
    if (viewJson != null) {
      try {
        final data = jsonDecode(viewJson) as Map<String, dynamic>;
        if (data['apartment_id'] != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              Navigator.of(context).pushReplacementNamed(
                '/view-dashboard',
                arguments: data,
              );
            }
          });
          return _AuthState.loggedIn;
        }      } catch (_) {
        await prefs.remove('view_login_data');
      }
    }

    // ── Resident session ─────────────────────────────────────────────────
    await AuthService().loadSession();
    if (!AuthService().isLoggedIn) return _AuthState.loggedOut;
    final userId = AuthService().userId;
    if (userId == null) return _AuthState.loggedOut;

    // If onboarding is marked complete locally, go straight to home.
    // This avoids RLS-blocked REST calls on every app start.
    if (prefs.getBool('onboarding_complete') == true) {
      return _AuthState.loggedIn;
    }

    // First time or incomplete — check profile via REST
    try {
      final res = await http.get(
        Uri.parse('${SupabaseConfig.url}/rest/v1/users?id=eq.$userId&select=name,apartment_id'),
        headers: {
          'apikey': SupabaseConfig.anonKey,
          'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
        },
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as List;
        if (data.isNotEmpty) {
          final user = data[0] as Map<String, dynamic>;
          final hasName = (user['name'] as String?)?.isNotEmpty == true;
          final hasApartment = user['apartment_id'] != null;

          if (!hasName || !hasApartment) return _AuthState.profileIncomplete;

          // Profile complete — go to onboarding (vehicle + subscription check)
          return _AuthState.needsOnboarding;
        }
      }
    } catch (_) {}

    return _AuthState.profileIncomplete;
  }
}

enum _AuthState { loggedOut, profileIncomplete, needsOnboarding, loggedIn }

// ── Route wrappers that need data from route arguments ──────────────────────

class _ViewDashboardWrapper extends StatelessWidget {
  const _ViewDashboardWrapper();

  @override
  Widget build(BuildContext context) {
    final data = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    if (data == null) {
      return const Scaffold(body: Center(child: Text('No login data')));
    }
    // If location not set yet, show location setup as onboarding step
    final locationSet = data['location_set'] as bool? ?? false;
    final aptId = data['apartment_id'] as String?;
    if (!locationSet && aptId != null) {
      return _LocationOnboardingWrapper(loginData: data, apartmentId: aptId);
    }
    return ViewDashboardPage(loginData: data);
  }
}

class _SlotSelectionWrapper extends StatelessWidget {
  const _SlotSelectionWrapper();

  @override
  Widget build(BuildContext context) {
    final sub = ModalRoute.of(context)?.settings.arguments;
    if (sub == null || sub is! Subscription) {
      return const Scaffold(body: Center(child: Text('No subscription data')));
    }
    return SlotSelectionPage(
      subscriptionId: sub.id,
      initialSlot1: sub.slotPreference,
      initialSlot2: sub.slotPreference2,
    );
  }
}

class _DaySelectionWrapper extends StatelessWidget {
  const _DaySelectionWrapper();

  @override
  Widget build(BuildContext context) {
    final sub = ModalRoute.of(context)?.settings.arguments;
    if (sub == null || sub is! Subscription) {
      return const Scaffold(body: Center(child: Text('No subscription data')));
    }
    return DaySelectionPage(
      subscriptionId: sub.id,
      initialDays: sub.preferredDays,
    );
  }
}

class _UpgradeWrapper extends StatelessWidget {
  const _UpgradeWrapper();

  @override
  Widget build(BuildContext context) {
    return const UpgradePage();
  }
}

// ── Splash ───────────────────────────────────────────────────────────────────

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppTheme.primary,
      body: Center(child: CircularProgressIndicator(color: Colors.white)),
    );
  }
}

// ── Location onboarding for secretary ────────────────────────────────────────

class _LocationOnboardingWrapper extends StatefulWidget {
  final Map<String, dynamic> loginData;
  final String apartmentId;
  const _LocationOnboardingWrapper(
      {required this.loginData, required this.apartmentId});

  @override
  State<_LocationOnboardingWrapper> createState() =>
      _LocationOnboardingWrapperState();
}

class _LocationOnboardingWrapperState
    extends State<_LocationOnboardingWrapper> {
  bool _locationDone = false;

  @override
  Widget build(BuildContext context) {
    if (_locationDone) {
      // Update loginData with location_set = true so it doesn't loop
      final updated = Map<String, dynamic>.from(widget.loginData);
      updated['location_set'] = true;
      return ViewDashboardPage(loginData: updated);
    }
    return Scaffold(
      body: Stack(
        children: [
          ApartmentLocationSetup(
            apartmentId: widget.apartmentId,
            existingData: widget.loginData,
            onSaved: () {
              if (mounted) setState(() => _locationDone = true);
            },
          ),
          // Skip button at top
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 8, right: 8),
                child: TextButton(
                  onPressed: () {
                    if (mounted) setState(() => _locationDone = true);
                  },
                  style: TextButton.styleFrom(
                    backgroundColor: Colors.white.withAlpha(200),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20)),
                  ),
                  child: const Text('Skip for now',
                      style: TextStyle(
                          color: Color(0xFF01102B),
                          fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
