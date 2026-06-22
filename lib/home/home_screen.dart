import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../core/models/subscription.dart';
import '../core/models/vehicle.dart';
import '../core/models/wash_day.dart';
import '../core/services/auth_service.dart';
import '../core/services/subscription_service.dart';
import '../core/services/vehicle_service.dart';
import '../core/theme/theme.dart';
import 'history_page.dart';
import 'profile_page.dart';
import 'widgets/subscription_card.dart';
import 'widgets/wash_calendar.dart';
import 'widgets/skip_toggle.dart';
import '../services/service_list_page.dart';
import '../services/add_on_services_page.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: const [
          _HomeTab(),
          HistoryPage(),
          _ServicesTab(),
          ResidentProfilePage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        backgroundColor: Colors.white,
        indicatorColor: AppTheme.accent.withAlpha(30),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home, color: AppTheme.accent),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history, color: AppTheme.accent),
            label: 'History',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_car_wash_outlined),
            selectedIcon: Icon(Icons.local_car_wash, color: AppTheme.accent),
            label: 'Services',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person, color: AppTheme.accent),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

// ── Home tab ──────────────────────────────────────────────────────────────────

class _HomeTab extends StatefulWidget {
  const _HomeTab();

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  List<Subscription> _subs = [];
  List<Vehicle> _vehicles = [];
  int _selectedCarIndex = 0;
  Map<String, List<WashDay>> _washDaysBySub = {};
  List<Map<String, dynamic>> _assignments = [];
  List<Map<String, dynamic>> _upcomingServiceBookings = [];
  // Allocated confirmed wash days from apartment_zone_cars (for calendar display)
  List<WashDay> _allocatedWashDays = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final userId = AuthService().userId;
      if (userId == null) return;

      // Fetch vehicles and subscriptions in parallel
      final results = await Future.wait([
        VehicleService().getVehiclesForUser(userId).catchError((_) => <Vehicle>[]),
        SubscriptionService().getAllActiveSubscriptions(userId),
      ]);

      final vehicles = results[0] as List<Vehicle>;
      final subs = results[1] as List<Subscription>;

      if (subs.isNotEmpty) {
        final washDaysResults = await Future.wait(
          subs.map((s) => SubscriptionService().getUpcomingWashDays(s.id)),
        );
        final washMap = <String, List<WashDay>>{};
        for (var i = 0; i < subs.length; i++) {
          washMap[subs[i].id] = washDaysResults[i];
          SubscriptionService().updateSubscriptionStatus(subs[i].id);
        }
        if (mounted) {
          setState(() {
          _subs = subs;
          _vehicles = vehicles;
          _washDaysBySub = washMap;
          _selectedCarIndex = 0;
        });
        }
      } else {
        if (mounted) {
          setState(() {
          _subs = [];
          _vehicles = vehicles;
          _washDaysBySub = {};
          _selectedCarIndex = 0;
        });
        }
      }

