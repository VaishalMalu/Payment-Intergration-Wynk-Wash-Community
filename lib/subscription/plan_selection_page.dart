import 'package:flutter/material.dart';
import '../core/models/subscription_plan.dart';
import '../core/services/auth_service.dart';
import '../core/services/subscription_service.dart';
import '../core/theme/theme.dart';
import 'payment_page.dart';

class PlanSelectionPage extends StatefulWidget {
  final String? vehicleId;
  const PlanSelectionPage({super.key, this.vehicleId});

  @override
  State<PlanSelectionPage> createState() => _PlanSelectionPageState();
}

class _PlanSelectionPageState extends State<PlanSelectionPage> {
  bool _loading = true;
  bool _isTrialEligible = false;
  Map<String, dynamic>? _basicPlanDb;

  @override
  void initState() {
    super.initState();
    _loadPlans();
  }

  Future<void> _loadPlans() async {
    try {
      final userId = AuthService().userId ?? '';
      final results = await Future.wait([
        SubscriptionService().getSubscriptionPlans(),
        SubscriptionService().hasEverSubscribed(userId),
      ]);
      final plans = results[0] as List<Map<String, dynamic>>;
      final hasSubscribed = results[1] as bool;

      // Find the basic plan from DB (plan_type = 'basic', duration = 'monthly')
      Map<String, dynamic>? basicPlan;
      for (final p in plans) {
        if ((p['plan_type'] as String? ?? '') == 'basic' &&
            (p['duration'] as String? ?? '') == 'monthly') {
          basicPlan = p;
          break;
        }
      }

      if (mounted) {
        setState(() {
          _basicPlanDb = basicPlan;
          _isTrialEligible = !hasSubscribed;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  int get _originalPrice => _basicPlanDb != null
      ? ((_basicPlanDb!['price'] as num) * 100).round()
      : PricingConfig.basicMonthlyOriginal;

  int get _trialPrice => _basicPlanDb != null && _basicPlanDb!['discounted_price'] != null
      ? ((_basicPlanDb!['discounted_price'] as num) * 100).round()
      : PricingConfig.basicMonthlyTrial;

  int get _displayPrice => _isTrialEligible ? _trialPrice : _originalPrice;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: const Text('Choose Your Plan')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _buildBody(),
    );
  }

  Widget _buildBody() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── BASIC PLAN (main active plan) ──────────────────────────────
          _BasicPlanCard(
            originalPrice: _originalPrice,
            displayPrice: _displayPrice,
            isTrialEligible: _isTrialEligible,
            onSubscribe: _goToPayment,
          ),

          const SizedBox(height: 24),

          // ── COMING SOON section label ──────────────────────────────────
          Row(children: [
            const Expanded(child: Divider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text('Coming Soon',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.grey.shade500)),
            ),
            const Expanded(child: Divider()),
          ]),
          const SizedBox(height: 12),

          // ── PRO PLAN (coming soon) ─────────────────────────────────────
          _ComingSoonPlanCard(
            planName: 'WynkWash Pro',
            tagline: '3 washes/week · Slot & day preference · Skip up to 3/month',
            price: '₹6,000/month',
          ),

          const SizedBox(height: 10),

          // (add more coming-soon plans here in future)
        ],
      ),
    );
  }

  void _goToPayment() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PaymentPage(
          planType: PlanType.basic,
          durationMonths: 1,
          amountInPaise: _displayPrice,
          vehicleId: widget.vehicleId,
        ),
      ),
    );
  }
}

// ── Basic Plan Card ──────────────────────────────────────────────────────────

class _BasicPlanCard extends StatelessWidget {
  final int originalPrice;
  final int displayPrice;
  final bool isTrialEligible;
  final VoidCallback onSubscribe;

  const _BasicPlanCard({
    required this.originalPrice,
    required this.displayPrice,
    required this.isTrialEligible,
    required this.onSubscribe,
  });

  String _fmt(int paise) => '₹${(paise / 100).toStringAsFixed(0)}';

