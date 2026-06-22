import '../models/payment_models.dart';
import '../repositories/payment_repository.dart';
import '../../core/services/user_profile_service.dart';
import 'razorpay_checkout_service.dart';

typedef PaymentVerifiedCallback = void Function(PaymentVerifyResult result);
typedef PaymentErrorCallback = void Function(String error);
typedef PaymentPhaseCallback = void Function(String phase);

/// Orchestrates order creation, Razorpay checkout, and server verification.
class PaymentService {
  static final PaymentService _i = PaymentService._();
  factory PaymentService() => _i;
  PaymentService._();

  final PaymentRepository _repository = PaymentRepository();
  final RazorpayCheckoutService _checkout = RazorpayCheckoutService();

  PaymentRepository get repository => _repository;

  void dispose() => _checkout.dispose();

  Future<void> payForSubscription({
    required String planType,
    required int durationMonths,
    required String description,
    String? vehicleId,
    required PaymentVerifiedCallback onVerified,
    required PaymentErrorCallback onFailure,
    void Function()? onCancelled,
    PaymentPhaseCallback? onPhaseChange,
  }) async {
    try {
      onPhaseChange?.call('creatingOrder');
      await UserProfileService().syncCommunityUserBeforePayment(vehicleId: vehicleId);
      final order = await _repository.createOrder(
        planType: planType,
        durationMonths: durationMonths,
        vehicleId: vehicleId,
      );

      onPhaseChange?.call('checkoutOpen');
      await _checkout.openCheckout(
        order: order,
        description: description,
        onSuccess: (payment) async {
          try {
            onPhaseChange?.call('verifying');
            final result = await _repository.verifyPayment(
              payment: payment,
              planType: planType,
              durationMonths: durationMonths,
              vehicleId: vehicleId,
            );
            onVerified(result);
          } catch (e) {
            onFailure(e.toString());
          }
        },
        onFailure: (message, {code}) {
          if (code == 2) {
            onPhaseChange?.call('cancelled');
            onCancelled?.call();
          } else {
            onFailure(message);
          }
        },
        onDismiss: () {
          onPhaseChange?.call('cancelled');
          onCancelled?.call();
        },
      );
    } catch (e) {
      onFailure(e.toString());
    }
  }
}
