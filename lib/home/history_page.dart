import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../core/services/auth_service.dart';
import '../core/theme/theme.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  List<Map<String, dynamic>> _washHistory = [];
  List<Map<String, dynamic>> _serviceHistory = [];
  bool _loading = true;
  RealtimeChannel? _washChannel;
  RealtimeChannel? _serviceChannel;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
    _setupRealtime();
  }

  @override
  void dispose() {
    _washChannel?.unsubscribe();
    _serviceChannel?.unsubscribe();
    _tabs.dispose();
    super.dispose();
  }

  void _setupRealtime() {
    final userId = AuthService().userId;
    if (userId == null) return;

    // Realtime listener for service bookings (resident_booking table)
    _serviceChannel = Supabase.instance.client
        .channel('public:resident_booking:user_id=eq.$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'resident_booking',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (_) {
            final headers = {
              'apikey': SupabaseConfig.anonKey,
              'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
            };
            _loadServiceHistory(userId, headers);
          },
        )
        .subscribe();

    // Realtime listener for subscription wash days (subscription_wash_days table)
    _washChannel = Supabase.instance.client
        .channel('public:subscription_wash_days')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'subscription_wash_days',
          callback: (_) {
            final headers = {
              'apikey': SupabaseConfig.anonKey,
              'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
            };
            _loadWashHistory(userId, headers);
          },
        )
        .subscribe();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final userId = AuthService().userId;
    if (userId == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final headers = {
      'apikey': SupabaseConfig.anonKey,
      'Authorization':
          'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
    };

    await Future.wait([
      _loadWashHistory(userId, headers),
      _loadServiceHistory(userId, headers),
    ]);

    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadWashHistory(
      String userId, Map<String, String> headers) async {
    try {
      // Get all subscriptions for this user
      final subRes = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/community_subscriptions'
            '?user_id=eq.$userId&select=id,plan_type,status,start_date,end_date'
            '&order=created_at.desc'),
        headers: headers,
      );
      if (subRes.statusCode != 200) return;
      final subs = jsonDecode(subRes.body) as List;
      if (subs.isEmpty) {
        if (mounted) setState(() => _washHistory = []);
        return;
      }

      final subIds =
          subs.map((s) => '"${(s as Map)['id']}"').join(',');

      // Get completed wash days
      final wdRes = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/subscription_wash_days'
            '?subscription_id=in.($subIds)'
            '&status=in.(completed,skipped)'
            '&select=id,subscription_id,wash_date,status'
            '&order=wash_date.desc&limit=50'),
        headers: headers,
      );
      if (wdRes.statusCode != 200) return;
      final days = jsonDecode(wdRes.body) as List;

      // Attach plan_type to each wash day
      final subMap = {
        for (final s in subs) (s as Map)['id'] as String: s
      };
      final enriched = days.map((d) {
        final m = Map<String, dynamic>.from(d as Map);
        final sub = subMap[m['subscription_id']];
        m['plan_type'] = sub?['plan_type'];
        return m;
      }).toList();

      if (mounted) {
        setState(() => _washHistory = enriched);
      }
    } catch (_) {}
  }

  Future<void> _loadServiceHistory(
      String userId, Map<String, String> headers) async {
    try {
      final res = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/resident_booking'
            '?user_id=eq.$userId'
            '&select=id,slot_start,slot_end,status,total_amount,worker_id,vehicles,created_at'
            '&order=created_at.desc&limit=30'),
        headers: headers,
      );
      if (res.statusCode != 200) return;
      final list = jsonDecode(res.body) as List;
      if (mounted) {
        setState(() => _serviceHistory = list.cast());
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('History'),
        bottom: TabBar(
          controller: _tabs,
          labelColor: AppTheme.accent,
          unselectedLabelColor: Colors.grey,
          indicatorColor: AppTheme.accent,
          tabs: [
            Tab(text: 'Washes (${_washHistory.length})'),
            Tab(text: 'Services (${_serviceHistory.length})'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabs,
              children: [
                _WashHistoryTab(items: _washHistory),
                _ServiceHistoryTab(items: _serviceHistory),
              ],
            ),
    );
  }
}

