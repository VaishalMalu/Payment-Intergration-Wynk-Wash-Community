import 'package:flutter_test/flutter_test.dart';
import 'package:wynk_community/payments/models/payment_models.dart';

void main() {
  group('PaymentOrderModel', () {
    test('parses create-order response', () {
      final order = PaymentOrderModel.fromJson({
        'order_id': 'order_abc123',
        'amount': 300000,
        'currency': 'INR',
        'key': 'rzp_test_key',
        'receipt': 'wynk_receipt',
        'prefill': {'email': 'a@b.com', 'contact': '+919999999999', 'name': 'Test'},
      });

      expect(order.orderId, 'order_abc123');
      expect(order.amount, 300000);
      expect(order.currency, 'INR');
      expect(order.prefill.email, 'a@b.com');
    });
  });

  group('VerifyPaymentModel', () {
    test('serializes to verify-payment payload keys', () {
      const model = VerifyPaymentModel(
        paymentId: 'pay_123',
        orderId: 'order_456',
        signature: 'sig_789',
      );
      expect(model.toJson()['razorpay_payment_id'], 'pay_123');
      expect(model.toJson()['razorpay_order_id'], 'order_456');
      expect(model.toJson()['razorpay_signature'], 'sig_789');
    });
  });

  group('PaymentVerifyResult', () {
    test('parses success response', () {
      final result = PaymentVerifyResult.fromJson({
        'success': true,
        'extended': false,
        'wash_days_generated': 15,
        'subscription': {'id': 'sub-1', 'status': 'active'},
      });
      expect(result.success, isTrue);
      expect(result.washDaysGenerated, 15);
      expect(result.subscription?['status'], 'active');
    });

    test('parses duplicate verification', () {
      final result = PaymentVerifyResult.fromJson({
        'success': true,
        'duplicate': true,
      });
      expect(result.duplicate, isTrue);
    });
  });

  group('PaymentTransactionModel', () {
    test('formats amount in INR', () {
      final tx = PaymentTransactionModel.fromJson({
        'id': 'tx-1',
        'provider_order_id': 'order_1',
        'amount': 300000,
        'currency': 'INR',
        'status': 'captured',
        'purpose': 'subscription',
        'created_at': '2026-06-21T10:00:00Z',
      });
      expect(tx.formattedAmount, '₹3000');
    });
  });
}
