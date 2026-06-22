import 'dart:math';

/// Legacy checkout API used by add-on services and resident bookings.
/// Subscription payments use `lib/payments/services/payment_service.dart`.
class PaymentService {
  static final PaymentService _i = PaymentService._();
  factory PaymentService() => _i;
  PaymentService._();

  Future<void> initiatePayment({
    required int amountInPaise,
    required String description,
    required void Function(String paymentId, String orderId) onSuccess,
    required void Function(String error) onFailure,
  }) async {
    // Add-on / booking Razorpay verify endpoints pending — mock preserved for dev UX
    await Future.delayed(const Duration(milliseconds: 500));
    final mockPaymentId = 'mock_pay_${Random().nextInt(999999).toString().padLeft(6, '0')}';
    final mockOrderId = 'mock_order_${Random().nextInt(999999).toString().padLeft(6, '0')}';
    onSuccess(mockPaymentId, mockOrderId);
  }
}
