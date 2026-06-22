import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

@JS('wynkOpenRazorpay')
external void _wynkOpenRazorpay(
  JSString optionsJson,
  JSFunction onSuccess,
  JSFunction onFailure,
);

Future<void> openRazorpayWebCheckout({
  required Map<String, dynamic> options,
  required void Function(Map<String, dynamic> response) onSuccess,
  required void Function(String message, {int? code}) onFailure,
}) async {
  final completer = Completer<void>();
  var handled = false;

  void success(JSString responseJson) {
    if (handled) return;
    handled = true;
    try {
      final map = jsonDecode(responseJson.toDart) as Map<String, dynamic>;
      onSuccess(map);
      if (!completer.isCompleted) completer.complete();
    } catch (e) {
      onFailure('Invalid payment response');
      if (!completer.isCompleted) completer.complete();
    }
  }

  void failure(JSString errorJson) {
    if (handled) return;
    handled = true;
    try {
      final map = jsonDecode(errorJson.toDart) as Map<String, dynamic>;
      final code = map['code'] as int?;
      final message = map['message'] as String? ?? 'Payment failed';
      onFailure(message, code: code);
    } catch (_) {
      onFailure(errorJson.toDart);
    }
    if (!completer.isCompleted) completer.complete();
  }

  _wynkOpenRazorpay(
    jsonEncode(options).toJS,
    success.toJS,
    failure.toJS,
  );

  return completer.future;
}
