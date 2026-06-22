class ServiceRequest {
  final String id;
  final String userId;
  final String apartmentId;
  final String serviceId;
  final String vehicleId;
  final DateTime scheduledDate;
  final String? slotPreference;
  final String status; // pending | confirmed | in_progress | completed | cancelled
  final int amountPaid; // paise
  final String? paymentId;
  final String? workerId;
  final String? notes;
  final DateTime createdAt;

  const ServiceRequest({
    required this.id,
    required this.userId,
    required this.apartmentId,
    required this.serviceId,
    required this.vehicleId,
    required this.scheduledDate,
    this.slotPreference,
    required this.status,
    required this.amountPaid,
    this.paymentId,
    this.workerId,
    this.notes,
    required this.createdAt,
  });

  bool get isPending => status == 'pending';
  bool get isConfirmed => status == 'confirmed';
  bool get isWorkerAssigned => workerId != null;

  factory ServiceRequest.fromJson(Map<String, dynamic> j) => ServiceRequest(
        id: j['id'] as String,
        userId: j['user_id'] as String,
        apartmentId: j['apartment_id'] as String,
        serviceId: j['service_id'] as String,
        vehicleId: j['vehicle_id'] as String,
        scheduledDate: DateTime.parse(j['scheduled_date'] as String),
        slotPreference: j['slot_preference'] as String?,
        status: j['status'] as String,
        amountPaid: j['amount_paid'] as int,
        paymentId: j['payment_id'] as String?,
        workerId: j['worker_id'] as String?,
        notes: j['notes'] as String?,
        createdAt: DateTime.parse(j['created_at'] as String),
      );
}
