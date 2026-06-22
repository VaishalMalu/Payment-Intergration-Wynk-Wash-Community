Future<void> openRazorpayWebCheckout({
  required Map<String, dynamic> options,
  required void Function(Map<String, dynamic> response) onSuccess,
  required void Function(String message, {int? code}) onFailure,
}) {
  throw UnsupportedError('Razorpay web checkout is only available on web');
}
