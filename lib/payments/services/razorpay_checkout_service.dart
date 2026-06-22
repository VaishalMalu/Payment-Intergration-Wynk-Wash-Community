import 'package:flutter/foundation.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import '../models/payment_models.dart';
import 'razorpay_web_checkout_stub.dart'
    if (dart.library.html) 'razorpay_web_checkout_web.dart';

typedef CheckoutSuccess = void Function(VerifyPaymentModel payment);
typedef CheckoutFailure = void Function(String message, {int? code});
typedef CheckoutDismiss = void Function();

/// Opens Razorpay Standard Checkout on Android, iOS, and Web.
class RazorpayCheckoutService {
  Razorpay? _razorpay;
  CheckoutSuccess? _onSuccess;
  CheckoutFailure? _onFailure;
  CheckoutDismiss? _onDismiss;

  void dispose() {
    _razorpay?.clear();
    _razorpay = null;
  }

  Map<String, dynamic> _buildOptions(PaymentOrderModel order, String description) {
    return {
      'key': order.key,
      'amount': order.amount,
      'currency': order.currency,
      'name': 'WynkWash Community',
      'description': description,
      'order_id': order.orderId,
      'timeout': 300,
      'prefill': {
        'contact': order.prefill.contact,
        'email': order.prefill.email,
        'name': order.prefill.name,
      },
      'theme': {'color': '#01102B'},
      'modal': {'confirm_close': true},
      'retry': {'enabled': true, 'max_count': 4},
    };
  }

  Future<void> openCheckout({
    required PaymentOrderModel order,
    required String description,
    required CheckoutSuccess onSuccess,
    required CheckoutFailure onFailure,
    CheckoutDismiss? onDismiss,
  }) async {
    _onSuccess = onSuccess;
    _onFailure = onFailure;
    _onDismiss = onDismiss;

    final options = _buildOptions(order, description);

    if (kIsWeb) {
      debugPrint('[Razorpay] Opening web checkout for order ${order.orderId}');
      await openRazorpayWebCheckout(
        options: options,
        onSuccess: (response) {
          onSuccess(VerifyPaymentModel(
            paymentId: response['razorpay_payment_id'] as String? ?? '',
            orderId: response['razorpay_order_id'] as String? ?? order.orderId,
            signature: response['razorpay_signature'] as String? ?? '',
          ));
        },
        onFailure: (message, {code}) {
          if (code == 2) {
            onDismiss?.call();
            onFailure(message, code: code);
          } else {
            onFailure(message, code: code);
          }
        },
      );
      return;
    }

    _razorpay?.clear();
    _razorpay = Razorpay();
    _razorpay!
      ..on(Razorpay.EVENT_PAYMENT_SUCCESS, _handleSuccess)
      ..on(Razorpay.EVENT_PAYMENT_ERROR, _handleError)
      ..on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);

    debugPrint('[Razorpay] Opening mobile checkout for order ${order.orderId}');
    _razorpay!.open(options);
  }

  void _handleSuccess(PaymentSuccessResponse response) {
    _onSuccess?.call(VerifyPaymentModel(
      paymentId: response.paymentId ?? '',
      orderId: response.orderId ?? '',
      signature: response.signature ?? '',
    ));
  }

  void _handleError(PaymentFailureResponse response) {
    if (response.code == Razorpay.PAYMENT_CANCELLED) {
      _onDismiss?.call();
      _onFailure?.call('Payment cancelled', code: response.code);
      return;
    }
    _onFailure?.call(response.message ?? 'Payment failed', code: response.code);
  }

  void _handleExternalWallet(ExternalWalletResponse response) {
    debugPrint('[Razorpay] External wallet: ${response.walletName}');
  }
}
