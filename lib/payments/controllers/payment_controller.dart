import 'package:flutter/foundation.dart';
import '../../core/models/subscription_plan.dart';
import '../controllers/payment_state.dart';
import '../services/payment_service.dart';

class PaymentController extends ChangeNotifier {
  PaymentController({PaymentService? service})
      : _service = service ?? PaymentService();

  final PaymentService _service;
  PaymentState _state = const PaymentState();
  PaymentState get state => _state;

  void disposeCheckout() => _service.dispose();

  Future<void> startSubscriptionPayment({
    required PlanType planType,
    required int durationMonths,
    required int amountInPaise,
    String? vehicleId,
  }) async {
    if (_state.isProcessing) return;

    _state = _state.copyWith(
      phase: PaymentPhase.creatingOrder,
      clearError: true,
    );
    notifyListeners();

    await _service.payForSubscription(
      planType: planType.value,
      durationMonths: durationMonths,
      vehicleId: vehicleId,
      description:
          '${planType.displayName} · $durationMonths month(s) · ₹${(amountInPaise / 100).toStringAsFixed(0)}',
      onPhaseChange: (phase) {
        switch (phase) {
          case 'creatingOrder':
            _state = _state.copyWith(phase: PaymentPhase.creatingOrder, clearError: true);
          case 'checkoutOpen':
            _state = _state.copyWith(phase: PaymentPhase.checkoutOpen, clearError: true);
          case 'verifying':
            _state = _state.copyWith(phase: PaymentPhase.verifying, clearError: true);
          case 'cancelled':
            _state = const PaymentState(phase: PaymentPhase.idle);
        }
        notifyListeners();
      },
      onVerified: (result) {
        _state = PaymentState(
          phase: PaymentPhase.success,
          result: result,
          extended: result.extended,
        );
        notifyListeners();
      },
      onFailure: (error) {
        _state = PaymentState(
          phase: PaymentPhase.failed,
          errorMessage: error,
        );
        notifyListeners();
      },
      onCancelled: () {
        _state = const PaymentState(phase: PaymentPhase.idle);
        notifyListeners();
      },
    );
  }

  void retry({
    required PlanType planType,
    required int durationMonths,
    required int amountInPaise,
    String? vehicleId,
  }) {
    startSubscriptionPayment(
      planType: planType,
      durationMonths: durationMonths,
      amountInPaise: amountInPaise,
      vehicleId: vehicleId,
    );
  }

  void reset() {
    _state = const PaymentState();
    notifyListeners();
  }
}
