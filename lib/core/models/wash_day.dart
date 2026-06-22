class WashDay {
  final String id;
  final String subscriptionId;
  final DateTime washDate;
  final String status; // scheduled | completed | skipped

  const WashDay({
    required this.id,
    required this.subscriptionId,
    required this.washDate,
    required this.status,
  });

  bool get isScheduled => status == 'scheduled';
  bool get isCompleted => status == 'completed';
  bool get isSkipped => status == 'skipped';

  factory WashDay.fromJson(Map<String, dynamic> j) => WashDay(
        id: j['id'] as String,
        subscriptionId: j['subscription_id'] as String,
        washDate: DateTime.parse(j['wash_date'] as String),
        status: j['status'] as String,
      );
}