      await _loadTodayAssignment(userId);
      await _loadAllocatedWashDays(userId);
      await _loadUpcomingServiceBookings(userId);
    } catch (e, st) {
      debugPrint('[HomeTab] _load error: $e\n$st');
      if (mounted) setState(() { _subs = []; _washDaysBySub = {}; });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadTodayAssignment(String userId) async {
    try {
      final today = DateTime.now().toIso8601String().split('T').first;
      final headers = {
        'apikey': SupabaseConfig.anonKey,
        'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
      };

      // Get user's apartment_id and flat_number
      final userRes = await http.get(
        Uri.parse('${SupabaseConfig.url}/rest/v1/users?id=eq.$userId&select=apartment_id,flat_number'),
        headers: headers,
      );
      if (userRes.statusCode != 200) return;
      final userList = jsonDecode(userRes.body) as List;
      if (userList.isEmpty) return;
      final rawAptId = userList.first['apartment_id'] as String?;
      if (rawAptId == null) return;
      final flatNumber = userList.first['flat_number'] as String?;

      // Resolve apartment_id via bridge if needed
      String aptId = rawAptId;
      final aptCheckRes = await http.get(
        Uri.parse('${SupabaseConfig.url}/rest/v1/apartments?id=eq.$rawAptId&select=id'),
        headers: headers,
      );
      final isDirectAptId = aptCheckRes.statusCode == 200 &&
          (jsonDecode(aptCheckRes.body) as List).isNotEmpty;
      if (!isDirectAptId) {
        final bridgeRes = await http.get(
          Uri.parse('${SupabaseConfig.url}/rest/v1/apartment_secretaries?id=eq.$rawAptId&select=migrated_apartment_id'),
          headers: headers,
        );
        if (bridgeRes.statusCode == 200) {
          final bl = jsonDecode(bridgeRes.body) as List;
          if (bl.isNotEmpty) {
            final mid = bl.first['migrated_apartment_id'] as String?;
            if (mid != null) aptId = mid;
          }
        }
      }

      // Get nearest upcoming zone with coordinator assigned
      final zoneRes = await http.get(
        Uri.parse(
            '${SupabaseConfig.url}/rest/v1/apartment_zones'
            '?apartment_id=eq.$aptId'
            '&session_date=gte.$today'
            '&coordinator_user_id=not.is.null'
            '&select=id,status,coordinator_user_id,start_time,end_time,session_date'
            '&order=session_date.asc&limit=1'),
        headers: headers,
      );
      if (zoneRes.statusCode != 200) return;
      final zones = jsonDecode(zoneRes.body) as List;
      if (zones.isEmpty) return;
      final zone = zones.first as Map<String, dynamic>;
      final zoneId = zone['id'] as String;
      final coordId = zone['coordinator_user_id'] as String?;
      final sessionDate = zone['session_date'] as String?;
      final isToday = sessionDate == today;

      // Fetch coordinator name once
      String? coordName;
      String? coordPhoto;
      if (coordId != null) {
        final cRes = await http.get(
          Uri.parse('${SupabaseConfig.url}/rest/v1/users?id=eq.$coordId&select=name,profile_photo_url'),
          headers: headers,
        );
        if (cRes.statusCode == 200) {
          final cl = jsonDecode(cRes.body) as List;
          if (cl.isNotEmpty) {
            coordName = cl.first['name'] as String?;
            coordPhoto = cl.first['profile_photo_url'] as String?;
          }
        }
      }

      // Fetch all active vehicles for this user
      final vehRes = await http.get(
        Uri.parse('${SupabaseConfig.url}/rest/v1/vehicles?user_id=eq.$userId&status=eq.ACTIVE&select=id,license'),
        headers: headers,
      );
      final vehicles = vehRes.statusCode == 200 ? jsonDecode(vehRes.body) as List : <dynamic>[];

      // Fetch all zone cars matching user's vehicles
      List<dynamic> zoneCars = [];
      if (vehicles.isNotEmpty) {
        final licenses = vehicles.map((v) => '"${(v as Map)['license']}"').join(',');
        final carRes = await http.get(
          Uri.parse(
              '${SupabaseConfig.url}/rest/v1/apartment_zone_cars'
              '?zone_id=eq.$zoneId&vehicle_number=in.($licenses)'
              '&select=id,status,assigned_worker_id,flat_number,vehicle_number,qr_token'),
          headers: headers,
        );
        if (carRes.statusCode == 200) zoneCars = jsonDecode(carRes.body) as List;
      }
      // Fallback: match by flat_number
      if (zoneCars.isEmpty && flatNumber != null && flatNumber.isNotEmpty) {
        final carRes = await http.get(
          Uri.parse(
              '${SupabaseConfig.url}/rest/v1/apartment_zone_cars'
              '?zone_id=eq.$zoneId&flat_number=eq.$flatNumber'
              '&select=id,status,assigned_worker_id,flat_number,vehicle_number,qr_token'),
          headers: headers,
        );
        if (carRes.statusCode == 200) zoneCars = jsonDecode(carRes.body) as List;
      }

      // No cars found — show generic card with coordinator/zone worker
      if (zoneCars.isEmpty) {
        String? workerName;
        String? workerPhoto;
        final zwRes = await http.get(
          Uri.parse('${SupabaseConfig.url}/rest/v1/apartment_zone_workers?zone_id=eq.$zoneId&select=worker_user_id&limit=1'),
          headers: headers,
        );
        if (zwRes.statusCode == 200) {
          final zwList = jsonDecode(zwRes.body) as List;
          if (zwList.isNotEmpty) {
            final wId = zwList.first['worker_user_id'] as String?;
            if (wId != null) {
              final wRes = await http.get(
                Uri.parse('${SupabaseConfig.url}/rest/v1/users?id=eq.$wId&select=name,profile_photo_url'),
                headers: headers,
              );
              if (wRes.statusCode == 200) {
                final wl = jsonDecode(wRes.body) as List;
                if (wl.isNotEmpty) {
                  workerName = wl.first['name'] as String?;
                  workerPhoto = wl.first['profile_photo_url'] as String?;
                }
              }
            }
          }
        }
        if (coordName != null || workerName != null) {
          if (mounted) {
            setState(() => _assignments = [{
            'zone_status': zone['status'], 'car_status': 'PENDING',
            'start_time': zone['start_time'], 'end_time': zone['end_time'],
            'session_date': sessionDate, 'is_today': isToday,
            'coordinator_name': coordName, 'coordinator_photo': coordPhoto,
            'worker_name': workerName, 'worker_photo': workerPhoto,
            'vehicle_number': null, 'qr_token': null,
          }]);
          }
        }
        return;
      }

      // Build one assignment per car, caching worker name lookups
      final workerCache = <String, Map<String, String?>>{};
      final result = <Map<String, dynamic>>[];
      for (final carRaw in zoneCars) {
        final car = carRaw as Map<String, dynamic>;
        final workerId = car['assigned_worker_id'] as String?;
        String? workerName;
        String? workerPhoto;
        if (workerId != null) {
          if (workerCache.containsKey(workerId)) {
            workerName = workerCache[workerId]!['name'];
            workerPhoto = workerCache[workerId]!['photo'];
          } else {
            final wRes = await http.get(
              Uri.parse('${SupabaseConfig.url}/rest/v1/users?id=eq.$workerId&select=name,profile_photo_url'),
              headers: headers,
            );
            if (wRes.statusCode == 200) {
              final wl = jsonDecode(wRes.body) as List;
              if (wl.isNotEmpty) {
                workerName = wl.first['name'] as String?;
                workerPhoto = wl.first['profile_photo_url'] as String?;
                workerCache[workerId] = {'name': workerName, 'photo': workerPhoto};
              }
            }
          }
        }
        result.add({
          'zone_status': zone['status'],
          'car_status': car['status'] ?? 'PENDING',
          'start_time': zone['start_time'],
          'end_time': zone['end_time'],
          'session_date': sessionDate,
          'is_today': isToday,
          'coordinator_name': coordName,
          'coordinator_photo': coordPhoto,
          'worker_name': workerName,
          'worker_photo': workerPhoto,
          'vehicle_number': car['vehicle_number'],
          'qr_token': car['qr_token'],
          'zone_car_id': car['id'],
        });
      }
      if (mounted) setState(() => _assignments = result);
    } catch (e) {
      debugPrint('[HomeTab] _loadTodayAssignment error: $e');
    }
  }

  Future<void> _loadUpcomingServiceBookings(String userId) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final res = await http.get(
        Uri.parse(
          '${SupabaseConfig.url}/rest/v1/resident_booking'
          '?user_id=eq.$userId'
          '&slot_start=gte.$now'
          '&status=in.(pending,confirmed,in_progress)'
          '&select=id,slot_start,slot_end,status,total_amount,vehicles'
          '&order=slot_start.asc&limit=5',
        ),
        headers: {
          'apikey': SupabaseConfig.anonKey,
          'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
        },
      );
      if (res.statusCode == 200 && mounted) {
        setState(() => _upcomingServiceBookings =
            List<Map<String, dynamic>>.from(jsonDecode(res.body) as List));
      }
    } catch (_) {}
  }

  /// Fetch only allocated (confirmed by admin) wash days for this user.
  /// These come from apartment_zone_cars linked to the user's vehicle/flat.
  /// Only shows days where admin has actually created a zone session.
  /// Service hours: 6am–8pm only.
  Future<void> _loadAllocatedWashDays(String userId) async {
    try {
      final headers = {
        'apikey': SupabaseConfig.anonKey,
        'Authorization': 'Bearer ${AuthService().accessToken ?? SupabaseConfig.anonKey}',
      };
      final today = DateTime.now().toIso8601String().split('T').first;

      // Get user's vehicle licenses and flat number
      final userRes = await http.get(
        Uri.parse('${SupabaseConfig.url}/rest/v1/users?id=eq.$userId&select=flat_number,apartment_id'),
        headers: headers,
      );
      if (userRes.statusCode != 200) return;
      final userList = jsonDecode(userRes.body) as List;
      if (userList.isEmpty) return;
      final flatNumber = userList.first['flat_number'] as String?;
      final aptId = userList.first['apartment_id'] as String?;

      final vehRes = await http.get(
        Uri.parse('${SupabaseConfig.url}/rest/v1/vehicles?user_id=eq.$userId&status=eq.ACTIVE&select=license'),
        headers: headers,
      );
      final vehicles = vehRes.statusCode == 200 ? jsonDecode(vehRes.body) as List : <dynamic>[];
      final licenses = vehicles.map((v) => (v as Map)['license'] as String).toList();

      if (licenses.isEmpty && (flatNumber == null || flatNumber.isEmpty)) return;

      // Find zones for this apartment from today onwards
      final zonesRes = await http.get(
        Uri.parse(
          '${SupabaseConfig.url}/rest/v1/apartment_zones'
          '?apartment_id=eq.$aptId'
          '&session_date=gte.$today'
          '&select=id,session_date,status'
          '&order=session_date.asc&limit=30',
        ),
        headers: headers,
      );
      if (zonesRes.statusCode != 200) return;
      final zones = jsonDecode(zonesRes.body) as List;
      if (zones.isEmpty) return;

      final allocatedDays = <WashDay>[];
      for (final zone in zones) {
        final zoneId = (zone as Map)['id'] as String;
        final sessionDate = zone['session_date'] as String?;
        if (sessionDate == null) continue;

        // Check if this user has a car in this zone (by license or flat_number)
        List<dynamic> zoneCars = [];
        if (licenses.isNotEmpty) {
          final licenseFilter = licenses.map((l) => '"$l"').join(',');
          final carRes = await http.get(
            Uri.parse(
              '${SupabaseConfig.url}/rest/v1/apartment_zone_cars'
              '?zone_id=eq.$zoneId&vehicle_number=in.($licenseFilter)'
              '&select=id,status',
            ),
            headers: headers,
          );
          if (carRes.statusCode == 200) zoneCars = jsonDecode(carRes.body) as List;
        }
        if (zoneCars.isEmpty && flatNumber != null && flatNumber.isNotEmpty) {
          final carRes = await http.get(
            Uri.parse(
              '${SupabaseConfig.url}/rest/v1/apartment_zone_cars'
              '?zone_id=eq.$zoneId&flat_number=eq.$flatNumber'
              '&select=id,status',
            ),
            headers: headers,
          );
          if (carRes.statusCode == 200) zoneCars = jsonDecode(carRes.body) as List;
        }

        if (zoneCars.isNotEmpty) {
          final carStatus = (zoneCars.first as Map)['status'] as String? ?? 'PENDING';
          // Map zone car status to wash day status
          String washStatus;
          if (carStatus == 'COMPLETED') {
            washStatus = 'completed';
          } else {
            washStatus = 'scheduled';
          }
          allocatedDays.add(WashDay(
            id: zoneId,
            subscriptionId: '',
            washDate: DateTime.parse(sessionDate),
            status: washStatus,
          ));
        }
      }

      if (mounted) setState(() => _allocatedWashDays = allocatedDays);
    } catch (e) {
      debugPrint('[HomeTab] _loadAllocatedWashDays error: $e');
    }
  }

  WashDay? _nextWashDayFor(Subscription sub) {
    final days = _washDaysBySub[sub.id] ?? [];
    final today = DateTime.now();
    try {
      return days.firstWhere(
        (d) => d.isScheduled &&
            !d.washDate.isBefore(DateTime(today.year, today.month, today.day)),
      );
    } catch (_) { return null; }
  }

  WashDay? _todayWashDayFor(Subscription sub) {
    final days = _washDaysBySub[sub.id] ?? [];
    final today = DateTime.now();
    try {
      return days.firstWhere(
        (d) => d.washDate.year == today.year &&
            d.washDate.month == today.month &&
            d.washDate.day == today.day,
      );
    } catch (_) { return null; }
  }

  @override
  Widget build(BuildContext context) {
    // Match subscription to vehicle by index (both ordered by created_at)
    final sub = _subs.isNotEmpty && _selectedCarIndex < _subs.length
        ? _subs[_selectedCarIndex]
        : null;
    final vehicle = _vehicles.isNotEmpty && _selectedCarIndex < _vehicles.length
        ? _vehicles[_selectedCarIndex]
        : null;
    final nextWash = sub != null ? _nextWashDayFor(sub) : null;
    final todayWash = sub != null ? _todayWashDayFor(sub) : null;
    final washDays = sub != null ? (_washDaysBySub[sub.id] ?? []) : <WashDay>[];
    // Find assignment strictly for this vehicle only — no fallback to other cars
    final assignment = vehicle != null
        ? _assignments.cast<Map<String, dynamic>?>().firstWhere(
            (a) => (a!['vehicle_number'] as String?)?.toUpperCase() ==
                vehicle.license.toUpperCase(),
            orElse: () => null,
          )
        : null;

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: const Text('WynkWash'),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => Navigator.pushNamed(context, '/settings/notifications'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                children: [
                  const SizedBox(height: 16),

                  // ── Car selector tabs (only when multiple vehicles) ──
                  if (_vehicles.length > 1) ...[
                    _CarSelectorBar(
                      vehicles: _vehicles,
                      selectedIndex: _selectedCarIndex,
                      onSelect: (i) => setState(() => _selectedCarIndex = i),
                    ),
                    const SizedBox(height: 12),
                  ],

                  if (_subs.isEmpty && _vehicles.isEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(children: [
                        Icon(Icons.local_car_wash, size: 64, color: Colors.grey),
                        SizedBox(height: 16),
                        Text('No active subscription',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700,
                                color: AppTheme.primary)),
                        SizedBox(height: 8),
                        Text('Subscribe to start getting your car washed',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey)),
                      ]),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: ElevatedButton(
                        onPressed: () => Navigator.pushNamed(context, '/subscription/plans'),
                        child: const Text('View Plans'),
                      ),
                    ),
                  ] else ...[
                    // ── Car detail header ──
                    if (vehicle != null)
                      _CarDetailHeader(vehicle: vehicle),

                    const SizedBox(height: 12),

                    // ── Subscription card for this car ──
                    if (sub != null) ...[
                      if (_allocatedWashDays.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(children: [
                            const Text('Upcoming Washes',
                                style: TextStyle(fontWeight: FontWeight.w700,
                                    fontSize: 14, color: AppTheme.primary)),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.green.shade50,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text('${_allocatedWashDays.length} confirmed',
                                  style: TextStyle(fontSize: 10, color: Colors.green.shade700,
                                      fontWeight: FontWeight.w600)),
                            ),
                          ]),
                        ),
                        const SizedBox(height: 8),
                        WashCalendar(washDays: _allocatedWashDays),
                        const SizedBox(height: 12),
                      ] else if (sub.isActive) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.blue.shade100),
                            ),
                            child: const Row(children: [
                              Icon(Icons.schedule, size: 16, color: Colors.blue),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Your washes will appear here once our team schedules them. Early subscribers get slot priority.',
                                  style: TextStyle(fontSize: 12, color: Color(0xFF1E40AF)),
                                ),
                              ),
                            ]),
                          ),
                        ),
                      ],
                      if (todayWash != null) ...[
                        _TodayStatus(washDay: todayWash),
                        const SizedBox(height: 8),
                      ],
                      SkipToggle(
                        subscription: sub,
                        nextWashDay: nextWash,
                        onSkipped: _load,
                      ),
                      const SizedBox(height: 12),
                      SubscriptionCard(
                        subscription: sub,
                        nextWashDate: nextWash?.washDate,
                      ),
                    ] else if (vehicle != null) ...[
                      // Vehicle exists but no subscription
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Column(children: [
                            const Icon(Icons.local_car_wash_outlined,
                                size: 40, color: Colors.grey),
                            const SizedBox(height: 8),
                            const Text('No active subscription for this car',
                                style: TextStyle(color: Colors.grey)),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              onPressed: () =>
                                  Navigator.pushNamed(context, '/subscription/plans'),
                              child: const Text('Subscribe'),
                            ),
                          ]),
                        ),
                      ),
                    ],

                    // ── Upcoming service bookings ──
                    if (_upcomingServiceBookings.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: Text('Upcoming Service Bookings',
                            style: TextStyle(fontWeight: FontWeight.w700,
                                fontSize: 14, color: AppTheme.primary)),
                      ),
                      const SizedBox(height: 8),
                      ..._upcomingServiceBookings.map((b) =>
                          _UpcomingServiceCard(
                            booking: b,
                            onTap: () async {
                              final reloaded = await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => AddOnServicesPage(booking: b),
                                ),
                              );
                              if (reloaded == true) {
                                _load();
                              }
                            },
                          )),
                    ],

                    // ── Today's wash team for this car ──
                    if (assignment != null && assignment.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: Text("Today's Wash Team",
                            style: TextStyle(fontWeight: FontWeight.w700,
                                fontSize: 14, color: AppTheme.primary)),
                      ),
                      const SizedBox(height: 8),
                      _TodayAssignmentCard(assignment: assignment),
                    ],

                    // ── Add-On Services banner ──
                    const SizedBox(height: 20),
                    _AddOnServicesBanner(vehicle: vehicle),

                  ],

                  const SizedBox(height: 100),
                ],
              ),
            ),
    );
  }
}

