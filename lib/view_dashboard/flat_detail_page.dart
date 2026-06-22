import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../config/supabase_config.dart';
import '../core/models/vehicle.dart';
import '../core/theme/theme.dart';

class FlatDetailPage extends StatefulWidget {
  final Map<String, dynamic> user;

  const FlatDetailPage({super.key, required this.user});

  @override
  State<FlatDetailPage> createState() => _FlatDetailPageState();
}

class _FlatDetailPageState extends State<FlatDetailPage> {
  List<Vehicle> _vehicles = [];
  // upcoming wash assignment per vehicle license
  Map<String, Map<String, dynamic>> _assignmentByLicense = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final userId = widget.user['id'] as String?;
    if (userId == null) { setState(() => _loading = false); return; }
    try {
      final res = await http.get(
        Uri.parse('${SupabaseConfig.url}/rest/v1/vehicles?user_id=eq.$userId&status=eq.ACTIVE'),
        headers: {'apikey': SupabaseConfig.anonKey, 'Authorization': 'Bearer ${SupabaseConfig.anonKey}'},
      );
      if (res.statusCode == 200) {
        final list = jsonDecode(res.body) as List;
        _vehicles = list.map((e) => Vehicle.fromJson(e as Map<String, dynamic>)).toList();
      }
      // Load upcoming assignment for each vehicle
      await _loadUpcomingAssignments();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadUpcomingAssignments() async {
    if (_vehicles.isEmpty) return;
    final today = DateTime.now().toIso8601String().split('T')[0];
    final aptId = widget.user['apartment_id'] as String?;
    if (aptId == null) return;

    try {
      // Get nearest upcoming zone for this apartment
      final zoneRes = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/apartment_zones'
            '?apartment_id=eq.$aptId'
            '&session_date=gte.$today'
            '&coordinator_user_id=not.is.null'
            '&select=id,coordinator_user_id,session_date,start_time,end_time'
            '&order=session_date.asc&limit=1'),
        headers: {'apikey': SupabaseConfig.anonKey, 'Authorization': 'Bearer ${SupabaseConfig.anonKey}'},
      );
      if (zoneRes.statusCode != 200) return;
      final zones = jsonDecode(zoneRes.body) as List;
      if (zones.isEmpty) return;
      final zone = zones.first as Map<String, dynamic>;
      final zoneId = zone['id'] as String;
      final coordId = zone['coordinator_user_id'] as String?;
      final sessionDate = zone['session_date'] as String?;
      final isToday = sessionDate == today;

      // Fetch coordinator name
      String? coordName;
      if (coordId != null) {
        final cRes = await http.get(
          Uri.parse('${SupabaseConfig.url}/rest/v1/users?id=eq.$coordId&select=name'),
          headers: {'apikey': SupabaseConfig.anonKey, 'Authorization': 'Bearer ${SupabaseConfig.anonKey}'},
        );
        if (cRes.statusCode == 200) {
          final cl = jsonDecode(cRes.body) as List;
          if (cl.isNotEmpty) coordName = cl.first['name'] as String?;
        }
      }

      // For each vehicle, find its car task and worker
      final assignMap = <String, Map<String, dynamic>>{};
      for (final v in _vehicles) {
        final carRes = await http.get(
          Uri.parse(
              '${SupabaseConfig.url}/rest/v1/apartment_zone_cars'
              '?zone_id=eq.$zoneId&vehicle_number=eq.${v.license}'
              '&select=status,assigned_worker_id,qr_token'),
          headers: {'apikey': SupabaseConfig.anonKey, 'Authorization': 'Bearer ${SupabaseConfig.anonKey}'},
        );
        String? workerName;
        String? carStatus;
        String? qrToken;
        if (carRes.statusCode == 200) {
          final cars = jsonDecode(carRes.body) as List;
          if (cars.isNotEmpty) {
            final car = cars.first as Map<String, dynamic>;
            carStatus = car['status'] as String?;
            qrToken = car['qr_token'] as String?;
            final wId = car['assigned_worker_id'] as String?;
            if (wId != null) {
              final wRes = await http.get(
                Uri.parse('${SupabaseConfig.url}/rest/v1/users?id=eq.$wId&select=name'),
                headers: {'apikey': SupabaseConfig.anonKey, 'Authorization': 'Bearer ${SupabaseConfig.anonKey}'},
              );
              if (wRes.statusCode == 200) {
                final wl = jsonDecode(wRes.body) as List;
                if (wl.isNotEmpty) workerName = wl.first['name'] as String?;
              }
            }
          }
        }
        assignMap[v.license] = {
          'session_date': sessionDate,
          'is_today': isToday,
          'start_time': zone['start_time'],
          'end_time': zone['end_time'],
          'coordinator_name': coordName,
          'worker_name': workerName,
          'car_status': carStatus,
          'qr_token': qrToken,
        };
      }
      if (mounted) setState(() => _assignmentByLicense = assignMap);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.user['name'] as String? ?? 'Unknown';
    final phone = widget.user['phone'] as String? ?? '-';
    final flat = widget.user['flat_number'] as String? ?? '-';

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(title: Text('Flat $flat')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _InfoCard(label: 'Owner', value: name, icon: Icons.person),
                  const SizedBox(height: 8),
                  _InfoCard(label: 'Phone', value: phone, icon: Icons.phone),
                  const SizedBox(height: 8),
                  _InfoCard(label: 'Flat Number', value: flat, icon: Icons.door_front_door_outlined),
                  const SizedBox(height: 20),
                  const Text('Registered Vehicles',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.primary)),
                  const SizedBox(height: 10),
                  if (_vehicles.isEmpty)
                    const Text('No vehicles registered', style: TextStyle(color: Colors.grey))
                  else
                    ..._vehicles.map((v) {
                      final assign = _assignmentByLicense[v.license];
                      final coordName = assign?['coordinator_name'] as String?;
                      final workerName = assign?['worker_name'] as String?;
                      final sessionDate = assign?['session_date'] as String?;
                      final isToday = assign?['is_today'] as bool? ?? false;
                      final carStatus = (assign?['car_status'] as String? ?? 'PENDING').toUpperCase();
                      final qrToken = assign?['qr_token'] as String?;
                      final startTime = assign?['start_time'] as String?;
                      final endTime = assign?['end_time'] as String?;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              const Icon(Icons.directions_car, color: AppTheme.accent, size: 20),
                              const SizedBox(width: 12),
                              Expanded(child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(v.license, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                  Text('${v.brandName} ${v.carModel} · ${v.vehicleType}',
                                      style: const TextStyle(color: Colors.grey, fontSize: 12)),
                                ],
                              )),

                            ]),
                            // Assignment info
                            if (sessionDate != null) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: isToday ? Colors.blue.shade50 : Colors.indigo.shade50,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Row(children: [
                                    Icon(isToday ? Icons.today : Icons.event,
                                        size: 13,
                                        color: isToday ? Colors.blue.shade700 : Colors.indigo.shade700),
                                    const SizedBox(width: 4),
                                    Text(
                                      isToday ? 'Today\'s Wash' : 'Upcoming · $sessionDate',
                                      style: TextStyle(
                                          fontSize: 11, fontWeight: FontWeight.w700,
                                          color: isToday ? Colors.blue.shade700 : Colors.indigo.shade700),
                                    ),
                                    if (startTime != null && endTime != null) ...[
                                      const Spacer(),
                                      Text('$startTime–$endTime',
                                          style: const TextStyle(fontSize: 10, color: Colors.grey)),
                                    ],
                                  ]),
                                  if (coordName != null) ...[
                                    const SizedBox(height: 4),
                                    Row(children: [
                                      const Icon(Icons.manage_accounts, size: 12, color: Colors.blue),
                                      const SizedBox(width: 4),
                                      Text('Coordinator: $coordName',
                                          style: const TextStyle(fontSize: 11, color: Colors.black87)),
                                    ]),
                                  ],
                                  if (workerName != null) ...[
                                    const SizedBox(height: 2),
                                    Row(children: [
                                      const Icon(Icons.engineering, size: 12, color: Colors.teal),
                                      const SizedBox(width: 4),
                                      Text('Worker: $workerName',
                                          style: const TextStyle(fontSize: 11, color: Colors.black87)),
                                    ]),
                                  ],
                                  if (coordName == null && workerName == null)
                                    const Text('Session scheduled — team not yet assigned',
                                        style: TextStyle(fontSize: 11, color: Colors.grey)),
                                ]),
                              ),
                            ],
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _InfoCard({required this.label, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.accent, size: 20),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: Colors.grey, fontSize: 11)),
              Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: AppTheme.primary)),
            ],
          ),
        ],
      ),
    );
  }
}
