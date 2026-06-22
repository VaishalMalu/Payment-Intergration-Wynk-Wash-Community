import 'package:supabase_flutter/supabase_flutter.dart';

class RealtimeService {
  static final RealtimeService _i = RealtimeService._();
  factory RealtimeService() => _i;
  RealtimeService._();

  final _supabase = Supabase.instance.client;
  RealtimeChannel? _channel;

  void subscribeToWorkerUpdates(
    String apartmentId,
    void Function(String event, Map<String, dynamic> payload) onEvent,
  ) {
    _channel?.unsubscribe();

    _channel = _supabase
        .channel('worker_updates_$apartmentId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'apartment_workers',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'apartment_id',
            value: apartmentId,
          ),
          callback: (payload) => onEvent('apartment_workers', payload.newRecord),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'worker_access_log',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'apartment_id',
            value: apartmentId,
          ),
          callback: (payload) => onEvent('worker_access_log', payload.newRecord),
        )
        .subscribe();
  }

  void unsubscribe() {
    _channel?.unsubscribe();
    _channel = null;
  }
}