// ── Car selector bar ──────────────────────────────────────────────────────────

class _CarSelectorBar extends StatelessWidget {
  final List<Vehicle> vehicles;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const _CarSelectorBar({
    required this.vehicles,
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: vehicles.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final v = vehicles[i];
              final selected = i == selectedIndex;
              return GestureDetector(
                onTap: () => onSelect(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: selected ? AppTheme.accent : Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: selected ? AppTheme.accent : Colors.grey.shade300,
                    ),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.directions_car,
                        size: 16,
                        color: selected ? Colors.white : Colors.grey),
                    const SizedBox(width: 6),
                    Text(
                      v.license,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: selected ? Colors.white : AppTheme.primary,
                      ),
                    ),
                  ]),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 4),
        // Dot indicators
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(vehicles.length, (i) {
            final selected = i == selectedIndex;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: selected ? 16 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: selected ? AppTheme.accent : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(3),
              ),
            );
          }),
        ),
      ],
    );
  }
}

// ── Car detail header ─────────────────────────────────────────────────────────

class _CarDetailHeader extends StatelessWidget {
  final Vehicle vehicle;
  const _CarDetailHeader({required this.vehicle});

  @override
  Widget build(BuildContext context) {
    final typeIcon = vehicle.vehicleType.toUpperCase() == 'SUV'
        ? Icons.airport_shuttle_outlined
        : vehicle.vehicleType.toUpperCase() == 'SEDAN'
            ? Icons.directions_car_outlined
            : Icons.directions_car_filled_outlined;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withAlpha(6),
              blurRadius: 8,
              offset: const Offset(0, 2)),
        ],
      ),
      child: Row(children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: AppTheme.accent.withAlpha(20),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(typeIcon, color: AppTheme.accent, size: 28),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              '${vehicle.brandName} ${vehicle.carModel}'.trim(),
              style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: AppTheme.primary),
            ),
            const SizedBox(height: 4),
            Row(children: [
              _Chip(vehicle.license, Icons.badge_outlined),
              const SizedBox(width: 6),
              _Chip(vehicle.vehicleType, Icons.category_outlined),
              if (vehicle.color != null && vehicle.color!.isNotEmpty) ...[
                const SizedBox(width: 6),
                _Chip(vehicle.color!, Icons.palette_outlined),
              ],
            ]),
            if (vehicle.year != null) ...[
              const SizedBox(height: 4),
              Text('${vehicle.year}',
                  style: const TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ]),
        ),
      ]),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final IconData icon;
  const _Chip(this.label, this.icon);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 11, color: Colors.grey),
        const SizedBox(width: 3),
        Text(label,
            style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: Colors.grey)),
      ]),
    );
  }
}

