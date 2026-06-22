import 'package:flutter_test/flutter_test.dart';
import 'package:wynk_community/payments/controllers/payment_state.dart';

void main() {
  test('PaymentState.isProcessing reflects active phases', () {
    expect(const PaymentState().isProcessing, isFalse);
    expect(
      const PaymentState(phase: PaymentPhase.creatingOrder).isProcessing,
      isTrue,
    );
    expect(
      const PaymentState(phase: PaymentPhase.checkoutOpen).isProcessing,
      isFalse,
    );
    expect(
      const PaymentState(phase: PaymentPhase.verifying).isProcessing,
      isTrue,
    );
    expect(
      const PaymentState(phase: PaymentPhase.success).isProcessing,
      isFalse,
    );
  });

  test('PaymentState.copyWith clears error when requested', () {
    const state = PaymentState(phase: PaymentPhase.failed, errorMessage: 'err');
    final next = state.copyWith(phase: PaymentPhase.idle, clearError: true);
    expect(next.errorMessage, isNull);
    expect(next.phase, PaymentPhase.idle);
  });
}
