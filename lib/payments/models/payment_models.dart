class PaymentOrderModel {
  final String orderId;
  final int amount;
  final String currency;
  final String key;
  final String receipt;
  final PaymentPrefill prefill;

  const PaymentOrderModel({
    required this.orderId,
    required this.amount,
    required this.currency,
    required this.key,
    required this.receipt,
    required this.prefill,
  });

  factory PaymentOrderModel.fromJson(Map<String, dynamic> json) => PaymentOrderModel(
        orderId: json['order_id'] as String,
        amount: json['amount'] as int,
        currency: json['currency'] as String? ?? 'INR',
        key: json['key'] as String,
        receipt: json['receipt'] as String? ?? '',
        prefill: PaymentPrefill.fromJson(
          (json['prefill'] as Map<String, dynamic>?) ?? {},
        ),
      );
}

class PaymentPrefill {
  final String email;
  final String contact;
  final String name;

  const PaymentPrefill({
    this.email = '',
    this.contact = '',
    this.name = '',
  });

  factory PaymentPrefill.fromJson(Map<String, dynamic> json) => PaymentPrefill(
        email: json['email'] as String? ?? '',
        contact: json['contact'] as String? ?? '',
        name: json['name'] as String? ?? '',
      );
}

class VerifyPaymentModel {
  final String paymentId;
  final String orderId;
  final String signature;

  const VerifyPaymentModel({
    required this.paymentId,
    required this.orderId,
    required this.signature,
  });

  Map<String, dynamic> toJson() => {
        'razorpay_payment_id': paymentId,
        'razorpay_order_id': orderId,
        'razorpay_signature': signature,
      };
}

class PaymentTransactionModel {
  final String id;
  final String? subscriptionId;
  final String provider;
  final String providerOrderId;
  final String? providerPaymentId;
  final int amount;
  final String currency;
  final String status;
  final String purpose;
  final DateTime createdAt;

  const PaymentTransactionModel({
    required this.id,
    this.subscriptionId,
    required this.provider,
    required this.providerOrderId,
    this.providerPaymentId,
    required this.amount,
    required this.currency,
    required this.status,
    required this.purpose,
    required this.createdAt,
  });

  factory PaymentTransactionModel.fromJson(Map<String, dynamic> json) =>
      PaymentTransactionModel(
        id: json['id'] as String,
        subscriptionId: json['subscription_id'] as String?,
        provider: json['provider'] as String? ?? 'razorpay',
        providerOrderId: json['provider_order_id'] as String,
        providerPaymentId: json['provider_payment_id'] as String?,
        amount: json['amount'] as int,
        currency: json['currency'] as String? ?? 'INR',
        status: json['status'] as String? ?? 'pending',
        purpose: json['purpose'] as String? ?? 'subscription',
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
            DateTime.now(),
      );

  String get formattedAmount => '₹${(amount / 100).toStringAsFixed(0)}';
}

class PaymentVerifyResult {
  final bool success;
  final bool duplicate;
  final bool extended;
  final Map<String, dynamic>? subscription;
  final PaymentTransactionModel? transaction;
  final int washDaysGenerated;

  const PaymentVerifyResult({
    required this.success,
    this.duplicate = false,
    this.extended = false,
    this.subscription,
    this.transaction,
    this.washDaysGenerated = 0,
  });

  factory PaymentVerifyResult.fromJson(Map<String, dynamic> json) =>
      PaymentVerifyResult(
        success: json['success'] as bool? ?? false,
        duplicate: json['duplicate'] as bool? ?? false,
        extended: json['extended'] as bool? ?? false,
        subscription: json['subscription'] as Map<String, dynamic>?,
        transaction: json['payment_transaction'] != null
            ? PaymentTransactionModel.fromJson(
                json['payment_transaction'] as Map<String, dynamic>,
              )
            : null,
        washDaysGenerated: json['wash_days_generated'] as int? ?? 0,
      );
}