// ── Today assignment card ─────────────────────────────────────────────────────

class _TodayAssignmentCard extends StatefulWidget {
  final Map<String, dynamic> assignment;
  const _TodayAssignmentCard({required this.assignment});

  @override
  State<_TodayAssignmentCard> createState() => _TodayAssignmentCardState();
}

class _TodayAssignmentCardState extends State<_TodayAssignmentCard> {
  late Map<String, dynamic> _data;
  List<Map<String, dynamic>> _beforePhotos = [];
  List<Map<String, dynamic>> _afterPhotos = [];
  RealtimeChannel? _sub;

  @override
  void initState() {
    super.initState();
    _data = Map<String, dynamic>.from(widget.assignment);
    _subscribeAndLoad();
  }

  @override
  void didUpdateWidget(_TodayAssignmentCard old) {
    super.didUpdateWidget(old);
    if (old.assignment['qr_token'] != widget.assignment['qr_token']) {
      _sub?.unsubscribe();
      _data = Map<String, dynamic>.from(widget.assignment);
      _subscribeAndLoad();
    }
  }

  @override
  void dispose() {
    _sub?.unsubscribe();
    super.dispose();
  }

  void _subscribeAndLoad() {
    final carZoneId = _data['zone_car_id'] as String?;
    if (carZoneId != null) {
      _sub = Supabase.instance.client
          .channel('resident_car_$carZoneId')
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'apartment_zone_cars',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'id',
              value: carZoneId,
            ),
            callback: (_) { if (mounted) _refresh(carZoneId); },
          )
          .subscribe();
      _refresh(carZoneId);
    }
  }

  Future<void> _refresh(String carId) async {
    try {
      final car = await Supabase.instance.client
          .from('apartment_zone_cars')
          .select('status, apartment_zone_car_images(*)')
          .eq('id', carId)
          .maybeSingle();
      if (car == null || !mounted) return;
      final images = List<Map<String, dynamic>>.from(
          car['apartment_zone_car_images'] as List? ?? []);
      setState(() {
        _data['car_status'] = car['status'] as String? ?? _data['car_status'];
        _beforePhotos = images.where((i) => (i['image_type'] as String? ?? '').toUpperCase() == 'BEFORE').toList();
        _afterPhotos = images.where((i) => (i['image_type'] as String? ?? '').toUpperCase() == 'AFTER').toList();
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final carStatus = (_data['car_status'] as String? ?? 'PENDING').toUpperCase();
    final coordName = _data['coordinator_name'] as String?;
    final coordPhoto = _data['coordinator_photo'] as String?;
    final workerName = _data['worker_name'] as String?;
    final workerPhoto = _data['worker_photo'] as String?;
    final startTime = _data['start_time'] as String?;
    final endTime = _data['end_time'] as String?;
    final vehicle = _data['vehicle_number'] as String?;
    final sessionDate = _data['session_date'] as String?;
    final isToday = _data['is_today'] as bool? ?? true;
    final qrToken = _data['qr_token'] as String?;

    final statusColor = carStatus == 'COMPLETED'
        ? Colors.green
        : carStatus == 'IN_PROGRESS'
            ? Colors.blue
            : isToday
                ? Colors.orange
                : Colors.indigo;

    final statusLabel = carStatus == 'COMPLETED'
        ? 'Wash Completed ✓'
        : carStatus == 'IN_PROGRESS'
            ? 'Wash In Progress'
            : isToday
                ? 'Wash Scheduled Today'
                : 'Upcoming Wash · $sessionDate';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: statusColor.withAlpha(80)),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withAlpha(8),
              blurRadius: 6,
              offset: const Offset(0, 2))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Status row
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: statusColor.withAlpha(20),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(
                  carStatus == 'COMPLETED'
                      ? Icons.check_circle
                      : carStatus == 'IN_PROGRESS'
                          ? Icons.local_car_wash
                          : Icons.schedule,
                  color: statusColor,
                  size: 14,
                ),
                const SizedBox(width: 4),
                Text(statusLabel,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: statusColor)),
              ]),
            ),
            const Spacer(),
            if (startTime != null && endTime != null)
              Text('$startTime – $endTime',
                  style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ]),
          const SizedBox(height: 12),

          // Team
          const Text('Wash Team',
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  color: AppTheme.primary)),
          const SizedBox(height: 8),
          if (coordName != null)
            _PersonRow(icon: Icons.manage_accounts, label: 'Coordinator', name: coordName, color: Colors.blue, photoUrl: coordPhoto),
          if (workerName != null)
            _PersonRow(icon: Icons.engineering, label: 'Worker', name: workerName, color: AppTheme.accent, photoUrl: workerPhoto),
          if (vehicle != null && vehicle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(children: [
              const Icon(Icons.directions_car_outlined, size: 14, color: Colors.grey),
              const SizedBox(width: 6),
              Text(vehicle, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ]),
          ],



          // Photos — show when IN_PROGRESS or COMPLETED
          if ((carStatus == 'IN_PROGRESS' || carStatus == 'COMPLETED') &&
              (_beforePhotos.isNotEmpty || _afterPhotos.isNotEmpty)) ...[
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            const Text('Wash Photos',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppTheme.primary)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: _PhotoStrip(label: 'Before', photos: _beforePhotos)),
              const SizedBox(width: 10),
              Expanded(child: _PhotoStrip(label: 'After', photos: _afterPhotos)),
            ]),
          ],
        ],
      ),
    );
  }
}

