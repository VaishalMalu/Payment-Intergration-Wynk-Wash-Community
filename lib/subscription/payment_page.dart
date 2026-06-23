import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/models/subscription_plan.dart';
import '../../core/theme/theme.dart';
import '../payments/controllers/payment_controller.dart';
import '../payments/controllers/payment_state.dart';
import '../payments/widgets/payment_failed_view.dart';
import '../payments/widgets/payment_loading_overlay.dart';
import '../payments/widgets/payment_success_view.dart';

/// Secure subscription payment — order + verify via Supabase Edge Functions.
class PaymentPage extends StatefulWidget {
  final PlanType planType;
  final int durationMonths;
  final int amountInPaise;
  final String? vehicleId;
  final bool autoStart;

  const PaymentPage({
    super.key,
    required this.planType,
    required this.durationMonths,
    required this.amountInPaise,
    this.vehicleId,
    this.autoStart = true,
  });

  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  late final PaymentController _controller;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = PaymentController();
    _controller.addListener(_onStateChanged);
    if (widget.autoStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startPayment());
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onStateChanged);
    _controller.disposeCheckout();
    super.dispose();
  }

  void _startPayment() {
    if (_started) return;
    _started = true;
    _controller.startSubscriptionPayment(
      planType: widget.planType,
      durationMonths: widget.durationMonths,
      amountInPaise: widget.amountInPaise,
      vehicleId: widget.vehicleId,
    );
  }

  void _onStateChanged() {
    if (!mounted) return;
    setState(() {});

    final state = _controller.state;
    if (state.phase == PaymentPhase.success) {
      _completeOnboarding();
    }
    if (state.phase == PaymentPhase.failed && state.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(state.errorMessage!),
          backgroundColor: Colors.redAccent,
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }

  Future<void> _completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_complete', true);
  }

  void _goHome() {
    Navigator.of(context).pushNamedAndRemoveUntil('/home', (_) => false);
  }

  String _fmt(int paise) => '₹${(paise / 100).toStringAsFixed(0)}';

  String get _loadingMessage {
    switch (_controller.state.phase) {
      case PaymentPhase.creatingOrder:
        return 'Creating secure payment order…';
      case PaymentPhase.verifying:
        return 'Verifying payment with server…';
      case PaymentPhase.checkoutOpen:
        return 'Opening Razorpay checkout…';
      default:
        return 'Processing…';
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _controller.state;
    final totalWashes = PricingConfig.totalWashes(widget.planType, widget.durationMonths);

    if (state.phase == PaymentPhase.success) {
      return Scaffold(
        backgroundColor: AppTheme.surface,
        body: PaymentSuccessView(
          extended: state.extended,
          onContinue: _goHome,
        ),
      );
    }

    if (state.phase == PaymentPhase.failed) {
      return Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: AppBar(title: const Text('Payment')),
        body: PaymentFailedView(
          message: state.errorMessage ?? 'Something went wrong',
          onRetry: () {
            _started = false;
            _controller.retry(
              planType: widget.planType,
              durationMonths: widget.durationMonths,
              amountInPaise: widget.amountInPaise,
              vehicleId: widget.vehicleId,
            );
            _started = true;
          },
          onCancel: () => Navigator.pop(context),
          onContactSupport: () => Navigator.pushNamed(
            context,
            '/support',
            arguments:
                'Payment issue: ${state.errorMessage ?? "verification failed"}',
          ),
        ),
      );
    }

    final showOverlay = state.phase == PaymentPhase.creatingOrder ||
        state.phase == PaymentPhase.verifying;

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('Confirm Payment'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'Payment history',
            onPressed: () => Navigator.pushNamed(context, '/payments/history'),
          ),
        ],
      ),
      body: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Spacer(),
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.local_car_wash, size: 48, color: AppTheme.accent),
                      const SizedBox(height: 16),
                      Text(widget.planType.displayName,
                          style: const TextStyle(
                              fontSize: 22, fontWeight: FontWeight.w900, color: AppTheme.primary)),
                      const SizedBox(height: 4),
                      Text(
                        '${widget.durationMonths} ${widget.durationMonths == 1 ? 'Month' : 'Months'} · $totalWashes Washes',
                        style: const TextStyle(color: Colors.grey),
                      ),
                      const SizedBox(height: 20),
                      const Divider(),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Total Amount', style: TextStyle(fontWeight: FontWeight.w600)),
                          Text(_fmt(widget.amountInPaise),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900, fontSize: 20, color: AppTheme.accent)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.lock_outline, size: 16, color: Colors.blue),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                state.phase == PaymentPhase.checkoutOpen
                                    ? 'Complete payment in the Razorpay window.'
                                    : 'Secured by Razorpay. Payment verified server-side before activation.',
                                style: const TextStyle(fontSize: 12, color: Colors.blue),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  height: 55,
                  child: ElevatedButton(
                    onPressed: state.isProcessing ? null : _startPayment,
                    child: state.isProcessing
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          )
                        : Text(
                            state.phase == PaymentPhase.checkoutOpen
                                ? 'Reopen Razorpay'
                                : 'Confirm & Pay ${_fmt(widget.amountInPaise)}',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
          if (showOverlay) PaymentLoadingOverlay(message: _loadingMessage),
        ],
      ),
    );
  }
}
