import 'subscription_plan.dart';

class Subscription {
  final String id;
  final String userId;
  final String apartmentId;
  final PlanType planType;
  final int durationMonths;
  final DateTime startDate;
  final DateTime endDate;
  final String status; // active | expired | cancelled
  final int totalWashes;
  final int washesTaken;
  final int amountPaid; // paise
  final String? paymentId;
  final String? slotPreference;
  final String? slotPreference2;
  final List<String> preferredDays;
  final DateTime createdAt;

  const Subscription({
    required this.id,
    required this.userId,
    required this.apartmentId,
    required this.planType,
    required this.durationMonths,
    required this.startDate,
    required this.endDate,
    required this.status,
    required this.totalWashes,
    required this.washesTaken,
    required this.amountPaid,
    this.paymentId,
    this.slotPreference,
    this.slotPreference2,
    this.preferredDays = const [],
    required this.createdAt,
  });

  bool get isActive => status == 'active';
  bool get isExpired => status == 'expired';
  int get washesRemaining => totalWashes - washesTaken;

  factory Subscription.fromJson(Map<String, dynamic> j) => Subscription(
        id: j['id'] as String,
        userId: j['user_id'] as String,
        apartmentId: j['apartment_id'] as String? ?? '',
        planType: PlanTypeX.fromString(j['plan_type'] as String? ?? 'basic'),
        durationMonths: j['duration_months'] as int? ??
            _durationToMonths(j['duration'] as String? ?? 'monthly'),
        startDate: DateTime.tryParse(j['start_date'] as String? ?? '') ?? DateTime.now(),
        endDate: DateTime.tryParse(j['end_date'] as String? ?? '') ?? DateTime.now().add(const Duration(days: 30)),
        status: j['status'] as String? ?? 'active',
        totalWashes: j['total_washes'] as int? ?? 0,
        washesTaken: j['washes_used'] as int? ?? j['washes_taken'] as int? ?? 0,
        amountPaid: j['amount_paid'] as int? ??
            ((j['price_paid'] as num?)?.toDouble() ?? 0.0).round() * 100,
        paymentId: j['payment_id'] as String?,
        slotPreference: j['slot_preference'] as String?,
        slotPreference2: j['slot_preference_2'] as String?,
        preferredDays: (j['preferred_days'] as List?)
                ?.map((e) => e as String)
                .toList() ??
            [],
        createdAt: DateTime.tryParse(j['created_at'] as String? ?? '') ?? DateTime.now(),
      );

  static int _durationToMonths(String d) {
    switch (d) {
      case 'quarterly':   return 3;
      case 'half_yearly': return 6;
      case 'biannual':    return 6;
      case 'yearly':      return 12;
      case 'annual':      return 12;
      default:            return 1;
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'apartment_id': apartmentId,
        'plan_type': planType.value,
        'duration_months': durationMonths,
        'start_date': startDate.toIso8601String().split('T').first,
        'end_date': endDate.toIso8601String().split('T').first,
        'status': status,
        'total_washes': totalWashes,
        'washes_taken': washesTaken,
        'amount_paid': amountPaid,
        'payment_id': paymentId,
        'slot_preference': slotPreference,
        'slot_preference_2': slotPreference2,
        'preferred_days': preferredDays,
      };
}