// ── Photo strip ───────────────────────────────────────────────────────────────

class _PhotoStrip extends StatelessWidget {
  final String label;
  final List<Map<String, dynamic>> photos;
  const _PhotoStrip({required this.label, required this.photos});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label,
          style: const TextStyle(
              fontSize: 10, fontWeight: FontWeight.w700, color: Colors.grey)),
      const SizedBox(height: 4),
      if (photos.isEmpty)
        Container(
          height: 56,
          decoration: BoxDecoration(
            color: Colors.grey.shade100,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Center(
            child: Text('No photo yet',
                style: TextStyle(fontSize: 10, color: Colors.grey)),
          ),
        )
      else
        SizedBox(
          height: 56,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: photos.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (_, i) {
              final url = photos[i]['image_url'] as String? ?? '';
              return GestureDetector(
                onTap: () => showDialog(
                  context: context,
                  builder: (_) => Dialog(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.network(url, fit: BoxFit.contain),
                    ),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(url,
                      width: 56, height: 56, fit: BoxFit.cover),
                ),
              );
            },
          ),
        ),
    ]);
  }
}

class _PersonRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String name;
  final Color color;
  final String? photoUrl;

  const _PersonRow({
    required this.icon,
    required this.label,
    required this.name,
    required this.color,
    this.photoUrl,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        // Avatar with photo or fallback icon
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withAlpha(20),
            border: Border.all(color: color.withAlpha(60), width: 1.5),
          ),
          child: ClipOval(
            child: photoUrl != null && photoUrl!.isNotEmpty
                ? Image.network(
                    photoUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Icon(icon, size: 20, color: color),
                  )
                : Icon(icon, size: 20, color: color),
          ),
        ),
        const SizedBox(width: 10),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: const TextStyle(fontSize: 10, color: Colors.grey,
                  fontWeight: FontWeight.w600)),
          Text(name,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700,
                  color: AppTheme.primary)),
        ]),
      ]),
    );
  }
}

