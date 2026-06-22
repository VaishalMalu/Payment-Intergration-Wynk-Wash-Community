import 'package:flutter_test/flutter_test.dart';
import 'package:wynk_community/core/services/subscription_service.dart';

void main() {
  group('SubscriptionService.isPaymentVerified', () {
    test('rejects mock payment ids', () {
      expect(
        SubscriptionService.isPaymentVerified({
          'status': 'active',
          'payment_id': 'mock_pay_123456',
        }),
        isFalse,
      );
    });

    test('rejects missing payment id', () {
      expect(
        SubscriptionService.isPaymentVerified({'status': 'active'}),
        isFalse,
      );
    });

    test('accepts real razorpay payment id', () {
      expect(
        SubscriptionService.isPaymentVerified({
          'status': 'active',
          'provider_payment_id': 'pay_Real123',
          'payment_status': 'captured',
        }),
        isTrue,
      );
    });

    test('rejects failed payment status', () {
      expect(
        SubscriptionService.isPaymentVerified({
          'status': 'active',
          'payment_id': 'pay_123',
          'payment_status': 'failed',
        }),
        isFalse,
      );
    });
  });
}