  @override
  Widget build(BuildContext context) {
    final isTrial = isTrialEligible && displayPrice < originalPrice;

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF01102B), Color(0xFF1A3A6B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFF01102B).withAlpha(60),
              blurRadius: 12,
              offset: const Offset(0, 4))
        ],
      ),
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.local_car_wash, color: Colors.amber, size: 28),
                  const SizedBox(width: 10),
                  const Text('WynkWash Basic',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w900)),
                  const SizedBox(width: 8),
                  if (isTrial)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                          color: Colors.orange, borderRadius: BorderRadius.circular(20)),
                      child: const Text('TRIAL OFFER',
                          style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              color: Colors.white)),
                    ),
                ]),
                const SizedBox(height: 6),
                const Text('Alternate day wash · No timing preference',
                    style: TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _chip(Icons.calendar_today, 'Alternate days'),
                    _chip(Icons.autorenew, 'Auto-scheduled'),
                    _chip(Icons.photo_camera_outlined, 'Before & after photos'),
                    _chip(Icons.apartment_outlined, 'Coordinator assigned'),
                  ],
                ),
                const SizedBox(height: 20),
                // Price row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (isTrial) ...[
                        Text(
                          _fmt(originalPrice),
                          style: const TextStyle(
                              decoration: TextDecoration.lineThrough,
                              color: Colors.white54,
                              fontSize: 14),
                        ),
                        const SizedBox(height: 2),
                      ],
                      Text(_fmt(displayPrice),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 36,
                              fontWeight: FontWeight.w900)),
                      Text(isTrial ? '/first month (50% off)' : '/month',
                          style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    ]),
                    const Spacer(),
                    if (isTrial)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                            color: Colors.green.shade400,
                            borderRadius: BorderRadius.circular(12)),
                        child: Text(
                          'Save ${_fmt(originalPrice - displayPrice)}',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 13),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),

          // How it works info
          Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(children: [
              Icon(Icons.info_outline, color: Colors.white70, size: 16),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Your car gets washed every other day — wash day, rest day, wash day. '
                  'Schedule auto-generated from tomorrow. No timing preference needed.',
                  style: TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ),
            ]),
          ),

          // Subscribe button
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            child: SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: onSubscribe,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.amber,
                  foregroundColor: const Color(0xFF01102B),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(
                  isTrial
                      ? 'Start Trial for ${_fmt(displayPrice)}'
                      : 'Subscribe for ${_fmt(displayPrice)}',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w900),
                ),
              ),
            ),
          ),

          // Trial note
          if (isTrial)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: Colors.orange.withAlpha(40),
                    borderRadius: BorderRadius.circular(10)),
                child: const Row(children: [
                  Icon(Icons.celebration_outlined, size: 14, color: Colors.orange),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'First month at 50% off — ₹3,000 instead of ₹6,000. Trial offer for new subscribers only.',
                      style: TextStyle(fontSize: 11, color: Colors.orange),
                    ),
                  ),
                ]),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: Colors.white.withAlpha(15),
                    borderRadius: BorderRadius.circular(10)),
                child: const Row(children: [
                  Icon(Icons.info_outline, size: 14, color: Colors.white54),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Trial offer is for first-time subscribers only.',
                      style: TextStyle(fontSize: 11, color: Colors.white54),
                    ),
                  ),
                ]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(30),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: Colors.white, size: 13),
          const SizedBox(width: 4),
          Text(label,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600)),
        ]),
      );
}

// ── Coming Soon Plan Card ────────────────────────────────────────────────────

class _ComingSoonPlanCard extends StatelessWidget {
  final String planName;
  final String tagline;
  final String price;

  const _ComingSoonPlanCard({
    required this.planName,
    required this.tagline,
    required this.price,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(children: [
        const Icon(Icons.local_car_wash, color: Colors.grey, size: 28),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(planName,
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: Colors.grey.shade600)),
            const SizedBox(height: 3),
            Text(tagline,
                style: TextStyle(fontSize: 11, color: Colors.grey.shade400)),
            const SizedBox(height: 4),
            Text(price,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey.shade400)),
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Text('Coming Soon',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey.shade500)),
        ),
      ]),
    );
  }
}