// ── Today status ──────────────────────────────────────────────────────────────

class _TodayStatus extends StatelessWidget {
  final WashDay washDay;
  const _TodayStatus({required this.washDay});

  @override
  Widget build(BuildContext context) {
    final statusMap = {
      'scheduled': ('Wash Scheduled Today', Colors.blue, Icons.schedule),
      'completed': ('Wash Completed Today', Colors.green, Icons.check_circle),
      'skipped': ('Wash Skipped Today', Colors.orange, Icons.cancel_outlined),
    };
    final (label, color, icon) =
        statusMap[washDay.status] ?? ('Today', Colors.grey, Icons.info);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Row(children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 8),
        Text(label,
            style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13)),
      ]),
    );
  }
}


// ── Upcoming service booking card ────────────────────────────────────────────

class _UpcomingServiceCard extends StatelessWidget {
  final Map<String, dynamic> booking;
  final VoidCallback? onTap;

  const _UpcomingServiceCard({required this.booking, this.onTap});

  @override
  Widget build(BuildContext context) {
    final slotStart = booking['slot_start'] as String?;
    final slotEnd = booking['slot_end'] as String?;
    final status = (booking['status'] as String? ?? 'pending');
    final amount = double.tryParse(booking['total_amount']?.toString() ?? '0') ?? 0;
    final vehiclesRaw = booking['vehicles'];
    final vehicleCount = vehiclesRaw is List ? vehiclesRaw.length : 1;

    final statusColor = status == 'in_progress'
        ? Colors.blue
        : status == 'confirmed'
            ? Colors.indigo
            : Colors.orange;

    String timeLabel = '';
    if (slotStart != null) {
      final d = DateTime.parse(slotStart).toLocal();
      const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
      final h = d.hour > 12 ? d.hour - 12 : (d.hour == 0 ? 12 : d.hour);
      final m = d.minute.toString().padLeft(2, '0');
      final period = d.hour >= 12 ? 'PM' : 'AM';
      timeLabel = '${d.day} ${months[d.month - 1]} · $h:$m $period';
      if (slotEnd != null) {
        final e = DateTime.parse(slotEnd).toLocal();
        final eh = e.hour > 12 ? e.hour - 12 : (e.hour == 0 ? 12 : e.hour);
        final em = e.minute.toString().padLeft(2, '0');
        final ep = e.hour >= 12 ? 'PM' : 'AM';
        timeLabel += ' – $eh:$em $ep';
      }
    }

    final bookingId = booking['id'] as String? ?? '';
    final bookingRef = bookingId.isNotEmpty ? bookingId.split('-').first.toUpperCase() : '';

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: statusColor.withValues(alpha: 0.3)),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 6, offset: const Offset(0, 2)),
          ],
        ),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.car_repair, color: statusColor, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Service Booking · $vehicleCount vehicle${vehicleCount > 1 ? 's' : ''}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: AppTheme.primary,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                  if (bookingRef.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Text(
                      '#$bookingRef',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ],
              ),
              if (timeLabel.isNotEmpty)
                Text(
                  timeLabel,
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              if (amount > 0)
                Text('₹${amount.toStringAsFixed(0)}',
                    style: const TextStyle(fontSize: 12,
                        fontWeight: FontWeight.w600, color: AppTheme.accent)),
            ]),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              status[0].toUpperCase() + status.substring(1).replaceAll('_', ' '),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                  color: statusColor),
            ),
          ),
        ]),
      ),
    );
  }
}

// ── Add-On Services banner ────────────────────────────────────────────────────

class _AddOnServicesBanner extends StatelessWidget {
  final Vehicle? vehicle;
  const _AddOnServicesBanner({this.vehicle});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ServiceListPage(preselectedVehicle: vehicle),
        ),
      ),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF2A4371), Color(0xFF01102B)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF2A4371).withAlpha(80),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            // Icon area
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(20),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withAlpha(40), width: 1.5),
              ),
              child: const Icon(
                Icons.auto_awesome,
                color: Colors.white,
                size: 28,
              ),
            ),
            const SizedBox(width: 16),
            // Text
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Add-On Services',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Deep clean, wax, interior detailing & more',
                    style: TextStyle(
                      color: Colors.white.withAlpha(180),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Explore Now →',
                      style: TextStyle(
                        color: Color(0xFF2A4371),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Services tab ──────────────────────────────────────────────────────────────

class _ServicesTab extends StatelessWidget {
  const _ServicesTab();

  @override
  Widget build(BuildContext context) => const ServiceListPage();
}
