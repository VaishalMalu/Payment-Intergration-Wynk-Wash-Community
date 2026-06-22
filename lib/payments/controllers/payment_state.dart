import '../models/payment_models.dart';

enum PaymentPhase {
  idle,
  creatingOrder,
  checkoutOpen,
  verifying,
  success,
  failed,
  cancelled,
}

class PaymentState {
  final PaymentPhase phase;
  final String? errorMessage;
  final PaymentVerifyResult? result;
  final bool extended;

  const PaymentState({
    this.phase = PaymentPhase.idle,
    this.errorMessage,
    this.result,
    this.extended = false,
  });

  bool get isProcessing =>
      phase == PaymentPhase.creatingOrder ||
      phase == PaymentPhase.verifying;
      // checkoutOpen: Razorpay modal is visible — do not block with overlay

  PaymentState copyWith({
    PaymentPhase? phase,
    String? errorMessage,
    PaymentVerifyResult? result,
    bool? extended,
    bool clearError = false,
  }) =>
      PaymentState(
        phase: phase ?? this.phase,
        errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
        result: result ?? this.result,
        extended: extended ?? this.extended,
      );
}