// ── Wash history ──────────────────────────────────────────────────────────────

class _WashHistoryTab extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  const _WashHistoryTab({required this.items});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const _EmptyState(
          icon: Icons.local_car_wash_outlined, label: 'No wash history yet');
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final item = items[i];
        final status = item['status'] as String? ?? '';
        final date = item['wash_date'] as String? ?? '';
        final plan = item['plan_type'] as String? ?? '';
        final isCompleted = status == 'completed';

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isCompleted
                    ? Colors.green.withAlpha(20)
                    : Colors.orange.withAlpha(20),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isCompleted ? Icons.check_circle : Icons.cancel_outlined,
                color: isCompleted ? Colors.green : Colors.orange,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_formatDate(date),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: AppTheme.primary)),
                    Text(
                      plan == 'ultra_pro' ? 'Ultra Pro' : plan == 'pro' ? 'Pro' : 'Ultra',
                      style:
                          const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ]),
            ),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isCompleted
                    ? Colors.green.shade50
                    : Colors.orange.shade50,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                isCompleted ? 'Completed' : 'Skipped',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isCompleted
                        ? Colors.green.shade700
                        : Colors.orange.shade700),
              ),
            ),
          ]),
        );
      },
    );
  }

  String _formatDate(String iso) {
    try {
      final d = DateTime.parse(iso);
      const months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
      ];
      return '${d.day} ${months[d.month - 1]} ${d.year}';
    } catch (_) {
      return iso;
    }
  }
}

// ── Service history ───────────────────────────────────────────────────────────

class _ServiceHistoryTab extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  const _ServiceHistoryTab({required this.items});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const _EmptyState(
          icon: Icons.car_repair_outlined,
          label: 'No service bookings yet');
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final item = items[i];
        final status = (item['status'] as String? ?? 'pending').toLowerCase();
        final slotStart = item['slot_start'] as String?;
        final amount = double.tryParse(item['total_amount']?.toString() ?? '0') ?? 0;

        // Parse vehicle info from vehicles JSONB array
        final vehiclesRaw = item['vehicles'];
        String vehicleLabel = 'Service Booking';
        if (vehiclesRaw is List && vehiclesRaw.isNotEmpty) {
          vehicleLabel = '${vehiclesRaw.length} vehicle${vehiclesRaw.length > 1 ? 's' : ''}';
        }

        final statusColor = status == 'completed'
            ? Colors.green
            : status == 'cancelled'
                ? Colors.red
                : status == 'in_progress'
                    ? Colors.blue
                    : status == 'confirmed'
                        ? Colors.indigo
                        : Colors.orange;

        final bookingId = item['id'] as String? ?? '';
        final bookingRef = bookingId.isNotEmpty ? bookingId.split('-').first.toUpperCase() : '';

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.accent.withAlpha(20),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.car_repair,
                  color: AppTheme.accent, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(vehicleLabel,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: AppTheme.primary)),
                      if (bookingRef.isNotEmpty)
                        Text(
                          '#$bookingRef',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade600,
                          ),
                        ),
                    ],
                  ),
                  if (slotStart != null)
                    Text(
                      _formatDateTime(slotStart),
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  if (amount > 0)
                    Text('₹${amount.toStringAsFixed(0)}',
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.accent)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: statusColor.withAlpha(20),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                status[0].toUpperCase() + status.substring(1).replaceAll('_', ' '),
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: statusColor),
              ),
            ),
          ]),
        );
      },
    );
  }

  String _formatDateTime(String iso) {
    try {
      final d = DateTime.parse(iso).toLocal();
      const months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
      ];
      final h = d.hour > 12 ? d.hour - 12 : (d.hour == 0 ? 12 : d.hour);
      final m = d.minute.toString().padLeft(2, '0');
      final period = d.hour >= 12 ? 'PM' : 'AM';
      return '${d.day} ${months[d.month - 1]} ${d.year} · $h:$m $period';
    } catch (_) {
      return iso;
    }
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String label;
  const _EmptyState({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 56, color: Colors.grey.shade300),
        const SizedBox(height: 12),
        Text(label,
            style: const TextStyle(color: Colors.grey, fontSize: 15)),
      ]),
    );
  }
}
